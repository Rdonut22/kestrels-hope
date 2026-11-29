@tool
class_name Chefbot
extends Node3D

## The galley's cooking robot (the user's model, cooking/models/chefbot.glb)
## hanging from a ceiling track over the window counter. Not working yet: it
## waits parked on its track, a status light breathing on its carriage.
## Every so often it idles about: turns to a new heading, glances at the
## stove, or glides along the track to a new spot (easing in and out, and
## swinging a little as it stops). Added by ship/galley_windows.gd; can be
## dropped into any scene alone.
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
## Idle wandering: seconds between moves (a random time in this range).
@export var idle_wait := Vector2(5.0, 12.0)
## Travel speed along the track (m/s) and turning speed (degrees/s).
@export var travel_speed := 0.22
@export var turn_speed := 55.0
## How far it keeps from the track's ends (its arms clear the galley's walls).
@export var end_clearance := 0.3
## Where the stove is along the track (z), for a glance now and then.
@export var stove_z := -5.1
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
var _carriage: Node3D
var _hinge: Node3D
var _swivel: Node3D
# Idle wandering: the heading (radians, 0 = facing the galley, -X) and the
# spot on the track it's going to, the wait until the next move, and the
# swing (a damped pendulum about the mount, from braking).
var _goal_z := 0.0
var _goal_yaw := 0.0
var _yaw := 0.0
var _vel := 0.0
var _wait := 3.0
var _swing := 0.0
var _swing_v := 0.0
var _rng := RandomNumberGenerator.new()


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
	_carriage = carriage
	_goal_z = park_z
	_yaw = 0.0
	_goal_yaw = 0.0
	_vel = 0.0
	_rng.randomize()
	_wait = _rng.randf_range(2.0, idle_wait.y)


func _process(delta: float) -> void:
	if _light == null or Engine.is_editor_hint():
		return
	_t += delta
	var m: StandardMaterial3D = _mats["led"]
	m.emission_energy_multiplier = 1.2 + 0.9 * (0.5 + 0.5 * sin(_t * 1.6))
	_wander(delta)


## Idle wandering: wait, pick a move, carry it out; then wait again.
func _wander(delta: float) -> void:
	if _carriage == null or _swivel == null or _hinge == null:
		return
	var z := _carriage.position.z
	var moving := absf(_goal_z - z) > 0.002 or absf(angle_difference(_yaw, _goal_yaw)) > 0.005
	if not moving:
		_wait -= delta
		if _wait <= 0.0:
			_pick_move(z)
			_wait = _rng.randf_range(idle_wait.x, idle_wait.y)
	# Travel: speed up and slow down smoothly (it eases in, and brakes in
	# time to stop on its spot).
	var to_go := _goal_z - z
	var brake := sqrt(2.0 * 0.35 * absf(to_go))
	var want := signf(to_go) * minf(travel_speed, brake)
	var old_vel := _vel
	_vel = move_toward(_vel, want, 0.35 * delta)
	if absf(to_go) < 0.003 and absf(_vel) < 0.02:
		_vel = 0.0
		z = _goal_z
	else:
		z += _vel * delta
	_carriage.position.z = z
	# Turning: eased towards the heading.
	var dy := angle_difference(_yaw, _goal_yaw)
	var step := deg_to_rad(turn_speed) * delta * clampf(absf(dy) / 0.35, 0.15, 1.0)
	_yaw += clampf(dy, -step, step)
	# Swing: speeding up or braking along the track tips it back or forward.
	# (In small steps, so a long frame or a hitch can't throw it about.)
	var accel := clampf((_vel - old_vel) / maxf(delta, 0.0001), -1.0, 1.0)
	var left := minf(delta, 0.25)
	while left > 0.0:
		var h := minf(left, 1.0 / 120.0)
		_swing_v += (-_swing * 9.0 - _swing_v * 1.6 - accel * 0.9) * h
		_swing += _swing_v * h
		left -= h
	_swing = clampf(_swing, -0.15, 0.15)
	_hinge.rotation.x = -_swing
	_swivel.rotation.y = -PI * 0.5 + _yaw


## The next idle move: a turn, a glance at the stove, or a trip along the
## track (often turning to face where it's going first, then back).
func _pick_move(z: float) -> void:
	var lo := minf(track_from, track_to) + end_clearance
	var hi := maxf(track_from, track_to) - end_clearance
	var r := _rng.randf()
	if r < 0.3:
		_goal_yaw = deg_to_rad(_rng.randf_range(-100.0, 100.0))
	elif r < 0.45:
		# Look at the stove (or back at the galley if it's right over it).
		_goal_yaw = 0.0 if absf(stove_z - z) < 0.3 else (deg_to_rad(-55.0) if stove_z > z else deg_to_rad(55.0))
	else:
		var target := _rng.randf_range(lo, hi)
		if absf(target - z) < 0.4:
			target = clampf(z + (0.8 if z < (lo + hi) * 0.5 else -0.8), lo, hi)
		_goal_z = target
		_goal_yaw = deg_to_rad(_rng.randf_range(-25.0, 25.0))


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
	# At the mount: a hinge (it swings along the track as it starts and
	# stops) and under it a swivel (it turns).
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = Vector3(0, -CARRIAGE.y - 0.02, 0)
	parent.add_child(_hinge)
	_swivel = Node3D.new()
	_swivel.name = "Swivel"
	_swivel.rotation.y = -PI * 0.5
	_hinge.add_child(_swivel)
	var bot := CookProps.model(MODEL, bot_height)
	bot.name = "Bot"
	bot.position = Vector3(0, -bot_height, 0)
	_swivel.add_child(bot)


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
