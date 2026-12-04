extends Node3D

## Where the creek (world/creek/creek_path.gd) goes over the sea cliffs: the
## waterfall (world/cliffs/cliffs.gd makes this node).
##
## How a real one behaves, and how it's done here:
## - The water leaves the brink at the creek's speed and falls freely (a
##   ballistic arc, slowed a little by the air), so it's a glassy tongue at
##   the top that curves out and then drops almost straight.
## - It speeds up as it falls, so its streaks stretch out: the curtain's
##   rows are spaced by time of flight (UV.y, seconds), and the shader moves
##   its pattern along that at one second per second
##   (waterfall.gdshader), which speeds up down the fall by itself.
## - Air tears it apart: within a second it turns from clear to white, its
##   edges fray, it spreads, and it breaks into separate falling clumps.
##   A thin, wider veil of spray falls around the core.
## - Where it lands, the sea boils with foam (ocean.gdshader's `plunge`,
##   from plunge()) and a cloud of mist rises and drifts off.
## - It roars: a deep rumble from the foot, the rush of water at the brink
##   (sounds made here, filtered noise).
##
## Coordinates: the crash site's (this node sits at the cliffs' origin).

const Path := preload("res://world/creek/creek_path.gd")
const Line := preload("res://world/cliffs/cliff_line.gd")
const Terrain := preload("res://world/east_terrain.gd")
const SHADER := preload("res://world/cliffs/waterfall.gdshader")
const MIST_SHADER := preload("res://world/cliffs/waterfall_mist.gdshader")

## The water's speed over the brink (m/s), gravity, and the speed the air
## lets it reach.
@export var speed := 2.6
@export var gravity := 9.81
@export var top_speed := 30.0
## Half the width of the water at the brink, and how fast the falling
## curtain spreads (m/s).
@export var half_width := 3.0
@export var spread := 0.85
## Rows down the fall, and columns across it.
@export var rows := 56
@export var cols := 12

var _lip: Vector3
var _out: Vector3
var _side: Vector3
var _fall_time := 0.0
var _foot: Vector3
var _mat: ShaderMaterial
var _veil_mat: ShaderMaterial


func _ready() -> void:
	var length := Path.length()
	var end: Array = Path.at(length)
	var p: Vector2 = end[0]
	var dir: Vector2 = end[1]
	_lip = Vector3(p.x, Path.surface(length), p.y)
	# Thrown out square to the brink (the creek's last bend only tilts it a
	# little).
	var square := Vector2(Line.slope(p.x), -1.0).normalized()
	var o := square.lerp(dir.normalized(), 0.2)
	_out = Vector3(o.x, 0.0, o.y).normalized()
	_side = Vector3(-_out.z, 0.0, _out.x)
	var drop := _lip.y - Line.SEA
	_fall_time = _time_to_fall(drop)
	_foot = _at(_fall_time, 1.0)
	_mat = _material(0.0)
	_veil_mat = _material(1.0)
	add_child(_curtain("Curtain", _mat, 1.0, 1.0, 0.0))
	# The veil: thrown a little further and wider, around the core.
	add_child(_curtain("Veil", _veil_mat, 1.25, 1.6, 0.15))
	add_child(_mist())
	_add_sounds()


## Where the foam is on the sea: (x, z, radius, strength), world space.
func plunge() -> Vector4:
	var g := to_global(_foot)
	return Vector4(g.x, g.z, 9.0 + spread * _fall_time * 1.5, 1.0)


## How far the water has fallen after t seconds (with the air's drag).
func _fallen(t: float) -> float:
	return top_speed * top_speed / gravity * log(cosh(gravity * t / top_speed))


func _time_to_fall(h: float) -> float:
	var t := 0.0
	while _fallen(t) < h and t < 20.0:
		t += 0.01
	return t


## The middle of the fall t seconds after the brink (`throw` scales the
## speed it was thrown out at).
func _at(t: float, throw: float) -> Vector3:
	return _lip + _out * (speed * throw * t) + Vector3.DOWN * _fallen(t)


func _material(veil: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("fall_time", _fall_time)
	m.set_shader_parameter("veil", veil)
	m.render_priority = 1 if veil > 0.5 else 0
	_tint(m)
	return m


## Darkened with the day-night cycle like the rest of the world.
func _tint(m: ShaderMaterial) -> void:
	var clock := get_tree().get_first_node_in_group("day_night") if is_inside_tree() else null
	if clock and "_tinted" in clock:
		clock._tinted.append(m)


## The falling sheet: rows by time of flight (closer together near the
## brink, where it bends), each row a line across the fall. UV: x across
## (-1..1), y time of flight (s).
func _curtain(n: String, mat: ShaderMaterial, throw: float, wide: float, lag: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rows + 1:
		var k := float(r) / rows
		var t := _fall_time * k * k * 0.35 + _fall_time * k * 0.65
		var c := _at(t, throw)
		var hw := (half_width + spread * t + 0.05 * t * t) * wide
		# A slight belly: the middle thrown a touch further than the edges.
		for i in cols + 1:
			var u := float(i) / cols * 2.0 - 1.0
			var belly := (1.0 - u * u) * 0.35 * minf(t, 1.0)
			var q := c + _side * (u * hw) + _out * belly
			st.set_uv(Vector2(u, maxf(t - lag, 0.0)))
			st.add_vertex(q)
	for r in rows:
		for i in cols:
			var a := r * (cols + 1) + i
			var b := a + cols + 1
			for idx in [a, a + 1, b, b, a + 1, b + 1]:
				st.add_index(idx)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The mist where it lands: soft puffs rising from the sea and drifting off.
func _mist() -> CPUParticles3D:
	var mist := CPUParticles3D.new()
	mist.name = "Mist"
	mist.position = _foot + Vector3.UP * 2.0
	mist.amount = 48
	mist.lifetime = 7.0
	mist.preprocess = 7.0
	mist.local_coords = false
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mist.emission_sphere_radius = 6.0
	mist.direction = Vector3.UP
	mist.spread = 50.0
	mist.initial_velocity_min = 1.5
	mist.initial_velocity_max = 4.0
	# Rising a little, slowing in the air, carried off by the wind.
	mist.gravity = Vector3(0.6, 0.35, -0.3)
	mist.damping_min = 0.4
	mist.damping_max = 0.8
	mist.scale_amount_min = 9.0
	mist.scale_amount_max = 20.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.0))
	mist.scale_amount_curve = grow
	mist.angle_min = 0.0
	mist.angle_max = 360.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	fade.add_point(0.6, Color(1, 1, 1, 0.6))
	mist.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = MIST_SHADER
	mist.mesh = quad
	mist.material_override = m
	_tint(m)
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Its node stands still, so draw it whatever its bounds say.
	mist.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 60, 80))
	return mist


## The roar from the foot, and the rush of water at the brink.
func _add_sounds() -> void:
	var roar := AudioStreamPlayer3D.new()
	roar.name = "Roar"
	roar.stream = _noise_loop(0.035, 0.6, 3.0, 11)
	roar.position = _foot + Vector3.UP * 6.0
	roar.unit_size = 45.0
	roar.max_distance = 700.0
	roar.volume_db = -2.0
	roar.attenuation_filter_cutoff_hz = 3000.0
	roar.attenuation_filter_db = -12.0
	roar.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	roar.autoplay = true
	add_child(roar)
	var rush := AudioStreamPlayer3D.new()
	rush.name = "Rush"
	rush.stream = _noise_loop(0.25, 0.35, 2.0, 23)
	rush.position = _lip + _out * 1.0
	rush.unit_size = 5.0
	rush.max_distance = 90.0
	rush.volume_db = -8.0
	rush.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	rush.autoplay = true
	add_child(rush)


## A seamless loop of rushing noise: `bright` how much of the hiss is let
## through (0..1, a low-pass), `body` how much deep rumble is added, `secs`
## long. It swells and settles a little, as falling water does.
static func _noise_loop(bright: float, body: float, secs: float, seed: int) -> AudioStreamWAV:
	const RATE := 22050
	var n := int(secs * RATE)
	var fade := int(0.4 * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var lp := 0.0
	var lp2 := 0.0
	var brown := 0.0
	for i in raw.size():
		var w := rng.randf_range(-1.0, 1.0)
		lp += (w - lp) * bright
		lp2 += (lp - lp2) * 0.5
		brown = clampf(brown * 0.995 + w * 0.06, -1.0, 1.0)
		var swell := 0.85 + 0.15 * sin(TAU * float(i) / float(n) * 3.0)
		raw[i] = (lp2 * 1.6 + brown * body) * swell
	# The tail crossfaded into the head, so the loop has no seam.
	for i in fade:
		var k := float(i) / fade
		raw[i] = raw[i] * k + raw[n + i] * (1.0 - k)
	var peak := 0.001
	for i in n:
		peak = maxf(peak, absf(raw[i]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(raw[i] / peak * 0.8, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav
