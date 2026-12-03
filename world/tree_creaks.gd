extends Node3D

## Trees creaking far off in the forest now and then while Gana is outside
## (audio/tree_creak.ogg): each time from a different spot 70-140 m away, at
## one of a few pitches (big old trunks lower, thinner ones higher), muffled
## by the distance. Made by world/outdoor_music.gd.

const STREAM := preload("res://audio/tree_creak.ogg")
## The pitches a creak can play at.
const PITCHES := [0.62, 0.74, 0.86, 1.0, 1.12]
## Seconds between creaks.
@export var gap_min := 60.0
@export var gap_max := 150.0
@export var distance_min := 70.0
@export var distance_max := 140.0
@export var volume_db := -2.0

var player: Node3D
## Asks whether Gana is outside (outdoor_music.gd is_outside).
var is_outside: Callable

var _voices: Array[AudioStreamPlayer3D] = []
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_wait = _rng.randf_range(gap_min * 0.4, gap_max * 0.6)
	# Two voices, so a creak can still be fading when the next one starts.
	for i in 2:
		var v := AudioStreamPlayer3D.new()
		v.stream = STREAM
		v.unit_size = 22.0
		v.max_distance = 400.0
		v.attenuation_filter_cutoff_hz = 2200.0
		v.attenuation_filter_db = -18.0
		v.volume_db = volume_db
		v.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(v)
		_voices.append(v)


func _process(delta: float) -> void:
	if player == null or (is_outside.is_valid() and not is_outside.call()):
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = _rng.randf_range(gap_min, gap_max)
	creak()


## One creak, somewhere off in the trees round Gana.
func creak() -> void:
	var v := _voices[0] if not _voices[0].playing else _voices[1]
	var a := _rng.randf() * TAU
	var r := _rng.randf_range(distance_min, distance_max)
	v.global_position = player.global_position + Vector3(cos(a) * r, _rng.randf_range(4.0, 14.0), sin(a) * r)
	v.pitch_scale = PITCHES[_rng.randi() % PITCHES.size()] * _rng.randf_range(0.97, 1.03)
	v.volume_db = volume_db + _rng.randf_range(-4.0, 1.0)
	v.play()
