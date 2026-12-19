class_name HaleNotebook
extends Node3D

## Hale's note: the user's weathered notebook (Meshy, full model and
## textures, ship/models/notebook/) lying open, pages up, with the note
## handwritten on its right-hand page. The writing sits on the ruled lines,
## in Caveat (ui/fonts/Caveat.ttf, OFL) with each letter a little different
## (size, tilt, baseline, ink) so it reads as a pen, not a font.
##
## The writing lies on a thin sheet that follows the page's curve
## (hale_note_page.res, tools/make_hale_note_mesh.gd). It's drawn once in a
## SubViewport when the notebook is built, copied to a texture with mipmaps
## (sharp up close, no shimmer far off), and the viewport freed.
##
## Placement: this node's origin is the notebook's underside centre, its
## pages facing +Y, spine along Z. Built at runtime.

const MODEL := "res://ship/models/notebook/notebook.glb"
const PAGE_MESH := "res://ship/models/notebook/hale_note_page.res"
const FONT := "res://ui/fonts/Caveat.ttf"
const LetterView := preload("res://ui/letter_view.gd")
## The model: 1.9 x 1.36 open, pages facing +Z, underside at z -0.064.
## SCALE makes it a 30 x 22 cm notebook.
const SCALE := 0.16
const UNDERSIDE := 0.064
## The writing sheet's page area (model units, tools/make_hale_note_mesh.gd)
## and the ruled lines on it: the first at y 0.542, every 0.0492.
const PAGE_X := Vector2(0.04, 0.92)
const PAGE_Y := Vector2(0.62, -0.62)
const LINE_TOP := 0.542
const LINE_STEP := 0.0492
const LINES := 23
## The handwriting texture (the page area's shape).
const TEX := Vector2i(1420, 2000)
const INK := Color(0.09, 0.1, 0.2)

@export var text := LetterView.HALE_NOTE

var _sheet: MeshInstance3D


func _ready() -> void:
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	model.name = "Model"
	# Model +Z (the pages) up, its +Y away from the reader (-Z).
	model.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP).scaled(Vector3.ONE * SCALE),
		Vector3(0, UNDERSIDE * SCALE, 0))
	add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s) as StandardMaterial3D
			if src and src.metallic > 0.35:
				# Meshy marks it metallic: paper isn't.
				var mat := src.duplicate() as StandardMaterial3D
				mat.metallic = 0.0
				m.set_surface_override_material(s, mat)
	_sheet = MeshInstance3D.new()
	_sheet.name = "Writing"
	_sheet.mesh = load(PAGE_MESH)
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(_sheet)
	_write.call_deferred()


## Draws the note into a viewport, then keeps it as a mipmapped texture.
func _write() -> void:
	var vp := SubViewport.new()
	vp.size = TEX
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var pen := Control.new()
	pen.size = Vector2(TEX)
	pen.draw.connect(_draw_note.bind(pen))
	vp.add_child(pen)
	add_child(vp)
	await RenderingServer.frame_post_draw
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var img := vp.get_texture().get_image() if vp.get_texture() else null
	if img and not img.is_empty():
		img.generate_mipmaps()
		mat.albedo_texture = ImageTexture.create_from_image(img)
	_sheet.material_override = mat
	vp.queue_free()


## Texture position of a point on the page (model units).
func _to_tex(x: float, y: float) -> Vector2:
	return Vector2((x - PAGE_X.x) / (PAGE_X.y - PAGE_X.x) * TEX.x, (PAGE_Y.x - y) / (PAGE_Y.x - PAGE_Y.y) * TEX.y)


func _draw_note(pen: Control) -> void:
	var font := load(FONT) as Font
	var rng := RandomNumberGenerator.new()
	rng.seed = 1137
	var line_px := LINE_STEP / (PAGE_Y.x - PAGE_Y.y) * TEX.y
	var size := int(line_px * 0.95)
	var left := _to_tex(0.1, 0).x
	var right := _to_tex(0.86, 0).x
	# Lay the words out on the ruled lines, a blank line between paragraphs.
	var lines: Array = []
	for para in text.split("\n"):
		if para.strip_edges().is_empty():
			lines.append("")
			continue
		var cur := ""
		for word in para.split(" "):
			var next := word if cur.is_empty() else cur + " " + word
			if font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > right - left and not cur.is_empty():
				lines.append(cur)
				cur = word
			else:
				cur = next
		lines.append(cur)
	# Hurried: the hand drifts a little across each line and down the page.
	var line_no := 1
	for ln: String in lines:
		if line_no >= LINES:
			break
		var base := _to_tex(0, LINE_TOP - line_no * LINE_STEP).y - line_px * 0.12
		var x := left + rng.randf_range(-6.0, 10.0) + line_no * 1.5
		var drift := rng.randf_range(-0.012, 0.012)
		var signature := ln.strip_edges() == "Hale"
		var sz := int(size * (1.25 if signature else 1.0))
		if signature:
			x += line_px * 1.5
		for i in ln.length():
			var ch := ln[i]
			var adv := font.get_char_size(ch.unicode_at(0), sz).x
			if ch != " ":
				var s := sz * rng.randf_range(0.94, 1.06)
				var y := base + (x - left) * drift + rng.randf_range(-1.6, 1.6)
				var tilt := rng.randf_range(-0.05, 0.05) - 0.05
				var ink := INK
				ink.a = rng.randf_range(0.8, 0.97)
				pen.draw_set_transform(Vector2(x, y), tilt, Vector2.ONE * (s / sz))
				pen.draw_char(font, Vector2.ZERO, ch, sz, ink)
				# A second, fainter pass slightly off: the pen's uneven line.
				ink.a *= 0.35
				pen.draw_char(font, Vector2(0.7, 0.4), ch, sz, ink)
			x += adv * rng.randf_range(0.97, 1.04)
		pen.draw_set_transform(Vector2.ZERO)
		line_no += 1
