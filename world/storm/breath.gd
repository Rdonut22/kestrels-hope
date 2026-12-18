extends Node3D

## Gana's breath steaming in the cold (world/storm/storm.gd adds this to the
## player through the storm night and the early morning after it). Every
## few seconds he breathes out a soft puff from his mouth that drifts
## forward, swells and fades; quicker and harder when he runs. Not while
## he's sitting or riding (those views are from his eyes).

## Seconds between breaths standing still, and running flat out.
const CALM := 3.6
const RUNNING := 1.5
## Share of each breath spent breathing out.
const EXHALE := 0.34

var storm: Node
var _player: Node3D
var _mesh: Node3D
var _skel: Skeleton3D
var _head := -1
var _puffs: CPUParticles3D
var _phase := 0.0
var _last := Vector3.ZERO


func _ready() -> void:
	_player = get_parent() as Node3D
	_mesh = _player.get("mesh") as Node3D
	if _mesh:
		var found := _mesh.find_children("*", "Skeleton3D", true, false)
		if not found.is_empty():
			_skel = found[0] as Skeleton3D
			_head = _skel.find_bone("mixamorig_Head")
	top_level = true
	_phase = randf()
	_puffs = CPUParticles3D.new()
	_puffs.name = "Steam"
	_puffs.emitting = false
	_puffs.amount = 28
	_puffs.lifetime = 2.2
	_puffs.lifetime_randomness = 0.3
	_puffs.local_coords = false
	_puffs.direction = Vector3(0, -0.15, -1)
	_puffs.spread = 14.0
	_puffs.initial_velocity_min = 0.45
	_puffs.initial_velocity_max = 0.8
	_puffs.gravity = Vector3(0, 0.06, 0)
	_puffs.damping_min = 0.5
	_puffs.damping_max = 0.8
	_puffs.angle_min = 0.0
	_puffs.angle_max = 360.0
	_puffs.angular_velocity_min = -25.0
	_puffs.angular_velocity_max = 25.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.12))
	grow.add_point(Vector2(0.35, 0.55))
	grow.add_point(Vector2(1.0, 1.0))
	_puffs.scale_amount_curve = grow
	_puffs.scale_amount_min = 0.35
	_puffs.scale_amount_max = 0.5
	var fade := Gradient.new()
	fade.set_color(0, Color(0.9, 0.92, 0.95, 0.0))
	fade.set_color(1, Color(0.9, 0.92, 0.95, 0.0))
	fade.add_point(0.12, Color(0.9, 0.92, 0.95, 0.32))
	fade.add_point(0.5, Color(0.9, 0.92, 0.95, 0.14))
	_puffs.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_puff()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.disable_receive_shadows = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	# A little of its own light, so it reads against the dark.
	mat.emission_enabled = true
	mat.emission = Color(0.16, 0.17, 0.19)
	quad.material = mat
	_puffs.mesh = quad
	_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_puffs)


## A soft round cloud: a radial fade with a little lumpy noise.
func _soft_puff() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func _process(delta: float) -> void:
	var cold: float = storm.call("cold") if storm else 0.0
	var busy: bool = _player.get("_seat") != null or _player.get("_bike") != null \
		or _player.process_mode == Node.PROCESS_MODE_DISABLED or not _player.is_visible_in_tree()
	if cold < 0.05 or busy:
		_puffs.emitting = false
		return
	# Faster breathing the faster he moves.
	var moved := (_player.global_position - _last).length() / maxf(delta, 1e-4)
	_last = _player.global_position
	var run := clampf(moved / 5.0, 0.0, 1.0)
	_phase += delta / lerpf(CALM, RUNNING, run)
	var out := fmod(_phase, 1.0) < EXHALE
	_puffs.emitting = out
	# Strength of the breath: how cold, and harder when running.
	_puffs.initial_velocity_min = lerpf(0.4, 0.9, run)
	_puffs.initial_velocity_max = lerpf(0.75, 1.3, run)
	_puffs.color_ramp.set_color(1, Color(0.9, 0.92, 0.95, 0.32 * cold))
	# From his mouth: a little in front of and below the head bone, facing
	# the way he faces (the model looks down its -Z: player.gd).
	var head := Transform3D(Basis(), _player.global_position + Vector3(0, 0.62, 0))
	if _head >= 0:
		head = _skel.global_transform * _skel.get_bone_global_pose(_head)
	var facing: Node3D = _mesh if _mesh else _player
	var fwd := -facing.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var mouth := head.origin + fwd * 0.11 + Vector3(0, 0.02, 0)
	global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), mouth)
