class_name CeilingLight
extends Node3D

## A ceiling light: the user's light fixture (Meshy, full model and
## textures, ship/models/wall_light/), mounting plate up against the ceiling,
## lying along the ship (+Z). Only its bulb glows (wall_light_glow.png, made
## by tools/make_wall_light_glow.gd), and the glow follows the room light it
## belongs to: its parent OmniLight3D, which hangs just under the bulb. So
## when that light dims, turns amber on backup power, flickers or goes dead,
## the bulb does the same, and the light in the room reads as coming from it.
##
## Placed as the light's child at the ceiling (tools/build_scenes.gd
## _ceiling_light). The light doesn't light its own fixture (a light a few
## centimetres from the metal would blow it out to white): the fixture is on
## its own render layer, which the light leaves out.
## Built at runtime: a saved scene holds only this node.

const MODEL := "res://ship/models/wall_light/wall_light.glb"
const GLOW := "res://ship/models/wall_light/wall_light_glow.png"
## Model units: 1.9 long along its Y, mounting plate on its -Z side.
const SCALE := 0.85
const PLATE := 0.195
## How far below the plate the bulb's light sits (ship metres): just under
## the fixture, which hangs 0.33 m.
const LIGHT_DROP := 0.39
const LAYER := 1 << 11
## Bulb brightness for the light's energy: BULB_GLOW * sqrt(energy). A bulb
## looks far brighter than the room it lights, dim ones most of all (a
## backup-power glow still reads as a lit bulb).
const BULB_GLOW := 2.5

var _mats: Array[StandardMaterial3D] = []
var _light: Light3D
var _seen := -1.0
var _seen_color := Color()


func _ready() -> void:
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	model.name = "Model"
	# Model Y along the ship (+Z), its plate (-Z) up against the ceiling.
	model.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN).scaled(Vector3.ONE * SCALE),
		Vector3(0, -PLATE * SCALE, 0))
	add_child(model)
	var glow := load(GLOW) as Texture2D
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.layers = LAYER
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s) as StandardMaterial3D
			if src == null:
				continue
			var mat := src.duplicate() as StandardMaterial3D
			# Meshy marks it all fully metallic: in a dim room that shows the
			# sky's reflection, a flat sheen over its painted detail.
			mat.metallic = minf(mat.metallic, 0.35)
			mat.emission_enabled = true
			mat.emission_texture = glow
			# Multiply: the colour shows only where the mask is (the bulb);
			# Add would put it over the whole fixture.
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission_energy_multiplier = 0.0
			m.set_surface_override_material(s, mat)
			_mats.append(mat)
	_light = get_parent() as Light3D
	if _light:
		_light.light_cull_mask &= ~LAYER
	_follow()


func _process(_delta: float) -> void:
	_follow()


## The bulb as bright, and as coloured, as its light.
func _follow() -> void:
	var e := _light.light_energy if _light else 0.0
	var c := _light.light_color if _light else Color.BLACK
	if is_equal_approx(e, _seen) and c.is_equal_approx(_seen_color):
		return
	_seen = e
	_seen_color = c
	for m in _mats:
		m.emission = c
		m.emission_energy_multiplier = BULB_GLOW * sqrt(maxf(e, 0.0))
