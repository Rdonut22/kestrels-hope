extends SceneTree

## Bakes Hale's handwriting for his notebook (ship/hale_notebook.gd) into
## ship/models/notebook/hale_note_ink.png: the note in ink on a transparent
## page, laid on the notebook's ruled lines. It needs a window (fonts are
## drawn by the renderer), so it opens one briefly:
##   godot --path . --script tools/make_hale_note_ink.gd
##
## The image covers the right-hand page's writing area
## (tools/make_hale_note_mesh.gd): x 0.04..0.92, y 0.62..-0.62 in model units.
## Words are drawn whole so Caveat's own varied, joined letter forms do the
## work; on top of that the hand drifts a little along each line, each word
## sits a touch higher or lower, and the pen's pressure varies word to word.

const OUT := "res://ship/models/notebook/hale_note_ink.png"
const FONT := "res://ui/fonts/Caveat.ttf"
const LetterView := preload("res://ui/letter_view.gd")
const PAGE_X := Vector2(0.04, 0.92)
const PAGE_Y := Vector2(0.62, -0.62)
## The ruled lines: the first at y 0.542, every 0.0492 (measured off the
## model's texture).
const LINE_TOP := 0.542
const LINE_STEP := 0.0492
const LINES := 23
const SIZE := Vector2i(2048, 2880)
const INK := Color(0.07, 0.09, 0.22)

var _font: Font


func _initialize() -> void:
	_font = load(FONT)
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var pen := Control.new()
	pen.size = Vector2(SIZE)
	pen.draw.connect(_draw_note.bind(pen))
	vp.add_child(pen)
	root.add_child(vp)
	_save.call_deferred(vp)


func _save(vp: SubViewport) -> void:
	# A few frames, so every glyph is in the font's atlas before the grab.
	for i in 6:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("saved ", OUT, " ", img.get_size())
	quit()


func _to_tex(x: float, y: float) -> Vector2:
	return Vector2((x - PAGE_X.x) / (PAGE_X.y - PAGE_X.x) * SIZE.x, (PAGE_Y.x - y) / (PAGE_Y.x - PAGE_Y.y) * SIZE.y)


func _draw_note(pen: Control) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	var line_px := LINE_STEP / (PAGE_Y.x - PAGE_Y.y) * SIZE.y
	var size := int(line_px * 0.78)
	var left := _to_tex(0.1, 0).x
	var right := _to_tex(0.87, 0).x
	var space := _font.get_string_size(" ", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 1.15
	# Wrap the note onto the ruled lines, a blank line between paragraphs.
	var lines: Array = []
	for para in LetterView.HALE_NOTE.split("\n"):
		if para.strip_edges().is_empty():
			lines.append("")
			continue
		var cur := ""
		for word in para.split(" "):
			var next := word if cur.is_empty() else cur + " " + word
			if _font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + space * next.count(" ") > right - left \
					and not cur.is_empty():
				lines.append(cur)
				cur = word
			else:
				cur = next
		lines.append(cur)
	var line_no := 1
	for ln: String in lines:
		if line_no >= LINES:
			break
		# The letters sit on the ruled line (a hand rides slightly above it).
		var base := _to_tex(0, LINE_TOP - line_no * LINE_STEP).y - line_px * 0.1
		var x := left + rng.randf_range(-4.0, 8.0)
		# The line drifts a little up or down as it goes across.
		var drift := rng.randf_range(-0.014, 0.01)
		var sz := size
		if ln.strip_edges() == "Hale":
			sz = int(size * 1.3)
			x += line_px * 2.0
		for word in ln.split(" ", false):
			var y := base + (x - left) * drift + rng.randf_range(-2.5, 2.5)
			var ink := INK
			ink.a = rng.randf_range(0.84, 0.96)
			var s := sz * rng.randf_range(0.97, 1.03)
			pen.draw_set_transform(Vector2(x, y), rng.randf_range(-0.015, 0.015), Vector2.ONE * (s / sz))
			pen.draw_string(_font, Vector2.ZERO, word, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, ink)
			x += _font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x * (s / sz) \
				+ space * rng.randf_range(0.85, 1.2)
		pen.draw_set_transform(Vector2.ZERO)
		line_no += 1
