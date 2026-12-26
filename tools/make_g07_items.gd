extends SceneTree

## Cuts the sheet of amber tools and parts (a transparent picture, four
## across and two down) into the wrist terminal's item pictures:
## ui/wrist_ui/g07/item_<id>.png and, for the list, item_<id>_icon.png.
## The terminal shows them for the items in GameState.ITEMS with those ids.
## No window:
##   godot --headless --path . -s tools/make_g07_items.gd -- <sheet.webp or .png>

const OUT := "res://ui/wrist_ui/g07/"
## The sheet's pictures, in reading order.
const IDS := ["screwdriver", "flashlight", "pliers", "cloth", "coil", "tape", "fuse", "module"]
## Where the columns and rows meet (px).
const COLS := [0, 440, 765, 1140, 1536]
const ROWS := [0, 480, 1024]
## The most room a picture takes (px of the design), glow aside.
const PICTURE := Vector2(256, 215)
const ICON := Vector2(56, 40)
## Glow kept round a picture (px of the sheet).
const GLOW := 22
## How bright a picture's solid part is at least.
const SOLID := 0.62
## The sheet has a dark haze round everything: gone below the first
## brightness, whole from the second.
const HAZE := [0.14, 0.34]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var sheet: Image = Image.load_from_file(args[0]) if args.size() == 1 else null
	if sheet == null or sheet.get_size() != Vector2i(COLS[-1], ROWS[-1]):
		print("usage: -- <the 1536 x 1024 sheet>")
		quit(1)
		return
	sheet.convert(Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for i in IDS.size():
		var c := i % 4
		var r := i / 4
		var cell := sheet.get_region(Rect2i(COLS[c], ROWS[r], COLS[c + 1] - COLS[c], ROWS[r + 1] - ROWS[r]))
		var solid := _solid_rect(cell)
		_save(cell, solid, PICTURE, OUT + "item_%s.png" % IDS[i])
		_save(cell, solid, ICON, OUT + "item_%s_icon.png" % IDS[i])
		print(IDS[i], " ", solid)
	quit()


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
