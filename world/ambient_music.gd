extends Node

## Music at the crash site (autoload AmbientMusic), from the user's track:
## two sections of it, one for the crash site and one for everywhere beyond.
## Never in space or the menus: only in a scene with OutdoorMusic
## (crash_site.tscn), and only once Gana has first stepped out of the wreck.
##
## It comes and goes: mostly quiet (wind only), now and then a stretch of
## about a minute fading in and out, and once in a while a shorter, fuller
## swell. Each cue starts somewhere new in its area's section, so it never
## plays the same way twice. Crossing the crash site's perimeter during a cue
## crossfades to the other section; inside the wreck it plays faintly.
##
## This is how AudioManager's EXPLORE state sounds: it plays only while that
## is the state (world/outdoor_music.gd sets it on the first step outside),
## on the Music bus, and keeps playing (ducked) behind the pause menu.

const ENABLED := true

## Each area's section of the track (cut from the user's file).
const AREAS := {
	"crash": "res://audio/music/crash_site.ogg",    # 6:40-9:30
	"wilds": "res://audio/music/wilds.ogg",         # 18:15-21:40
	"greenhouse": "res://audio/music/greenhouse.ogg",  # another of the user's tracks, 29:50-33:50
}
## The greenhouse (tools/build_scenes.gd GREENHOUSE_POS, its inner wall about
## 22 m out): inside it its own music plays all the time, looping, not in
## cues; it fades out again when Gana leaves.
const GREENHOUSE := Vector2(455.0, 14.5)
const GREENHOUSE_RADIUS := 23.0
## Its section is louder than the others: this keeps it about as loud.
const GREENHOUSE_DB := -20.0
const GREENHOUSE_FADE := 6.0
## The crash site's perimeter: its walled square round the ship (tools/
## build_scenes.gd's boundary walls, x and z within 95 m of the middle).
const PERIMETER := 95.0

## A stretch: about a minute. A swell: shorter and fuller.
const STRETCH_SECS := Vector2(50.0, 75.0)
const SWELL_SECS := Vector2(20.0, 35.0)
const SWELL_CHANCE := 0.3
## Quiet between cues: long.
const QUIET_SECS := Vector2(120.0, 300.0)
## The first cue, soon after Gana first steps outside.
const FIRST_AFTER := 12.0
const OUTSIDE_DB := -14.0
const SWELL_DB := -9.0
const INSIDE_DB := -26.0
const FADE_IN := 10.0
const FADE_OUT := 12.0
const SWELL_FADE_IN := 6.0
const SWELL_FADE_OUT := 9.0

var _streams := {}
var _cue: AudioStreamPlayer
var _cue_area := ""
var _cue_end := 0.0
var _cue_start := 0.0
var _cue_swell := false
var _quiet_until := 0.0
var _rng := RandomNumberGenerator.new()
## Game time (stops while paused, like the music).
var _clock := 0.0


func _ready() -> void:
	_rng.randomize()


func _site() -> Node:
	var scene := get_tree().current_scene
	return scene if scene and scene.has_node("OutdoorMusic") and scene.has_node("Player") else null


## Inside the wreck, inside the crash site's perimeter, in the greenhouse,
## or out beyond it.
func _where(site: Node) -> String:
	if not site.get_node("OutdoorMusic").is_outside():
		return "wreck"
	var p: Vector3 = (site.get_node("Player") as Node3D).global_position
	if Vector2(p.x, p.z).distance_to(GREENHOUSE) < GREENHOUSE_RADIUS:
		return "greenhouse"
	return "crash" if absf(p.x) < PERIMETER and absf(p.z) < PERIMETER else "wilds"


func _process(delta: float) -> void:
	_clock += delta
	var site := _site()
	if not ENABLED or site == null or not site.get_node("OutdoorMusic").get("_started") \
			or AudioHub.get_manager().state != AudioHub.State.EXPLORE:
		if _cue:
			_fade_out()
		_quiet_until = 0.0
		return
	var where := _where(site)
	var area := "crash" if where == "wreck" else where
	var level := INSIDE_DB if where == "wreck" else (SWELL_DB if _cue_swell else OUTSIDE_DB)
	# The greenhouse: its music from the moment he's in, for as long as he is.
	if area == "greenhouse":
		if _cue_area != "greenhouse":
			_start("greenhouse", false)
		return
	if _cue_area == "greenhouse":
		_fade_out()
		_quiet_until = _clock + _rng.randf_range(QUIET_SECS.x, QUIET_SECS.y) * 0.5
		return
	if _cue:
		if _clock > _cue_end:
			_fade_out()
			_quiet_until = _clock + _rng.randf_range(QUIET_SECS.x, QUIET_SECS.y)
		elif area != _cue_area and _clock - _cue_start > 15.0:
			# Crossed the perimeter: the other area's music, carried on.
			var left := _cue_end - _clock
			_start(area, _cue_swell)
			_cue_end = _clock + maxf(left, 20.0)
		else:
			# In and out of the wreck: just the volume.
			_ramp(_cue, level, 3.0)
		return
	if _quiet_until == 0.0:
		_quiet_until = _clock + FIRST_AFTER
	if _clock > _quiet_until:
		_start(area, _rng.randf() < SWELL_CHANCE)


func _start(area: String, swell: bool) -> void:
	var stream: AudioStream = _streams.get(area)
	if stream == null:
		stream = load(AREAS[area])
		if stream == null:
			return
		if "loop" in stream:
			stream.set("loop", area == "greenhouse")
		_streams[area] = stream
	if _cue:
		_fade_out()
	var secs := _rng.randf_range(SWELL_SECS.x, SWELL_SECS.y) if swell else _rng.randf_range(STRETCH_SECS.x, STRETCH_SECS.y)
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -60.0
	p.bus = AudioHub.BUS_MUSIC
	# Behind the pause menu it plays on, ducked (AudioManager).
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	var length := stream.get_length()
	var room := maxf(length - secs - FADE_OUT - 2.0, 0.0)
	p.play(_rng.randf() * room)
	var where := _where(_site())
	var level := INSIDE_DB if where == "wreck" else (SWELL_DB if swell else OUTSIDE_DB)
	if area == "greenhouse":
		level = GREENHOUSE_DB
		secs = INF
	_ramp(p, level, GREENHOUSE_FADE if area == "greenhouse" else (SWELL_FADE_IN if swell else FADE_IN))
	_cue = p
	_cue_area = area
	_cue_swell = swell
	_cue_start = _clock
	_cue_end = _clock + secs


func _fade_out() -> void:
	var p := _cue
	_cue = null
	_cue_area = ""
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, SWELL_FADE_OUT if _cue_swell else FADE_OUT)
	tw.tween_callback(p.queue_free)


var _ramps := {}


func _ramp(p: AudioStreamPlayer, db: float, secs: float) -> void:
	if not is_instance_valid(p):
		return
	if _ramps.get(p, -999.0) == db:
		return
	_ramps[p] = db
	create_tween().tween_property(p, "volume_db", db, secs)
