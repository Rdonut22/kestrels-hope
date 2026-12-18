class_name ColdBody
extends Node3D

## How Gana's body copes with the cold (added by character_model.gd to
## every Gana): one place where his breathing, shivering, posture and the
## little things he does to keep warm are decided together, so they read as
## one body reacting rather than separate effects.
##
##   feeling     BodyTemperature (character/cold/body_temperature.gd): how
##               cold he is, 0..1, and the four states.
##   breathing   in and out at a rate that varies breath to breath, quicker
##               when he moves, now and then a long heavy one. His chest and
##               shoulders follow it (ColdPose.chest) and vapor leaves his
##               mouth only on the out-breath (BreathVapor), when the air's
##               cold enough to show it.
##   shivering   in bursts with calm between, more often and stronger the
##               colder he is; a faint constant tremor when he's freezing.
##   posture     hunched and drawn in with the cold, and still so (a little
##               less) while he walks or runs.
##   idle        standing still and cold he rubs his arms, rubs his hands,
##               blows into them (with a heavy breath into his cupped hands)
##               or curls in on himself; picked at random at irregular
##               times, more often the colder he is. Moving stops them at
##               once: they never hold him up.
##   daze        daze(seconds): just after the crash he's unsteady,
##               slumped and breathing hard; it eases off.
##   thunder     a loud crack (the storm's thunder signal) makes him flinch.
##
## Nothing here changes how he moves or what he can do: it's all on top.

@export_group("Breathing")
## Seconds per breath standing, and running flat out.
@export var breath_period := 3.9
@export var breath_period_running := 1.6
## Breath to breath variation (share of the period).
@export_range(0.0, 0.5) var breath_variation := 0.16
## Share of each breath spent breathing in.
@export_range(0.2, 0.7) var inhale_share := 0.42
## A heavy breath every this many (random between).
@export var heavy_every := Vector2i(4, 8)
@export_group("Shivering")
@export var shiver_intensity := 1.0
@export var shiver_frequency := 1.0
## How cold (0..1) before he shivers at all.
@export_range(0.0, 1.0) var shiver_from := 0.38
## Now and then a shiver comes with a sound from him (a shaky "brr", teeth
## chattering): only standing still, at most this often (seconds), and only
## on this share of bursts. The recordings: SHIVER_SOUNDS, if added.
@export var shiver_sound_gap := 14.0
@export_range(0.0, 1.0) var shiver_sound_chance := 0.45
@export var shiver_sound_db := -8.0
@export_group("Idle behaviour")
## Seconds between things he does to keep warm, at the coldest (longer
## when less cold).
@export var idle_interval := Vector2(3.0, 8.0)
## How long each lasts.
@export var idle_length := Vector2(3.5, 6.5)
## How cold before he does them.
@export_range(0.0, 1.0) var idle_from := 0.3
@export_group("Blending")
@export var gesture_blend_in := 0.7
@export var gesture_blend_out := 0.6
## Out of a gesture this fast when he starts moving.
@export var gesture_cancel := 0.22

var model: Node3D
var temp: BodyTemperature
var pose: ColdPose
var vapor: BreathVapor

var _player: Node
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _move := 0.0
# Breathing.
var _phase := 0.0
var _period := 3.9
var _breathing_out := false
var _count := 0
var _next_heavy := 5
var _heavy := false
# Shivering.
var _shiver := 0.0
var _burst := 0.0
var _calm := 2.0
# Gestures.
var _gesture := ""
var _gw := 0.0
var _g_time := 0.0
var _g_len := 0.0
var _wait := 4.0
# Daze and flinch.
var _daze := 0.0
var _daze_secs := 1.0
var _flinch := 0.0
var _heard: Array[Node] = []
var _voice: AudioStreamPlayer3D
var _voice_streams: Array[AudioStream] = []
var _voice_last := -100.0
var _voice_pick := -1

## Gana shivering out loud: real recordings (see audio/README.md); any of
## these that exist are used, none means he shivers silently.
const SHIVER_SOUNDS := ["res://audio/cold/shiver_1.wav", "res://audio/cold/shiver_2.wav", "res://audio/cold/shiver_3.wav"]


func _enter_tree() -> void:
	add_to_group("cold_body")


func _ready() -> void:
	_rng.randomize()
	top_level = false
	_player = model.get_parent() if model else null
	temp = BodyTemperature.new()
	temp.name = "BodyTemperature"
	add_child(temp)
	vapor = BreathVapor.new()
	vapor.name = "BreathVapor"
	add_child(vapor)
	for path in SHIVER_SOUNDS:
		if ResourceLoader.exists(path):
			_voice_streams.append(load(path))
	_voice = AudioStreamPlayer3D.new()
	_voice.name = "ShiverVoice"
	_voice.unit_size = 3.0
	_voice.bus = AudioHub.BUS_SFX
	_voice.position = Vector3(0, 1.5, 0)
	add_child(_voice)
	_period = breath_period
	_next_heavy = _rng.randi_range(heavy_every.x, heavy_every.y)
	_wait = _rng.randf_range(idle_interval.x, idle_interval.y)


## How cold he is, 0..1.
func level() -> float:
	return temp.level() if temp else 0.0


## Just after the crash: unsteady and breathing hard for `secs`, easing off.
func daze(secs: float) -> void:
	_daze = 1.0
	_daze_secs = maxf(secs, 0.1)


## A loud crack of thunder: power 0..1.
func startle(power: float) -> void:
	if power < 0.5 or _busy():
		return
	_flinch = maxf(_flinch, clampf(power, 0.0, 1.0))
	# A sharp breath in.
	if _breathing_out:
		_phase = 0.0
		_breathing_out = false


func _busy() -> bool:
	if _player == null:
		return false
	if _player.get("_seat") != null or _player.get("_bike") != null or _player.get("_cooking") != null:
		return true
	var raise: Node = model.get("_raise") if model else null
	return raise != null and float(raise.get("amount")) > 0.01


func _process(delta: float) -> void:
	if temp == null or model == null:
		return
	_time += delta
	_listen_for_thunder()
	var cold := temp.level()
	var moving_now := clampf(float(model.get("_move")), 0.0, 1.0)
	_move = move_toward(_move, moving_now, delta * 4.0)
	var busy := _busy()
	_daze = move_toward(_daze, 0.0, delta / _daze_secs)
	_flinch = move_toward(_flinch, 0.0, delta * 2.2)
	_breathe(delta, cold)
	_shake(delta, cold)
	_idle(delta, cold, busy, moving_now > 0.06)
	if pose:
		pose.time = _time
		pose.posture = clampf(cold + 0.2 * _daze, 0.0, 1.0)
		pose.moving = _move
		pose.shiver = _shiver
		pose.gesture = _gesture
		pose.gesture_weight = _gw
		pose.daze = _daze
		pose.flinch = _flinch
		pose.shiver_intensity = shiver_intensity
		pose.shiver_frequency = shiver_frequency
		# The breath vapor leaves his mouth (after this frame's pose).
		var sk := pose.get_skeleton()
		if sk:
			var mouth := sk.global_transform * pose.mouth
			var face := (sk.global_basis * pose.facing).normalized()
			if _gesture == "blow_hands" and _gw > 0.5:
				face = (face + Vector3(0, -0.6, 0)).normalized()
			vapor.follow(mouth, face, temp.breath() * (0.0 if busy else 1.0), temp.wind())


# --------------------------------------------------------------- breathing

func _breathe(delta: float, cold: float) -> void:
	var base := lerpf(breath_period, breath_period_running, _move)
	base *= lerpf(1.0, 0.62, _daze)
	_phase += delta / _period
	var inhale := inhale_share
	if not _breathing_out and _phase >= inhale:
		_breathing_out = true
		var out_secs := (1.0 - inhale) * _period * 0.8
		var strength := 1.0
		if _heavy:
			out_secs *= 1.5
			strength = 1.7
		vapor.exhale(out_secs, strength)
	if _phase >= 1.0:
		_phase = 0.0
		_breathing_out = false
		_count += 1
		# The next breath: a little different every time.
		_heavy = false
		if _count >= _next_heavy or (_daze > 0.5 and _rng.randf() < 0.4):
			_heavy = true
			_count = 0
			_next_heavy = _rng.randi_range(heavy_every.x, heavy_every.y)
		# Blowing into his hands: every breath is a long, warm one.
		if _gesture == "blow_hands" and _gw > 0.7:
			_heavy = true
		_period = base * (1.0 + _rng.randf_range(-breath_variation, breath_variation)) * (1.35 if _heavy else 1.0)
	# The chest: rises breathing in, settles breathing out.
	var chest := smoothstep(0.0, inhale, _phase) if not _breathing_out else 1.0 - smoothstep(inhale, 1.0, _phase)
	if pose:
		pose.chest = chest * lerpf(0.5, 1.0, maxf(cold, _daze)) * (1.4 if _heavy else 1.0)


# --------------------------------------------------------------- shivering

func _shake(delta: float, cold: float) -> void:
	var aim := 0.0
	if cold > shiver_from:
		var k := inverse_lerp(shiver_from, 1.0, cold)
		if _burst > 0.0:
			_burst -= delta
			aim = lerpf(0.45, 1.0, k)
		else:
			_calm -= delta
			# Freezing: never quite still.
			aim = 0.18 * smoothstep(0.5, 1.0, k)
			if _calm <= 0.0:
				_burst = _rng.randf_range(0.5, 2.0) * lerpf(0.7, 1.4, k)
				_calm = _rng.randf_range(1.5, 6.0) * lerpf(1.7, 0.6, k)
				_shiver_voice()
	# Less while he's busy moving; bursts come on and die away quickly.
	aim *= lerpf(1.0, 0.45, _move)
	_shiver = move_toward(_shiver, aim, delta * 5.0)


## A shiver out loud, now and then: standing still, not busy, not in the
## middle of blowing into his hands, never too often or the same take twice.
func _shiver_voice() -> void:
	if _voice_streams.is_empty() or _move > 0.1 or _busy() or _gesture == "blow_hands":
		return
	if _time - _voice_last < shiver_sound_gap or _rng.randf() > shiver_sound_chance:
		return
	var i := _rng.randi_range(0, _voice_streams.size() - 1)
	if i == _voice_pick and _voice_streams.size() > 1:
		i = (i + 1) % _voice_streams.size()
	_voice_pick = i
	_voice_last = _time
	_voice.stream = _voice_streams[i]
	_voice.volume_db = shiver_sound_db + _rng.randf_range(-2.0, 1.0)
	_voice.pitch_scale = _rng.randf_range(0.96, 1.04)
	_voice.play()
	# The breath goes with it: a shaky one out.
	_burst = maxf(_burst, 1.2)


# --------------------------------------------------------------- idle

func _idle(delta: float, cold: float, busy: bool, moving: bool) -> void:
	if _gesture != "":
		_g_time += delta
		var stop := busy or moving or _g_time >= _g_len or cold < idle_from * 0.6
		if stop:
			_gw = move_toward(_gw, 0.0, delta / (gesture_cancel if (busy or moving) else gesture_blend_out))
			if _gw <= 0.0:
				_gesture = ""
				_wait = _rng.randf_range(idle_interval.x, idle_interval.y) * lerpf(2.2, 1.0, cold)
		else:
			_gw = move_toward(_gw, 1.0, delta / gesture_blend_in)
		return
	if busy or moving or cold < idle_from or _daze > 0.6:
		_wait = maxf(_wait, 1.5)
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_gesture = _pick(cold)
	_g_time = 0.0
	_g_len = _rng.randf_range(idle_length.x, idle_length.y)
	if _gesture == "curl":
		_g_len *= 0.7


## What to do: weighted by how cold he is (and not the same thing twice
## in a row if it can be helped).
func _pick(cold: float) -> String:
	var freezing := smoothstep(0.65, 0.9, cold)
	var options := {
		"rub_arms": 0.35,
		"rub_hands": lerpf(0.35, 0.15, freezing),
		"blow_hands": lerpf(0.18, 0.3, freezing),
		"curl": lerpf(0.06, 0.2, freezing),
	}
	options.erase(_last_gesture)
	var total := 0.0
	for k in options:
		total += float(options[k])
	var r := _rng.randf() * total
	for k in options:
		r -= float(options[k])
		if r <= 0.0:
			_last_gesture = k
			return k
	_last_gesture = "rub_arms"
	return "rub_arms"


var _last_gesture := ""


# --------------------------------------------------------------- thunder

func _listen_for_thunder() -> void:
	for w in get_tree().get_nodes_in_group("weather"):
		if not _heard.has(w) and w.has_signal("thunder"):
			_heard.append(w)
			w.connect("thunder", startle)
