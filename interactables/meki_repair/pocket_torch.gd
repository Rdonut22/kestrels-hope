class_name PocketTorch
extends Node3D

## Gana's welding torch, as the wrist terminal draws it: a squat gas canister
## with a valve knob, and a bent neck to a brass nozzle. Origin: the nozzle's
## tip; the flame goes out along -Z, the canister hangs back and below.

var _flame: Node3D
var _light: OmniLight3D
var _sparks: CPUParticles3D
var lit := false


func _ready() -> void:
	var mats := {
		"Paint": RepairParts.aged(Color(0.42, 0.13, 0.03), 0.0, 0.55, {"painted": 1.0, "rust": 0.35, "grime": 0.3, "wear": 0.9}),
		"Steel": RepairParts.aged(Color(0.33, 0.32, 0.30), 0.9, 0.45, {"rust": 0.35, "grime": 0.35, "wear": 0.8}),
		"Brass": RepairParts.aged(Color(0.5, 0.38, 0.2), 1.0, 0.42, {"rust": 0.25, "tone": Color(0.14, 0.15, 0.2), "grime": 0.3, "wear": 0.8}),
		"Dark": RepairParts.aged(Color(0.02, 0.02, 0.02), 0.2, 0.8, {"rust": 0.0}),
	}
	var k := RepairParts.Kit.new()
	RepairParts.rod(k.on("Brass"), Vector3(0, 0, 0), Vector3(0, 0, 0.034), 0.0072, 20)
	RepairParts.rod(k.on("Dark"), Vector3(0, 0, -0.0002), Vector3(0, 0, 0.002), 0.005, 16)
	RepairParts.rod(k.on("Steel"), Vector3(0, 0, 0.033), Vector3(0, 0, 0.038), 0.0062, 20)
	var neck := RepairParts.curve([Vector3(0, 0, 0.037), Vector3(0, -0.001, 0.055), Vector3(0, -0.010, 0.071), Vector3(0, -0.026, 0.080)], 6)
	for i in neck.size() - 1:
		RepairParts.rod(k.on("Steel"), neck[i], neck[i + 1] + (neck[i + 1] - neck[i]) * 0.2, 0.0042, 14)
	var top := Vector3(0, -0.024, 0.079)
	var down := Vector3(0, -0.94, 0.34).normalized()
	RepairParts.rod(k.on("Brass"), top, top + down * 0.014, 0.0095, 6)
	RepairParts.rod(k.on("Steel"), top + down * 0.012, top + down * 0.021, 0.0135, 20)
	RepairParts.rod(k.on("Paint"), top + down * 0.019, top + down * 0.030, 0.019, 24)
	RepairParts.rod(k.on("Paint"), top + down * 0.027, top + down * 0.087, 0.0245, 28)
	RepairParts.rod(k.on("Steel"), top + down * 0.083, top + down * 0.090, 0.0255, 28)
	# The valve, out to one side.
	var valve := top + down * 0.008
	RepairParts.rod(k.on("Steel"), valve, valve + Vector3(0.022, 0, 0), 0.0032, 12)
	RepairParts.rod(k.on("Brass"), valve + Vector3(0.02, 0, 0), valve + Vector3(0.029, 0, 0), 0.0092, 10)
	k.commit(self, "Torch", mats)
	_flame = Node3D.new()
	_flame.name = "Flame"
	add_child(_flame)
	for f: Array in [[0.0050, 0.040, Color(0.10, 0.26, 1.0), 1.3], [0.0026, 0.020, Color(0.65, 0.85, 1.0), 3.0]]:
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = f[0]
		c.height = f[1]
		c.radial_segments = 14
		mi.mesh = c
		mi.rotation.x = -PI * 0.5
		mi.position.z = -float(f[1]) * 0.5
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = (f[2] as Color) * float(f[3])
		m.albedo_color.a = 0.75
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flame.add_child(mi)
	_light = OmniLight3D.new()
	_light.name = "Arc"
	_light.position = Vector3(0, 0.004, -0.014)
	_light.light_color = Color(0.72, 0.82, 1.0)
	_light.omni_range = 0.55
	add_child(_light)
	# Sparks off the work, as the heater's coil throws them.
	_sparks = CPUParticles3D.new()
	_sparks.name = "Sparks"
	_sparks.position = Vector3(0, 0, -0.021)
	_sparks.amount = 60
	_sparks.lifetime = 0.42
	_sparks.direction = Vector3(0, 0.3, 1)
	_sparks.spread = 68.0
	_sparks.initial_velocity_min = 0.25
	_sparks.initial_velocity_max = 1.1
	_sparks.gravity = Vector3(0, -3.5, 0)
	_sparks.scale_amount_min = 0.3
	_sparks.scale_amount_max = 1.0
	_sparks.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.0022, 0.0022)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.8, 0.45)
	sm.emission_enabled = true
	sm.emission = Color(1.0, 0.62, 0.25)
	sm.emission_energy_multiplier = 6.0
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	q.material = sm
	_sparks.mesh = q
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1.0, 0.35, 0.08, 0.0))
	_sparks.color_ramp = fade
	add_child(_sparks)
	burn(false)


func burn(on: bool) -> void:
	lit = on
	_flame.visible = on
	_light.visible = on
	_sparks.emitting = on


func _process(_delta: float) -> void:
	if lit:
		_flame.scale = Vector3(1, 1, randf_range(0.85, 1.12))
		_light.light_energy = randf_range(0.35, 1.0)
