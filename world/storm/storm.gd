class_name Storm
extends Node3D

## The thunderstorm Gana wakes up to after the crash (added by
## world/wake_up.gd to the crash site). It starts with the wake-up (flag
## "storm", set there), rages through the night and clears as the sun comes
## up; then flag "storm_over" and it's gone for good.
##
##   strength     0..1 from the clock (world/day_night.gd): full from dusk,
##                easing off from 04:30 to gone by 06:45, just after sunrise.
##   sky          the cumulus (world/clouds/sky_clouds.gd) close into a low,
##                dark, solid deck, and the sky behind them greys out.
##   light        the sun dims to almost nothing, the shade and the haze go
##                grey, and the haze closes in.
##   rain         world/storm/rain.gdshader: streaks wrapping round the
##                camera, none inside the ship's hull. Splashes where rays
##                from the sky hit the ground near Gana
##                (world/storm/splash.gdshader).
##   windows      the global shader values rain_amount and rain_light: every
##                window (ship/galley_glass.gdshader) beads and runs with rain.
##   sound        the user's thunderstorm recording (audio/storm/storm_rain.ogg,
##                2:03, looped) outside, and its muffled copy
##                (storm_rain_inside.ogg) inside the ship, kept in step and
##                crossfaded as Gana goes in and out.
##   lightning    a flash a moment before each thunderclap in the recording
##                (THUNDER): close ones bright and just ahead of the bang,
##                far ones dimmer and further ahead (light outruns sound).
##   weather      it's the crash site's weather (group "weather",
##                outdoor_air()): near freezing and windy while it rages,
##                which Gana feels (character/cold/, world/temperature/).
##   thunder       signal thunder(power) at each clap, for Gana's flinch.

signal thunder(power: float)

const STORM_FLAG := "storm"
const OVER_FLAG := "storm_over"
const RAIN_OUT := "res://audio/storm/storm_rain.ogg"
const RAIN_IN := "res://audio/storm/storm_rain_inside.ogg"
## The thunder in storm_rain.ogg: [seconds into the loop, how close 0..1].
## Found from the recording's low end (a sharp rise is a clap; the slow
## rolls are far off).
const THUNDER := [[9.8, 0.6], [25.5, 0.3], [44.0, 0.7], [58.5, 0.3], [62.5, 0.4],
	[76.9, 1.0], [94.7, 0.55], [108.7, 0.45], [121.7, 0.95]]
const RAIN_DROPS := 16000
const SPLASHES := 384
## How loud the storm is inside the hull (the muffled copy), and how much
## of the open-air sound still gets in, at full strength.
const INSIDE_GAIN := 0.22
const LEAK_GAIN := 0.03
## Air at the height of the storm: near freezing, and a hard wind (m/s).
const STORM_AIR := 2.5
const STORM_WIND := 9.0
## Splashes a second at full strength, within this many metres of Gana.
const SPLASH_RATE := 520.0
const SPLASH_RADIUS := 11.0
## The ship's hull, in its own frame (as world/outdoor_music.gd's
## is_outside): no rain falls inside it.
const SHIP_MIN := Vector3(-7.7, -2.0, -14.4)
const SHIP_MAX := Vector3(7.0, 4.5, 11.3)

## The cloud deck at full storm (SkyClouds properties); fair-weather values
## are read from the scene's clouds and eased between.
const STORM_CLOUDS := {
	"coverage": 1.0, "clear_overhead": 0.0, "cloud_height": 0.8, "cloud_thickness": 7.0,
	"cloud_density": 1.7, "tower_strength": 0.25, "billow_strength": 0.5, "anvil_chance": 0.5,
	"hero_strength": 0.0, "extinction": 55.0, "sun_strength": 0.55, "ambient_strength": 0.7,
	"brightness": 0.5, "shadow_lift": 0.12, "silver_lining": 0.08, "aerial_strength": 1.0,
	"lit_tint": Color(0.72, 0.74, 0.78), "shadow_tint": Color(0.3, 0.33, 0.38),
	"base_tint": Color(0.2, 0.22, 0.26), "sky_zenith": Color(0.16, 0.18, 0.21),
	"sky_horizon": Color(0.3, 0.32, 0.35), "wind_speed": 420.0,
}

var _k := -1.0          # storm strength now
var _cold := 0.0
var _seen_night := false
var _clock: Node
var _clouds: Node
var _fair := {}
var _cloud_k := -1.0
var _redraw_k := 0.0
var _env: Environment
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _base_fog := Vector2.ZERO   # fog depth begin, end
var _base_bg := 1.0
var _player: Node3D
var _ship: Node3D
var _outdoor: Node
var _outside := 1.0
var _rain: MeshInstance3D
var _rain_mat: ShaderMaterial
var _splash_mm: MultiMesh
var _splash_mat: ShaderMaterial
var _splash_i := 0
var _splash_owed := 0.0
var _now := 0.0
var _out: AudioStreamPlayer
var _in: AudioStreamPlayer
var _last_pos := -1.0
var _flash := 0.0       # lightning brightness now
var _bolt: DirectionalLight3D
var _rng := RandomNumberGenerator.new()
var _sky: ShaderMaterial
var _moons: Node3D
## What the windows were last told (the global rain_amount).
var glass_wet := 0.0


func _ready() -> void:
	process_priority = 100   # after world/day_night.gd, which rewrites the light every frame
	_rng.randomize()
	var scene := get_tree().current_scene
	_clock = get_tree().get_first_node_in_group("day_night")
	_player = scene.get_node_or_null("Player") as Node3D
	_ship = scene.get_node_or_null("Ship") as Node3D
	_outdoor = scene.get_node_or_null("OutdoorMusic")
	var we := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_env = we.environment if we else null
	_sun = scene.get_node_or_null("Sun") as DirectionalLight3D
	_moon = scene.get_node_or_null("Moon") as DirectionalLight3D
	if _env:
		_base_fog = Vector2(_env.fog_depth_begin, _env.fog_depth_end)
		_base_bg = _env.background_energy_multiplier
		if _env.sky and _env.sky.sky_material is ShaderMaterial:
			_sky = _env.sky.sky_material as ShaderMaterial
	_moons = scene.get_node_or_null("SkyMoons") as Node3D
	add_to_group("weather")
	for n in scene.find_children("*", "Node", true, false):
		if n is SkyClouds:
			_clouds = n
			break
	if _clouds:
		for p in STORM_CLOUDS:
			_fair[p] = _clouds.get(p)
	_build_rain()
	_build_splashes()
	_build_bolt()
	_build_audio()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("rain_amount", 0.0)


## How strong the storm is (0..1).
func strength() -> float:
	return maxf(_k, 0.0)


## How cold it is (0..1): Gana's breath shows.
func cold() -> float:
	return _cold


## The outdoor air for world/temperature/temperature.gd: [celsius, wind
## (world m/s)]. Only while the storm's on; otherwise the plain climate.
func outdoor_air(climate_c: float) -> Array:
	var k := strength()
	var w := Vector3(1.4, 0.0, 0.5).normalized() * lerpf(1.5, STORM_WIND, k)
	# The morning after stays raw for a while.
	var c := lerpf(climate_c, STORM_AIR, maxf(k, _cold * 0.5))
	return [c, w]


func _hour() -> float:
	return float(_clock.get("hour")) if _clock else 12.0


## Strength for the hour, while the storm is on.
func _target(h: float) -> float:
	var gs := Game.state()
	if not gs.has_flag(STORM_FLAG) or gs.has_flag(OVER_FLAG):
		return 0.0
	if h >= 16.5:
		return smoothstep(16.5, 17.8, h)
	if h < 4.5:
		return 1.0
	return 1.0 - smoothstep(4.5, 6.75, h)


func _cold_target(h: float) -> float:
	var gs := Game.state()
	if not gs.has_flag(STORM_FLAG):
		return 0.0
	if h >= 6.0 and h < 8.5:
		return 1.0 - smoothstep(6.0, 8.5, h)
	if gs.has_flag(OVER_FLAG):
		return 0.0
	if h >= 16.5:
		return smoothstep(16.5, 17.8, h)
	return 1.0 if h < 6.0 else 0.0


func _process(delta: float) -> void:
	var h := _hour()
	var gs := Game.state()
	# Over once a night of it has passed and the morning's come.
	if gs.has_flag(STORM_FLAG) and not gs.has_flag(OVER_FLAG):
		if h >= 17.5 or h < 4.5:
			_seen_night = true
		elif _seen_night and h >= 6.75 and h < 16.0:
			gs.set_flag(OVER_FLAG)
	var aim := _target(h)
	_k = aim if _k < 0.0 else move_toward(_k, aim, delta / 6.0)
	_cold = move_toward(_cold, _cold_target(h), delta / 6.0)
	_now += delta
	if _outdoor and _outdoor.has_method("is_outside"):
		_outside = move_toward(_outside, 1.0 if _outdoor.call("is_outside") else 0.0, delta * 1.5)
	_flash = maxf(_flash - delta * 9.0, 0.0) if _flash > 0.0 else 0.0
	_update_clouds()
	_update_light()
	_update_rain()
	_update_audio(delta)


# ------------------------------------------------------------------- sky

func _update_clouds() -> void:
	if not _clouds or absf(_k - _cloud_k) < 0.003:
		return
	_cloud_k = _k
	for p in STORM_CLOUDS:
		var a: Variant = _fair[p]
		var b: Variant = STORM_CLOUDS[p]
		if a is Color:
			_clouds.set(p, (a as Color).lerp(b, _k))
		elif a is float or a is int:
			_clouds.set(p, lerpf(float(a), float(b), _k))
	# A big change (the storm arriving at the wake-up): redraw the sky at once.
	if absf(_k - _redraw_k) > 0.35:
		_redraw_k = _k
		_clouds.call("redraw")


func _update_light() -> void:
	var k := strength()
	if _sun:
		_sun.light_energy *= lerpf(1.0, 0.12, k)
		_sun.visible = _sun.light_energy > 0.01
	if _moon:
		_moon.light_energy *= lerpf(1.0, 0.35, k)
		_moon.visible = _moon.light_energy > 0.01
	var flash_out := _flash * _outside
	if _env:
		_env.ambient_light_energy = _env.ambient_light_energy * lerpf(1.0, 0.62, k) + flash_out * 1.4
		_env.ambient_light_color = _env.ambient_light_color.lerp(Color(0.42, 0.46, 0.55), k * 0.6)
		# The rain's grey, no brighter than the haze it replaces (at night a
		# day-bright grey would light up the far forest).
		var grey := Color(0.24, 0.26, 0.3) * minf(1.0, _env.fog_light_color.get_luminance() / 0.4)
		grey.a = 1.0
		var fog := _env.fog_light_color.lerp(grey, k * 0.7)
		_env.fog_light_color = fog.lerp(Color(0.75, 0.8, 0.95), flash_out * 0.6)
		_env.fog_depth_begin = lerpf(_base_fog.x, 3.0, k)
		_env.fog_depth_end = lerpf(_base_fog.y, 240.0, k)
		_env.background_energy_multiplier = _base_bg * lerpf(1.0, 0.7, k) * (1.0 + _flash * 5.0)
	if _bolt:
		_bolt.light_energy = _flash * 2.6
		_bolt.visible = _flash > 0.01
	# The sky: a dark grey deck (world/day_sky.gdshader), the moons hidden
	# behind it.
	if _sky:
		_sky.set_shader_parameter("storm", smoothstep(0.0, 0.6, k))
		_sky.set_shader_parameter("storm_flash", _flash)
	if _moons:
		_moons.visible = k < 0.3
	# The windows, and the rain's own colour: the haze's light, lifted by
	# lightning.
	var lit := (_env.fog_light_color if _env else Color(0.4, 0.42, 0.46)).lightened(0.25)
	lit = lit.lerp(Color(0.85, 0.9, 1.0), _flash)
	glass_wet = k
	RenderingServer.global_shader_parameter_set("rain_amount", k)
	RenderingServer.global_shader_parameter_set("rain_light", lit)
	if _rain_mat:
		_rain_mat.set_shader_parameter("color", lit)
	if _splash_mat:
		_splash_mat.set_shader_parameter("color", lit.lightened(0.1))


# ------------------------------------------------------------------ rain

func _build_rain() -> void:
	var verts := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	verts.resize(RAIN_DROPS * 4)
	uv.resize(RAIN_DROPS * 4)
	uv2.resize(RAIN_DROPS * 4)
	col.resize(RAIN_DROPS * 4)
	idx.resize(RAIN_DROPS * 6)
	var corners := [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]
	for i in RAIN_DROPS:
		var r2 := Vector2(_rng.randf(), _rng.randf())
		var rc := Color(_rng.randf(), _rng.randf(), 0.0, 1.0)
		for c in 4:
			verts[i * 4 + c] = Vector3.ZERO
			uv[i * 4 + c] = corners[c]
			uv2[i * 4 + c] = r2
			col[i * 4 + c] = rc
		var b := i * 4
		idx[i * 6] = b
		idx[i * 6 + 1] = b + 1
		idx[i * 6 + 2] = b + 2
		idx[i * 6 + 3] = b
		idx[i * 6 + 4] = b + 2
		idx[i * 6 + 5] = b + 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = load("res://world/storm/rain.gdshader")
	_rain = MeshInstance3D.new()
	_rain.name = "Rain"
	_rain.mesh = mesh
	_rain.material_override = _rain_mat
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.top_level = true
	_rain.visible = false
	add_child(_rain)


func _build_splashes() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.center_offset = Vector3(0, 0.5, 0)
	_splash_mat = ShaderMaterial.new()
	_splash_mat.shader = load("res://world/storm/splash.gdshader")
	quad.material = _splash_mat
	_splash_mm = MultiMesh.new()
	_splash_mm.transform_format = MultiMesh.TRANSFORM_3D
	_splash_mm.use_custom_data = true
	_splash_mm.mesh = quad
	_splash_mm.instance_count = SPLASHES
	for i in SPLASHES:
		_splash_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.15), Vector3(0, -1e4, 0)))
		_splash_mm.set_instance_custom_data(i, Color(-10.0, 0, 0, 0))
	_splash_mm.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Splashes"
	mmi.multimesh = _splash_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.top_level = true
	add_child(mmi)


func _update_rain() -> void:
	var k := strength()
	_rain.visible = k > 0.01
	if not _rain.visible:
		return
	_rain_mat.set_shader_parameter("amount", k)
	_rain_mat.set_shader_parameter("opacity", lerpf(0.18, 0.32, k))
	if _ship:
		_rain_mat.set_shader_parameter("ship_inv", Projection(_ship.global_transform.affine_inverse()))
		_rain_mat.set_shader_parameter("ship_min", SHIP_MIN)
		_rain_mat.set_shader_parameter("ship_max", SHIP_MAX)
	_splash_mat.set_shader_parameter("now", _now)


## Raindrops landing: rays straight down from the sky at random spots near
## the camera; where one hits flat-ish ground, a splash starts.
func _physics_process(delta: float) -> void:
	var k := strength()
	if k < 0.02 or _outside < 0.5:
		_splash_owed = 0.0
		return
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	_splash_owed += SPLASH_RATE * k * delta
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if _player is CollisionObject3D:
		exclude.append((_player as CollisionObject3D).get_rid())
	var c := cam.global_position
	var n := mini(int(_splash_owed), 24)
	_splash_owed -= float(n)
	for i in n:
		var a := _rng.randf() * TAU
		var r := SPLASH_RADIUS * sqrt(_rng.randf())
		var at := Vector3(c.x + cos(a) * r, c.y, c.z + sin(a) * r)
		var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 30, 0), at - Vector3(0, 30, 0))
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.55:
			continue
		var s := 0.11 + 0.08 * _rng.randf()
		_splash_mm.set_instance_transform(_splash_i, Transform3D(Basis().scaled(Vector3.ONE * s), hit["position"] + Vector3(0, 0.005, 0)))
		_splash_mm.set_instance_custom_data(_splash_i, Color(_now, _rng.randf(), _rng.randf(), 0.0))
		_splash_i = (_splash_i + 1) % SPLASHES


# ------------------------------------------------------------- lightning

func _build_bolt() -> void:
	_bolt = DirectionalLight3D.new()
	_bolt.name = "Lightning"
	_bolt.light_color = Color(0.78, 0.84, 1.0)
	_bolt.shadow_enabled = true
	_bolt.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_bolt.directional_shadow_max_distance = 60.0
	_bolt.visible = false
	add_child(_bolt)


## A strike: two to four flickers over a fraction of a second, from
## somewhere new in the sky.
func _strike(power: float) -> void:
	var az := _rng.randf() * TAU
	_bolt.global_basis = Basis.looking_at(-Vector3(cos(az), 1.6 + _rng.randf(), sin(az)).normalized())
	var pulses := _rng.randi_range(2, 4)
	for i in pulses:
		_flash = maxf(_flash, power * (1.0 if i == 0 else _rng.randf_range(0.35, 0.9)))
		await get_tree().create_timer(_rng.randf_range(0.05, 0.13)).timeout


# ----------------------------------------------------------------- sound

func _build_audio() -> void:
	_out = _player_for(RAIN_OUT, "RainOutside")
	_in = _player_for(RAIN_IN, "RainInside")


func _player_for(path: String, node_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	if ResourceLoader.exists(path):
		var s: AudioStream = load(path)
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		p.stream = s
	p.bus = AudioHub.BUS_AMBIENCE
	p.volume_db = -80.0
	add_child(p)
	return p


func _update_audio(_delta: float) -> void:
	var k := strength()
	if k < 0.005:
		if _out.playing:
			_out.stop()
			_in.stop()
		_last_pos = -1.0
		return
	if not _out.playing and _out.stream:
		_out.play()
		_in.play()
	# Outside: the full storm; inside the hull it's muffled, and a little of
	# the open air still comes through the breach.
	_out.volume_db = linear_to_db(maxf(k * lerpf(LEAK_GAIN, 1.0, _outside), 0.0001))
	_in.volume_db = linear_to_db(maxf(k * (1.0 - _outside) * INSIDE_GAIN, 0.0001))
	# Keep the muffled copy in step with the open-air one.
	var pos := _out.get_playback_position()
	if _in.playing and absf(_in.get_playback_position() - pos) > 0.15:
		_in.seek(pos)
	# Lightning ahead of each thunderclap the recording is about to play.
	var length := _out.stream.get_length() if _out.stream else 0.0
	if _last_pos >= 0.0 and length > 0.0 and k > 0.25:
		for t in THUNDER:
			var close: float = t[1]
			var lead := lerpf(2.6, 0.35, close)
			var at := fposmod(float(t[0]) - lead, length)
			var crossed := (_last_pos < at and at <= pos) if pos >= _last_pos else (at > _last_pos or at <= pos)
			if crossed:
				_strike(lerpf(0.35, 1.0, close) * k)
				# The bang itself, `lead` seconds later.
				get_tree().create_timer(lead).timeout.connect(func() -> void: thunder.emit(close * k))
	_last_pos = pos
