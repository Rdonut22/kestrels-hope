extends SceneTree

## Fits the amber tool and part pictures (G07_Tool_Assets: one transparent
## .png each) to the wrist terminal: ui/wrist_ui/g07/item_<id>.png and, for
## the list, item_<id>_icon.png. The terminal shows them for the items in
## GameState.ITEMS with those ids. No window:
##   godot --headless --path . -s tools/make_g07_items.gd -- <folder of pictures>

const OUT := "res://ui/wrist_ui/g07/"
## Picture (without .png) -> item id.
const PICTURES := {
	"screwdriver": "screwdriver", "socket_wrench": "ratchet", "blowtorch": "welder",
	"pliers": "pliers", "cloth": "cloth", "wire_coil": "coil", "tape": "tape",
	"fuse": "fuse", "module": "module",
}
## Loose bits smaller than this (px) are crumbs left from cutting the
## pictures out, not part of them.
const CRUMB := 600
## The most room a picture takes (px of the design), glow aside.
const PICTURE := Vector2(256, 215)
const ICON := Vector2(56, 40)
## Glow kept round a picture (px of the original).
const GLOW := 22
## How bright a picture's solid part is at least.
const SOLID := 0.62
## The pictures have a dark haze round everything: gone below the first
## brightness, whole from the second.
const HAZE := [0.14, 0.34]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		print("usage: -- <folder of pictures>")
		quit(1)
		return
	for file: String in PICTURES:
		var im := Image.load_from_file(args[0].path_join(file + ".png"))
		if im == null:
			print("missing: ", file, ".png")
			quit(1)
			return
		im.convert(Image.FORMAT_RGBA8)
		_drop_crumbs(im)
		var id: String = PICTURES[file]
		var solid := _solid_rect(im)
		_save(im, solid, PICTURE, OUT + "item_%s.png" % id)
		_save(im, solid, ICON, OUT + "item_%s_icon.png" % id)
		print(id, " ", solid)
	quit()


## Clears the bits of the picture that are smaller than CRUMB.
func _drop_crumbs(im: Image) -> void:
	var w := im.get_width()
	var h := im.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	for start in w * h:
		if seen[start] or im.get_pixel(start % w, start / w).a == 0.0:
			continue
		seen[start] = 1
		var bit := PackedInt32Array([start])
		var n := 0
		while n < bit.size():
			var p := Vector2i(bit[n] % w, bit[n] / w)
			n += 1
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var q := p + d
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or seen[q.y * w + q.x] or im.get_pixelv(q).a == 0.0:
					continue
				seen[q.y * w + q.x] = 1
				bit.append(q.y * w + q.x)
		if bit.size() < CRUMB:
			for i in bit:
				im.set_pixel(i % w, i / w, Color(0, 0, 0, 0))


## The box round the picture itself, its glow left out.
func _solid_rect(im: Image) -> Rect2i:
	var a := im.get_size()
	var b := Vector2i.ZERO
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			if c.v * c.a >= SOLID:
				a = a.min(Vector2i(x, y))
				b = b.max(Vector2i(x + 1, y + 1))
	return Rect2i(a, b - a)


## Cuts `solid` with its glow, fading out at the edge, and fits it to `room`.
func _save(cell: Image, solid: Rect2i, room: Vector2, path: String) -> void:
	var im := Image.create_empty(solid.size.x + GLOW * 2, solid.size.y + GLOW * 2, false, Image.FORMAT_RGBA8)
	for y in im.get_height():
		for x in im.get_width():
			var p := solid.position + Vector2i(x - GLOW, y - GLOW)
			if not Rect2i(Vector2i.ZERO, cell.get_size()).has_point(p):
				continue
			var c := cell.get_pixelv(p)
			var edge := mini(mini(x, y), mini(im.get_width() - 1 - x, im.get_height() - 1 - y))
			c.a *= smoothstep(HAZE[0], HAZE[1], c.v * c.a) * smoothstep(0.0, GLOW, edge)
			# Colour under nothing would smear in when it's shrunk.
			im.set_pixel(x, y, c if c.a > 0.02 else Color(0, 0, 0, 0))
	var k := minf(room.x / solid.size.x, room.y / solid.size.y)
	im.premultiply_alpha()
	im.resize(roundi(im.get_width() * k), roundi(im.get_height() * k), Image.INTERPOLATE_LANCZOS)
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			im.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a) if c.a > 0.0 else c)
	im.save_png(path)
