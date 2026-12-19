extends Node

## Day-night cycle: moves the sun, raises the moonlight at night, and
## tints the sky, fog and ambient light to match the time of day.
## Nodes in the "night_only" / "day_only" groups are shown accordingly.

## Real seconds for one full 24-hour day (1440 = 1 game hour per minute).
@export var day_length := 1440.0
@export_range(0.0, 24.0) var hour := 9.0
## How much soft moonlit sky light the trees and foliage get at night, so
## they keep a dim blue-grey shape instead of going black.
@export_range(0.0, 1.0) var tree_moonlight := 0.4

var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _env: Environment
var _sky: ShaderMaterial
var _was_night := false
## Inside the wreck the sky's ambient light hardly reaches: the rooms are lit
## by their ceiling lights (and lamps you can see), not a glow from nowhere.
## The share of the ambient left inside, eased in and out at the hatch.
@export var indoor_ambient := 0.2
var _indoor := 0.0
var _outdoor: Node   # world/outdoor_music.gd: is Gana outside?
var _tinted: Array[ShaderMaterial] = []


func _enter_tree() -> void:
	add_to_group("day_night")


func _ready() -> void:
	_sun = get_parent().get_node("Sun")
	_moon = get_parent().get_node("Moon")
	_env = get_parent().get_node("WorldEnvironment").environment
	_outdoor = get_parent().get_node_or_null("OutdoorMusic")
	_sky = _env.sky.sky_material
	_was_night = not is_night()
	# Pixel-art world materials take an explicit tint instead of scene lighting.
	# (Their next passes too: the sea ridges' surf.)
	for n in get_parent().find_children("*", "GeometryInstance3D", true, false):
		var m = n.material_override
		while m is ShaderMaterial:
			if m.shader and m.shader.resource_path.begins_with("res://world/") and not _tinted.has(m):
				_tinted.append(m)
			m = m.next_pass
	_apply()


## Jump to the given hour, rolling over to the next day if it's already past.
func skip_to(target_hour: float) -> void:
	if target_hour < hour:
		_next_day()
	hour = target_hour
	_apply()


## Sets the clock without counting a new day (restoring a saved game).
func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_apply()


## Counts the day in GameState (only in the game itself, not on the title
## screen's view of the crash site).
func _next_day() -> void:
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path == "res://crash_site.tscn":
		Game.state().day += 1


func is_night() -> bool:
	return hour < 5.5 or hour > 19.5


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	return "%02d:%02d" % [h, m]


func _process(delta: float) -> void:
	var next := hour + delta * 24.0 / day_length
	if next >= 24.0:
		_next_day()
	hour = fmod(next, 24.0)
	if _outdoor and _outdoor.has_method("is_outside"):
		var inside := 0.0 if _outdoor.is_outside() else 1.0
		_indoor = move_toward(_indoor, inside, delta * 1.5)
	_apply()


func _unhandled_input(event: InputEvent) -> void:
	# T skips an hour ahead (handy for testing).
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
		if hour + 1.0 >= 24.0:
			_next_day()
		hour = fmod(hour + 1.0, 24.0)
		_apply()


## Towards the sun at `h` o'clock: it rises in the east (+Z, inland) at
## 6:00, passes high in the south (a little towards -X) at noon and sets in
## the west (-Z), over the sea beyond the cliffs, at 18:00. The compass
## (ui/nav_compass/nav_compass.gd) reads its north as +X to match.
static func sun_towards(h: float) -> Vector3:
	var a := (h - 6.0) / 12.0 * PI
	return Vector3(-0.35, sin(a) * 0.9, cos(a)).normalized()


func _apply() -> void:
	var to_sun := sun_towards(hour)
	var s := to_sun.y
	var day := smoothstep(-0.12, 0.2, s)
	var dusk := clampf(1.0 - absf(s - 0.03) / 0.28, 0.0, 1.0)
	# How far into the golden hour and sunset (0 by day, 1 at sunset), and
	# how far past it into twilight.
	var golden := smoothstep(0.32, 0.0, s) * (1.0 - smoothstep(-0.02, -0.12, s))
	var twilight := smoothstep(0.0, -0.1, s) * (1.0 - smoothstep(-0.1, -0.24, s))

	_sun.basis = Basis.looking_at(-to_sun if s > -0.99 else Vector3.DOWN, Vector3.UP)
	# Full light until the sun is low; the golden hour still lights the
	# world strongly, fading only as the sun touches the horizon.
	_sun.light_energy = 1.8 * smoothstep(-0.025, 0.1, s) * lerpf(1.0, 0.85, golden)
	# White by day, gold in the golden hour, deep amber-orange at sunset
	# (the sky's own sun colour, world/atmosphere_sky.gdshaderinc).
	var sun_col := Color(1.0, 0.45, 0.17).lerp(Color(1.0, 0.74, 0.42), smoothstep(0.0, 0.12, s))
	sun_col = sun_col.lerp(Color(1.0, 0.95, 0.85), smoothstep(0.12, 0.45, s))
	_sun.light_color = sun_col
	_sun.visible = _sun.light_energy > 0.01
	_moon.light_energy = 0.6 * (1.0 - day)
	_moon.visible = _moon.light_energy > 0.01

	# Shade lit by the sky: green-grey by day, warm rose-violet at sunset,
	# blue-violet in twilight, moonlit blue at night.
	var night_amb := Color(0.24, 0.3, 0.5)
	var day_amb := Color(0.55, 0.65, 0.55)
	var amb := night_amb.lerp(day_amb, day)
	amb = amb.lerp(Color(0.7, 0.5, 0.62), golden * 0.75)
	amb = amb.lerp(Color(0.38, 0.34, 0.6), twilight * 0.7)
	_env.ambient_light_color = amb
	# (Daytime shade a touch lighter than it was, so the forest floor under
	# the redwoods isn't near black.)
	_env.ambient_light_energy = lerpf(0.34, 0.64, day) * lerpf(1.0, indoor_ambient, _indoor)
	# The haze: green-blue by day, dusty rose at sunset, deep blue-violet in
	# twilight, night blue. Past the fog's end a far tree is nothing but the
	# haze colour, so the haze has to stay a little darker than the sky behind
	# the treetops or the far forest glows paler than the sky. It follows the
	# sky's own stages (world/atmosphere_sky.gdshaderinc, atm_stage), which
	# darken well before `day` reaches 0.
	var stage := Vector3(smoothstep(0.3, 0.0, s), smoothstep(0.0, -0.1, s), smoothstep(-0.1, -0.24, s))
	var fog := Color(0.52, 0.7, 0.66)
	fog = fog.lerp(Color(0.36, 0.3, 0.38), stage.x)
	fog = fog.lerp(Color(0.12, 0.12, 0.22), stage.y)
	fog = fog.lerp(Color(0.1, 0.13, 0.22), stage.z)
	_env.fog_light_color = fog
	# Haze glows towards a low sun, and stops once the sun's light has gone
	# (the glow is lit by the sky's directional light, which after sunset is
	# the moon: left on, it lit the far forest up pale lavender all evening).
	_env.fog_sun_scatter = 0.35 * golden * clampf(_sun.light_energy / 0.3, 0.0, 1.0)

	var tint := Color(0.4, 0.46, 0.66).lerp(Color(1, 1, 1), day)
	tint = tint.lerp(Color(1.0, 0.74, 0.56), golden * 0.55)
	tint = tint.lerp(Color(0.62, 0.52, 0.74), twilight * 0.5)
	for m in _tinted:
		m.set_shader_parameter("world_tint", tint)
		m.set_shader_parameter("night_fill", (1.0 - day) * tree_moonlight)
		m.set_shader_parameter("haze", fog)

	_sky.set_shader_parameter("day", day)
	_sky.set_shader_parameter("dusk", dusk)
	_sky.set_shader_parameter("sun_dir", to_sun)

	var night := is_night()
	if night != _was_night:
		_was_night = night
		for n in get_tree().get_nodes_in_group("night_only"):
			n.visible = night
			if n is CPUParticles3D:
				n.emitting = night
		for n in get_tree().get_nodes_in_group("day_only"):
			n.visible = not night
		for n in get_tree().get_nodes_in_group("night_glow"):
			n.set_night(night)
