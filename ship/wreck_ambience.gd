extends Node

## The inside of the crashed Kestrel (crash site only; added by
## world/outdoor_music.gd). Until the power is rerouted the ship is dead
## except for the backup cell running the red emergency lights, so it should
## sound like it: no air handlers, no reactor hum, just the faint buzz of the
## emergency lights and the bent hull ticking and groaning as it settles.
## Once Game.state().power_restored, the buzz gives way to the ship's normal
## hum. Everything here fades out when Gana steps outside, and stays quiet
## while he's switched off (start menu, crash cinematic, waking up).

## Backup-power buzz of the emergency lights (synthesised: mains hum and a
## thin ballast whine, a 6 s seamless loop).
const BUZZ := "res://audio/wreck/emergency_buzz.wav"
## The ship's running hum, once the power is back (as aboard in space).
const HUM := "res://audio/space_hum.ogg"
## Settling hull: short metal ticks (cooling, stressed plates) and slow
## groans (the frame shifting), synthesised; plus the existing thunk pitched
## down for loose debris shifting somewhere aft.
const TICKS := ["res://audio/wreck/hull_tick_1.wav", "res://audio/wreck/hull_tick_2.wav"]
const GROANS := ["res://audio/wreck/hull_groan_1.wav", "res://audio/wreck/hull_groan_2.wav"]
const DEBRIS := "res://audio/sfx/thunk.ogg"

## Kept barely there: the wreck should sound almost silent.
@export var buzz_db := -50.0
@export var hum_db := -20.0
@export var fade_speed := 12.0  # dB per second
## Seconds between settling sounds (picked at random in this range).
@export var settle_gap := Vector2(14.0, 32.0)

const SILENT := -60.0

## Set by outdoor_music.gd.
var player: Node3D
var is_outside: Callable

var _buzz: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _wait := 3.0


func _ready() -> void:
	_buzz = _loop(BUZZ, "Buzz")
	_hum = _loop(HUM, "Hum")
	for i in 3:
		var v := AudioStreamPlayer3D.new()
		v.name = "Settle%d" % i
		v.unit_size = 4.0
		v.max_distance = 30.0
		v.attenuation_filter_cutoff_hz = 6000.0
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(v)
		_voices.append(v)


func _loop(path: String, node_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	var s := load(path) as AudioStream
	if s is AudioStreamWAV:
		s = s.duplicate()
		(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(s as AudioStreamWAV).loop_begin = 0
		(s as AudioStreamWAV).loop_end = int((s as AudioStreamWAV).get_length() * (s as AudioStreamWAV).mix_rate)
	elif "loop" in s:
		s = s.duplicate()
		s.set("loop", true)
	p.stream = s
	p.volume_db = SILENT
	add_child(p)
	return p


func _process(delta: float) -> void:
	if player == null or not is_outside.is_valid():
		return
	# Not under the start menu (which shows this scene) or the crash
	# cinematic / waking up: both switch Gana off.
	var inside: bool = player.can_process() and not is_outside.call()
	var powered: bool = Game.state().power_restored
	_fade(_buzz, buzz_db if inside and not powered else SILENT, delta)
	_fade(_hum, hum_db if inside and powered else SILENT, delta)
	if not inside:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = randf_range(settle_gap.x, settle_gap.y)
		_settle()


func _fade(p: AudioStreamPlayer, target: float, delta: float) -> void:
	p.volume_db = move_toward(p.volume_db, target, fade_speed * delta)
	if p.volume_db > SILENT + 1.0 and not p.playing:
		p.play()
	elif p.volume_db <= SILENT + 1.0 and p.playing:
		p.stop()


## One settling sound somewhere in the hull near Gana: mostly ticks, now and
## then a groan, rarely debris shifting.
func _settle() -> void:
	var v := _voices[_next]
	_next = (_next + 1) % _voices.size()
	var roll := randf()
	var path: String
	if roll < 0.6:
		path = TICKS.pick_random()
		v.volume_db = randf_range(-24.0, -16.0)
		v.pitch_scale = randf_range(0.8, 1.25)
	elif roll < 0.9:
		path = GROANS.pick_random()
		v.volume_db = randf_range(-20.0, -13.0)
		v.pitch_scale = randf_range(0.75, 1.1)
	else:
		path = DEBRIS
		v.volume_db = randf_range(-24.0, -18.0)
		v.pitch_scale = randf_range(0.45, 0.6)
	v.stream = load(path)
	# Off to one side and up in the frame, a few metres away.
	var a := randf() * TAU
	var r := randf_range(2.5, 7.0)
	v.global_position = player.global_position + Vector3(cos(a) * r, randf_range(0.5, 2.0), sin(a) * r)
	v.play()
