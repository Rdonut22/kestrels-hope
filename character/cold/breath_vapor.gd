class_name BreathVapor
extends Node3D

## Gana's breath condensing in cold air (character/cold/cold_body.gd drives
## it): released only on the out-breath, from his mouth, in the direction
## his head faces as he breathes out. It leaves as a narrow stream, slows,
## swells, rises a little, drifts with the wind (strongly outdoors, barely
## indoors) and tears into wisps that fade (breath_vapor.gdshader). The
## vapor stays in the world once breathed out.

## Peak opacity of the vapor, before the air's own visibility.
@export_range(0.0, 1.0) var breath_opacity := 0.24
## Seconds a puff of vapor lasts.
@export var vapor_lifetime := 2.3
## Its size when it's fully spread (metres across).
@export var expansion := 0.34
## How fast it leaves the mouth (m/s).
@export var initial_velocity := 1.15
## How much it churns.
@export_range(0.0, 3.0) var turbulence := 1.0
## How much of the wind it takes (indoors the wind is next to nothing).
@export_range(0.0, 1.0) var wind_influence := 0.35
## Released per second while breathing out.
@export var puffs_per_second := 34.0

var _p: CPUParticles3D
var _mat: ShaderMaterial
var _left := 0.0       # seconds of this breath still to release
var _visible := 0.0
var _wind := Vector3.ZERO


func _ready() -> void:
	top_level = true
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://character/cold/breath_vapor.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.material = _mat
	_p = CPUParticles3D.new()
	_p.name = "Vapor"
	_p.mesh = quad
	_p.emitting = false
	_p.local_coords = false
	_p.amount = int(ceil(puffs_per_second * vapor_lifetime * 1.2))
	_p.lifetime = vapor_lifetime
	_p.lifetime_randomness = 0.35
	_p.fixed_fps = 0
	_p.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	_p.direction = Vector3(0, 0, -1)
	_p.spread = 7.0
	_p.initial_velocity_min = initial_velocity * 0.8
	_p.initial_velocity_max = initial_velocity * 1.2
	_p.damping_min = 1.3
	_p.damping_max = 2.1
	_p.angle_min = 0.0
	_p.angle_max = 360.0
	_p.angular_velocity_min = -35.0
	_p.angular_velocity_max = 35.0
	_p.scale_amount_min = expansion * 0.7
	_p.scale_amount_max = expansion * 1.15
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.09))
	grow.add_point(Vector2(0.18, 0.32))
	grow.add_point(Vector2(0.55, 0.72))
	grow.add_point(Vector2(1.0, 1.0))
	_p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.05, Color(1, 1, 1, 1.0))
	fade.add_point(0.3, Color(1, 1, 1, 0.6))
	fade.add_point(0.7, Color(1, 1, 1, 0.22))
	_p.color_ramp = fade
	_p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_p)


## Breathe out for `secs` seconds; strength 1 is an ordinary breath, more
## for a heavy one (further, denser, longer).
func exhale(secs: float, strength := 1.0) -> void:
	if _visible < 0.03:
		return
	_left = secs
	_p.initial_velocity_min = initial_velocity * 0.8 * lerpf(1.0, 1.35, strength - 1.0)
	_p.initial_velocity_max = initial_velocity * 1.2 * lerpf(1.0, 1.35, strength - 1.0)


func is_exhaling() -> bool:
	return _left > 0.0


## Every frame from cold_body.gd: where his mouth is and which way he's
## breathing (world), how visible breath is in this air, and the wind.
func follow(mouth: Vector3, facing: Vector3, visibility: float, wind: Vector3) -> void:
	var f := facing.normalized() if facing.length() > 0.01 else Vector3.FORWARD
	# Breath leaves the mouth and nose angled a little down.
	f = (f + Vector3(0, -0.28, 0)).normalized()
	var up := Vector3.UP if absf(f.y) < 0.95 else Vector3.BACK
	global_transform = Transform3D(Basis.looking_at(f, up), mouth)
	_visible = visibility
	_wind = wind


func _process(delta: float) -> void:
	_left -= delta
	_p.emitting = _left > 0.0 and _visible > 0.03
	_mat.set_shader_parameter("opacity", breath_opacity * _visible)
	_mat.set_shader_parameter("turbulence", turbulence * (1.0 + minf(_wind.length() / 8.0, 1.0)))
	# Warm breath rises a little; the wind carries it off.
	_p.gravity = Vector3(0, 0.12, 0) + _wind * wind_influence
	_p.spread = 7.0 + minf(_wind.length(), 10.0) * 1.5
