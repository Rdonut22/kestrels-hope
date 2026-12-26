extends SceneTree

## Turns the G-07 terminal asset pack (crops of the approved design) into
## the parts the wrist terminal's screen is drawn from (ui/wrist_ui/g07):
##   - the design's dark screen behind each crop becomes transparent, glow
##     kept, so the parts sit on the screen without a box round them;
##   - the middle of each blank control is rebuilt from one clean column,
##     clearing what was left of the letters painted out of it.
## The items' pictures come from their own sheet: tools/make_g07_items.gd.
## No window:
##   godot --headless --path . -s tools/make_g07_kit.gd -- <unzipped pack>

const OUT := "res://ui/wrist_ui/g07/"
## Parts used as they are.
const PLAIN := ["crt_background", "scanlines"]
## Crop -> name in the kit.
const KEYED := {"battery": "battery", "signal": "signal", "preview_corner": "preview_corner",
	"active_tab": "active_tab", "inactive_tab": "inactive_tab", "selection": "selection", "equip": "equip", "drop": "drop"}
## The logo in reference.png.
const LOGO := Rect2i(180, 82, 84, 70)
## The screen behind the controls.
const CONTROL_BACK := Color("#40240b")
## Blank controls: [first column, last column, clean column to fill from].
const CLEAN := {"active_tab": [30, 188, 100], "inactive_tab": [30, 140, 85], "selection": [30, 410, 250],
	"equip": [30, 280, 150], "drop": [40, 300, 150]}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -- <folder of the unzipped G07 pack>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for n: String in PLAIN:
		_load(args[0], n).save_png(OUT + n + ".png")
	# The pack's logo crop stops short of its right edge: cut whole from the
	# reference picture instead.
	var logo := _load(args[0], "reference").get_region(LOGO)
	_key(logo, _edge_colour(logo), 0.1)
	logo.save_png(OUT + "logo.png")
	for n: String in KEYED:
		var im := _load(args[0], n)
		if CLEAN.has(n):
			for x in range(CLEAN[n][0], CLEAN[n][1] + 1):
				im.blit_rect(im, Rect2i(CLEAN[n][2], 0, 1, im.get_height()), Vector2i(x, 0))
			_key(im, CONTROL_BACK, 0.0)
		else:
			_key(im, _edge_colour(im), 0.1)
		im.save_png(OUT + KEYED[n] + ".png")
	print("G-07 kit written to ", OUT)
	quit()


func _load(dir: String, n: String) -> Image:
	var im := Image.load_from_file(dir.path_join(n + ".png"))
	im.convert(Image.FORMAT_RGBA8)
	return im


## What's behind a picture: the brighter side of its border pixels, so the
## glow cut off at the crop's edge goes too.
func _edge_colour(im: Image) -> Color:
	var edge: Array[Color] = []
	for x in im.get_width():
		edge.append(im.get_pixel(x, 0))
		edge.append(im.get_pixel(x, im.get_height() - 1))
	for y in im.get_height():
		edge.append(im.get_pixel(0, y))
		edge.append(im.get_pixel(im.get_width() - 1, y))
	edge.sort_custom(func(a: Color, b: Color) -> bool: return a.v < b.v)
	return edge[edge.size() * 8 / 10]


## Turns `bg` transparent, everything brighter keeping its colour; `cut`
## is how much of the faintest glow goes with it.
func _key(im: Image, bg: Color, cut: float) -> void:
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			var a := 0.0
			for k in 3:
				a = maxf(a, (c[k] - bg[k]) / (1.0 - bg[k]))
			# Faint noise in the dark goes entirely.
			var keep := a * smoothstep(0.015 + cut * 0.3, 0.07 + cut * 2.0, a)
			if keep <= 0.0:
				im.set_pixel(x, y, Color(1.0, 0.68, 0.29, 0.0))
				continue
			var o := Color(0, 0, 0, keep)
			for k in 3:
				o[k] = clampf((c[k] - bg[k] * (1.0 - a)) / a, 0.0, 1.0)
			im.set_pixel(x, y, o)
