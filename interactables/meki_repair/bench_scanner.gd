class_name BenchScanner
extends Node3D

## The scanner over the repair bench (the user's concept art, December 2026):
## a long armoured bar on a strut from the pegboard, a warm work light along
## its front edge, and a slot underneath where a small emitter runs from end
## to end, dropping a thin sheet of light on whatever's below.
##
## Origin: the middle of its underside. X along the bench (screen right), Y
## up, Z towards Gana. The strut goes back and up to ARM_TO.

const SIZE := Vector3(0.46, 0.06, 0.13)
const TRAVEL := 0.2
const ARM_TO := Vector3(0.3, 0.5, -0.6)

## Height of the sheet of light: from here down to the bench.
var drop := 0.5
var _carriage: Node3D
var _sheet: MeshInstance3D
var _sheet_mat: StandardMaterial3D
var _tube: StandardMaterial3D
var _lens: StandardMaterial3D
var _led: StandardMaterial3D
var _lamp: SpotLight3D
var _lamp_tween: Tween


func _ready() -> void:
	name = "BenchScanner"
	var s := SIZE
	_tube = RepairParts.glow(Color(1.0, 0.7, 0.34), 0.0)
	_lens = RepairParts.glow(Color(1.0, 0.86, 0.62), 0.0)
	_led = RepairParts.glow(Color(1.0, 0.45, 0.1), 0.0)
	var mats := {
		"Case": RepairParts.aged(Color(0.21, 0.20, 0.185), 0.0, 0.62, {"painted": 1.0, "rust": 0.42, "runs": 0.6, "grime": 0.35, "wear": 0.9}),
		"Steel": RepairParts.aged(Color(0.27, 0.26, 0.24), 0.9, 0.55, {"rust": 0.5, "grime": 0.4, "wear": 0.8}),
		"Zinc": RepairParts.aged(Color(0.4, 0.39, 0.36), 0.9, 0.5, {"rust": 0.4, "grime": 0.5, "wear": 0.6}),
		"Arm": RepairParts.aged(Color(0.40, 0.085, 0.03), 0.0, 0.6, {"painted": 1.0, "rust": 0.45, "runs": 0.6, "grime": 0.35, "wear": 0.8}),
		"Stripe": RepairParts.aged(Color(0.72, 0.27, 0.05), 0.0, 0.6, {"painted": 1.0, "rust": 0.4, "grime": 0.35, "wear": 0.8}),
		"Dark": RepairParts.aged(Color(0.02, 0.02, 0.02), 0.2, 0.8, {"rust": 0.0, "grime": 0.4}),
		"Cable": RepairParts.aged(Color(0.03, 0.028, 0.026), 0.0, 0.8, {"rust": 0.0, "grime": 0.4}),
	}
	var k := RepairParts.Kit.new()
	var case := k.on("Case")
	# The body, in two rails with the slot between them, and its lid.
	for z: float in [-1.0, 1.0]:
		RepairParts.box(case, Vector3(0, s.y * 0.3, z * s.z * 0.3), Vector3(s.x, s.y * 0.6, s.z * 0.4), 0.005)
	RepairParts.box(case, Vector3(0, s.y * 0.72, 0), Vector3(s.x * 0.985, s.y * 0.5, s.z * 0.94), 0.007)
	RepairParts.box(k.on("Dark"), Vector3(0, s.y * 0.42, 0), Vector3(s.x * 0.94, 0.004, s.z * 0.24))
	for x: float in [-1.0, 1.0]:
		# Armoured ends, bolted on.
		RepairParts.box(case, Vector3(x * (s.x * 0.5 - 0.014), s.y * 0.5, 0), Vector3(0.05, s.y * 1.12, s.z * 1.08), 0.008)
		RepairParts.box(k.on("Steel"), Vector3(x * 0.2, s.y + 0.002, 0), Vector3(0.03, 0.006, s.z * 0.7), 0.0015)
		for y: float in [0.25, 0.8]:
			RepairParts.screw(k, Vector3(x * (s.x * 0.5 - 0.014), s.y * y, s.z * 0.54), 0.0055, x * 0.7 + y)
	# Rails the emitter rides on.
	for z: float in [-0.011, 0.011]:
		RepairParts.rod(k.on("Steel"), Vector3(-s.x * 0.47, 0.012, z), Vector3(s.x * 0.47, 0.012, z), 0.0025, 10)
	# Hazard stripes on the front, right of the middle.
	for i in 4:
		var sheared := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0.6, 1, 0), Vector3(0, 0, 1)), Vector3(0.075 + i * 0.022, s.y * 0.55, s.z * 0.5))
		RepairParts.box(k.on("Stripe"), Vector3.ZERO, Vector3(0.0115, 0.022, 0.0016), 0.0004, sheared)
	# A cable from its back, up along the strut.
	RepairParts.wire(k.on("Cable"), [Vector3(0.05, s.y, -0.03), Vector3(0.09, s.y + 0.07, -0.07), ARM_TO * 0.45 + Vector3(0.03, 0.0, 0.03),
		ARM_TO * 0.75 + Vector3(0.035, 0.0, 0.02), ARM_TO + Vector3(0.03, 0.02, 0.01)], 0.005)
	# The strut: knuckle, painted tube, collar and wall plate.
	var knuckle := Vector3(0.1, s.y + 0.03, -0.02)
	RepairParts.box(k.on("Steel"), Vector3(0.1, s.y + 0.012, -0.02), Vector3(0.05, 0.03, 0.05), 0.004)
	RepairParts.rod(k.on("Steel"), knuckle - Vector3(0.034, 0, 0), knuckle + Vector3(0.034, 0, 0), 0.02, 20)
	RepairParts.rod(k.on("Arm"), knuckle, ARM_TO, 0.017, 20)
	var way := (ARM_TO - knuckle).normalized()
	for t: float in [0.05, 0.4]:
		RepairParts.rod(k.on("Steel"), knuckle + way * t, knuckle + way * (t + 0.03), 0.0215, 20)
	RepairParts.rod(k.on("Steel"), ARM_TO - Vector3(0.035, 0, 0), ARM_TO + Vector3(0.035, 0, 0), 0.024, 20)
	RepairParts.box(k.on("Steel"), ARM_TO - Vector3(0, 0, 0.028), Vector3(0.1, 0.13, 0.014), 0.003)
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		RepairParts.screw(k, ARM_TO + Vector3(q.x * 0.038, q.y * 0.052, -0.021), 0.006, q.x + q.y * 0.4)
	k.commit(self, "Body", mats)
	# The light tube along the front's lower edge, and the power lamp.
	var g := RepairParts.Kit.new()
	RepairParts.rod(g.on("Tube"), Vector3(-s.x * 0.4, -0.001, s.z * 0.33), Vector3(s.x * 0.4, -0.001, s.z * 0.33), 0.006, 12)
	RepairParts.rod(g.on("Led"), Vector3(-0.17, s.y * 0.6, s.z * 0.47), Vector3(-0.17, s.y * 0.6, s.z * 0.5 + 0.001), 0.004, 12)
	g.commit(self, "Lights", {"Tube": _tube, "Led": _led})
	_carriage = Node3D.new()
	_carriage.name = "Emitter"
	add_child(_carriage)
	var c := RepairParts.Kit.new()
	RepairParts.box(c.on("Steel"), Vector3(0, 0.012, 0), Vector3(0.026, 0.016, 0.03), 0.002)
	RepairParts.box(c.on("Lens"), Vector3(0, 0.0032, 0), Vector3(0.004, 0.003, 0.024), 0.0005)
	c.commit(_carriage, "Emitter", {"Steel": mats["Steel"], "Lens": _lens})
	# The sheet itself, barely there: what it falls on is what shows it.
	_sheet = MeshInstance3D.new()
	_sheet.name = "Sheet"
	var im := ImmediateMesh.new()
	_sheet.mesh = im
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for v: Array in [[-0.012, 0.0, 0.5], [0.012, 0.0, 0.5], [0.2, -1.0, 0.06], [-0.012, 0.0, 0.5], [0.2, -1.0, 0.06], [-0.2, -1.0, 0.06]]:
		im.surface_set_color(Color(1, 1, 1, v[2]))
		im.surface_add_vertex(Vector3(0, v[1], v[0]))
	im.surface_end()
	_sheet_mat = StandardMaterial3D.new()
	_sheet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sheet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sheet_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_sheet_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sheet_mat.vertex_color_use_as_albedo = true
	_sheet.material_override = _sheet_mat
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.visible = false
	_carriage.add_child(_sheet)
	_lamp = SpotLight3D.new()
	_lamp.name = "WorkLight"
	_lamp.position = Vector3(0, -0.004, s.z * 0.33)
	_lamp.rotation.x = -PI * 0.5 - 0.12
	_lamp.light_color = Color(1.0, 0.84, 0.64)
	_lamp.spot_range = 1.5
	_lamp.spot_angle = 62.0
	_lamp.spot_angle_attenuation = 0.7
	_lamp.light_energy = 0.0
	_lamp.shadow_enabled = true
	_lamp.shadow_bias = 0.01
	_lamp.visible = false
	add_child(_lamp)
	set_sweep(0.0, 0.0)


## The work light: on with a stutter, off with a fade.
func light(on: bool, seconds := 0.4) -> void:
	if _lamp_tween:
		_lamp_tween.kill()
	_lamp_tween = create_tween()
	var from := _lamp.light_energy
	if on:
		_lamp.visible = true
		for e: float in [0.5, 0.08, 0.7, 0.35, 1.0]:
			_lamp_tween.tween_method(_set_light, from, e, seconds / 5.0)
			from = e
	else:
		_lamp_tween.tween_method(_set_light, from, 0.0, seconds)
		_lamp_tween.tween_callback(func() -> void: _lamp.visible = false)


func _set_light(level: float) -> void:
	_lamp.light_energy = 0.62 * level
	_tube.emission_energy_multiplier = 3.2 * level
	_led.emission_energy_multiplier = 3.0 * level


## The emitter `along` its run (0 left .. 1 right), its sheet at `level`.
func set_sweep(along: float, level: float) -> void:
	_carriage.position.x = lerpf(-TRAVEL, TRAVEL, along)
	_lens.emission_energy_multiplier = 5.0 * level
	_sheet.visible = level > 0.0
	_sheet.scale.y = drop
	_sheet_mat.albedo_color = Color(1.0, 0.86, 0.62) * (0.16 * level)


func emitter() -> Vector3:
	return _carriage.global_position
