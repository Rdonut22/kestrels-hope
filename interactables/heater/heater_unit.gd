class_name HeaterUnit
extends Node3D

## The cabin heater on engineering's wall (the user's Meshy "Energy Light
## Module", models/heater_module.glb, full quality). Dark until the heater
## panel (heater_panel.gd) gives it power with a good coil; then its tubes
## and readouts warm up and glow, a warm light spills from them, it hums,
## and it heats the air around it (world/temperature/heat_source.gd).
##
## The model faces +Z; this node's origin is the middle of its back, which
## sits against the wall.

const MODEL := "res://interactables/heater/models/heater_module.glb"
const GLOW := preload("res://interactables/heater/heater_glow.gdshader")
const HUM := "res://audio/wreck/emergency_buzz.wav"
## Model units to metres (the model is 1.9 wide: about 0.72 m, what fits
## on the corridor wall beside the panel, under the exhaust duct).
const SCALE := 0.38
const BACK := 0.207      # the model's back, model units behind its centre

var _mats: Array[ShaderMaterial] = []
var _light: OmniLight3D
var _heat: HeatSource
var _hum: AudioStreamPlayer3D
var _power := 0.0
var _tween: Tween


func _ready() -> void:
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	model.scale = Vector3.ONE * SCALE
	model.position = Vector3(0, 0, BACK * SCALE)
	add_child(model)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var src := mi.get_active_material(0) as StandardMaterial3D
		var m := ShaderMaterial.new()
		m.shader = GLOW
		if src:
			m.set_shader_parameter("albedo_texture", src.albedo_texture)
			m.set_shader_parameter("normal_texture", src.normal_texture)
			m.set_shader_parameter("orm_texture", src.roughness_texture)
		mi.material_override = m
		_mats.append(m)
	# The glow it throws: warm, soft, from just in front of the tubes.
	_light = OmniLight3D.new()
	_light.name = "Glow"
	_light.position = Vector3(0.05, 0.0, 0.26)
	_light.light_color = Color(1.0, 0.5, 0.2)
	_light.omni_range = 3.6
	_light.omni_attenuation = 1.6
	_light.light_energy = 0.0
	_light.shadow_enabled = true
	_light.light_specular = 0.6
	_light.visible = false
	add_child(_light)
	_heat = HeatSource.new()
	_heat.name = "Heat"
	_heat.degrees = 16.0
	_heat.radius = 7.0
	_heat.lit = false
	_heat.position = Vector3(0, 0, 0.5)
	add_child(_heat)
	_hum = AudioStreamPlayer3D.new()
	_hum.name = "Hum"
	_hum.stream = load(HUM)
	_hum.bus = AudioHub.BUS_AMBIENCE
	_hum.unit_size = 1.5
	_hum.volume_db = -30.0
	_hum.pitch_scale = 0.62
	add_child(_hum)
	_apply(0.0)


## On or off; warming up takes a few seconds (the tubes come up slowly).
func set_powered(on: bool, instant := false) -> void:
	if _tween:
		_tween.kill()
	_heat.lit = on
	if on and not _hum.playing:
		_hum.play()
	if instant:
		_apply(1.0 if on else 0.0)
		if not on:
			_hum.stop()
		return
	_tween = create_tween()
	_tween.tween_method(_apply, _power, 1.0 if on else 0.0, 4.5 if on else 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not on:
		_tween.tween_callback(_hum.stop)


func _apply(p: float) -> void:
	_power = p
	for m in _mats:
		m.set_shader_parameter("power", p)
	_light.visible = p > 0.01
	_light.light_energy = 1.5 * p
	_hum.volume_db = lerpf(-60.0, -30.0, p)


func _process(_delta: float) -> void:
	if _power <= 0.01:
		return
	var t := Time.get_ticks_msec() * 0.001
	var s := 0.5 + 0.5 * sin(t * 1.3) * sin(t * 0.37 + 1.0)
	for m in _mats:
		m.set_shader_parameter("shimmer", s)
	_light.light_energy = 1.5 * _power * (0.95 + 0.05 * s)
