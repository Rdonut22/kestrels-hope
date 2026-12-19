class_name HaleNotebook
extends Node3D

## Hale's note: the user's weathered notebook (Meshy, full model and
## textures, ship/models/notebook/) lying open, pages up, with the note
## handwritten on its right-hand page.
##
## The handwriting is baked into hale_note_ink.png by
## tools/make_hale_note_ink.gd (Caveat, ui/fonts/Caveat.ttf, OFL; the text is
## ui/letter_view.gd's HALE_NOTE, so re-run the tool if that changes). It
## lies on a thin sheet that follows the page's curve (hale_note_page.res,
## tools/make_hale_note_mesh.gd), mipmapped so it stays sharp up close and
## steady from across the room.
##
## Placement: this node's origin is the notebook's underside centre, its
## pages facing +Y, spine along Z. Built at runtime.

const MODEL := "res://ship/models/notebook/notebook.glb"
const PAGE_MESH := "res://ship/models/notebook/hale_note_page.res"
const INK := "res://ship/models/notebook/hale_note_ink.png"
## The model: 1.9 x 1.36 open, pages facing +Z, underside at z -0.064.
## SCALE makes it a 30 x 22 cm notebook.
const SCALE := 0.16
const UNDERSIDE := 0.064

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
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(INK)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# Ink has a slight sheen next to the paper.
	mat.roughness = 0.6
	_sheet.material_override = mat
