@tool
class_name Chefbot
extends Node3D

## The galley's cooking robot (the user's model, cooking/models/chefbot.glb)
## hanging from a ceiling track over the window counter. Not working yet: it
## waits parked on its track, a status light breathing on its carriage.
## Added by ship/galley_windows.gd; can be dropped into any scene alone.
##
## Axes: the track runs along Z under a ceiling at y = ceiling_y (this
## node's origin is the floor under the track's middle line, x = 0). The
## robot faces -X (into the galley from the windows). Everything but the
## robot is generated in code: rail, hangers, end stops, carriage.

const MODEL := "res://cooking/models/chefbot.glb"

## Height of the ceiling the track hangs from.
@export var ceiling_y := 3.0:
	set(v):
		ceiling_y = v
		_queue_rebuild()
## The track's two ends (z).
@export var track_from := -6.62:
	set(v):
		track_from = v
		_queue_rebuild()
@export var track_to := -3.58:
	set(v):
		track_to = v
		_queue_rebuild()
## Where the robot is parked along the track (z).
@export var park_z := -6.15:
	set(v):
		park_z = v
		_queue_rebuild()
## The robot's height, mount plate to the tips of its tools.
@export var bot_height := 0.9:
	set(v):
		bot_height = v
		_queue_rebuild()
## How many hangers hold the rail to the ceiling.
@export_range(2, 8) var hangers := 3:
	set(v):
		hangers = v
		_queue_rebuild()

# The rail's section: a steel channel, open at the bottom for the carriage.
const RAIL_W := 0.09
const RAIL_H := 0.07
const RAIL_T := 0.012
const HANGER_GAP := 0.1      # ceiling to the rail's top
const CARRIAGE := Vector3(0.15, 0.07, 0.26)

var _mats := {}
var _pending := false
var _light: MeshInstance3D
var _t := 0.0


func _ready() -> void:
	_rebuild()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _pending:
		return
	_pending = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	for c in get_children():
		c.free()
	_materials()
	var track := Node3D.new()
	track.name = "Track"
	add_child(track)
	_build_rail(track)
	var carriage := Node3D.new()
	carriage.name = "Carriage"
	carriage.position = Vector3(0, _rail_bottom(), park_z)
	add_child(carriage)
	_build_carriage(carriage)
	_build_bot(carriage)


func _process(delta: float) -> void:
	if _light == null or Engine.is_editor_hint():
		return
	_t += delta
	var m: StandardMaterial3D = _mats["led"]
	m.emission_energy_multiplier = 1.2 + 0.9 * (0.5 + 0.5 * sin(_t * 1.6))


# ------------------------------------------------------------ parts

func _rail_top() -> float:
	return ceiling_y - HANGER_GAP


func _rail_bottom() -> float:
	return _rail_top() - RAIL_H


## The rail: a channel along Z (top web and two flanges), end stops, and
## hangers (a rod and a ceiling plate each).
func _build_rail(parent: Node3D) -> void:
	var mb := ProcMesh.Builder.new()
	var len := track_to - track_from
	var mid := (track_from + track_to) * 0.5
	var top := _rail_top()
	var hw := RAIL_W * 0.5
	ProcMesh.box(mb, "steel", Vector3(0, top - RAIL_T * 0.5, mid), Vector3(RAIL_W, RAIL_T, len))
	for sx in [-1.0, 1.0]:
		ProcMesh.box(mb, "steel", Vector3(sx * (hw - RAIL_T * 0.5), top - RAIL_T - (RAIL_H - RAIL_T) * 0.5, mid),
			Vector3(RAIL_T, RAIL_H - RAIL_T, len))
		# The flanges' turned-in lips, which the carriage's wheels run on.
		ProcMesh.box(mb, "steel", Vector3(sx * (hw - RAIL_T * 1.5), _rail_bottom() + RAIL_T * 0.5, mid),
			Vector3(RAIL_T, RAIL_T, len))
	for z in [track_from, track_to]:
		var inward := signf(mid - z)
		ProcMesh.box(mb, "dark", Vector3(0, top - RAIL_H * 0.5, z - inward * 0.015), Vector3(RAIL_W + 0.02, RAIL_H + 0.02, 0.03))
		ProcMesh.box(mb, "amber", Vector3(0, top - RAIL_H * 0.5, z + inward * 0.004), Vector3(RAIL_W + 0.004, 0.02, 0.012))
	for i in hangers:
		var z := lerpf(track_from + 0.25, track_to - 0.25, float(i) / float(hangers - 1))
		ProcMesh.box(mb, "dark", Vector3(0, ceiling_y - 0.006, z), Vector3(0.16, 0.012, 0.16))
		ProcMesh.box(mb, "steel", Vector3(0, top + HANGER_GAP * 0.5, z), Vector3(0.03, HANGER_GAP - 0.012, 0.03))
		ProcMesh.box(mb, "dark", Vector3(0, top + 0.008, z), Vector3(RAIL_W + 0.016, 0.016, 0.06))
	var mi := MeshInstance3D.new()
	mi.name = "Rail"
	mi.mesh = mb.commit(_mats)
	parent.add_child(mi)


## The carriage: a housing under the rail, wheels up inside the channel, a
## status light on the side facing the galley. Its origin is at the rail's
## bottom; the robot hangs from its underside.
func _build_carriage(parent: Node3D) -> void:
	var mb := ProcMesh.Builder.new()
	var hw := RAIL_W * 0.5
	ProcMesh.box(mb, "dark", Vector3(0, -CARRIAGE.y * 0.5 - 0.004, 0), CARRIAGE)
	ProcMesh.box(mb, "steel", Vector3(0, -CARRIAGE.y - 0.012, 0), Vector3(CARRIAGE.x - 0.03, 0.016, CARRIAGE.z - 0.04))
	# Up through the slot between the rail's lips, to the wheels inside.
	ProcMesh.box(mb, "steel", Vector3(0, 0.012, 0), Vector3(RAIL_W - RAIL_T * 4.0 - 0.01, 0.024, CARRIAGE.z - 0.06))
	# Wheels (hidden inside the channel, riding on its lips).
	for z in [-0.08, 0.08]:
		for sx in [-1.0, 1.0]:
			ProcMesh.box(mb, "dark", Vector3(sx * (hw - RAIL_T * 2.0 - 0.006), RAIL_T + 0.014, z), Vector3(0.012, 0.026, 0.026))
	var body := MeshInstance3D.new()
	body.name = "Housing"
	body.mesh = mb.commit(_mats)
	parent.add_child(body)
	var led := BoxMesh.new()
	led.size = Vector3(0.004, 0.012, 0.12)
	_light = MeshInstance3D.new()
	_light.name = "StatusLight"
	_light.mesh = led
	_light.material_override = _mats["led"]
	_light.position = Vector3(-CARRIAGE.x * 0.5 - 0.002, -CARRIAGE.y * 0.5, 0)
	_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(_light)


## The robot, its mount plate to the carriage's underside, facing -X.
func _build_bot(parent: Node3D) -> void:
	var bot := CookProps.model(MODEL, bot_height)
	bot.name = "Bot"
	bot.position = Vector3(0, -CARRIAGE.y - 0.02 - bot_height, 0)
	bot.rotation.y = -PI * 0.5
	parent.add_child(bot)


# ------------------------------------------------------------ helpers

func _materials() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.58, 0.56, 0.53)
	steel.metallic = 0.75
	steel.roughness = 0.32
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.13, 0.13, 0.135)
	dark.metallic = 0.5
	dark.roughness = 0.4
	var amber := StandardMaterial3D.new()
	amber.albedo_color = Color(0.95, 0.55, 0.12)
	amber.roughness = 0.5
	var led := StandardMaterial3D.new()
	led.albedo_color = Color(1.0, 0.6, 0.2)
	led.emission_enabled = true
	led.emission = Color(1.0, 0.55, 0.15)
	led.emission_energy_multiplier = 1.5
	led.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats = {"steel": steel, "dark": dark, "amber": amber, "led": led}
