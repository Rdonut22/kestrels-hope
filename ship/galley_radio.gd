class_name GalleyRadio
extends Node3D

## The radio on the galley's window counter, right of the stove (the user's
## model, ship/models/radio/radio.glb), playing a chiptune through its own
## speaker: audio/galley/radio_song.ogg, the user's track with a small
## radio speaker baked in (mono, bass and treble cut, a mid bump, a little
## squash and grit, faint hiss). The sound comes from the speaker grille and
## fades with distance. Added by ship/galley_windows.gd.
##
## Axes: the model's front (speaker, dial) faces +Z; this node's origin is
## on the counter top, under the radio's middle.

const MODEL := "res://ship/models/radio/radio.glb"
const SONG := "res://audio/galley/radio_song.ogg"
## The model's size (model units): its width, and its height with the aerial.
const SRC_WIDTH := 1.902
const SRC_BOTTOM := -0.805
## Where the speaker grille is, on the model (model units).
const SPEAKER := Vector3(-0.55, 0.0, 0.43)

## The radio's width (metres).
@export var width := 0.34
@export var volume_db := -9.0
## How far it carries: full loudness within unit_size, then fading.
@export var unit_size := 1.6
@export var max_distance := 14.0
@export var playing := true

var _player: AudioStreamPlayer3D


func _ready() -> void:
	var s := width / SRC_WIDTH
	var scene := load(MODEL) as PackedScene
	if scene:
		var m: Node3D = scene.instantiate()
		m.name = "Model"
		m.scale = Vector3.ONE * s
		m.position = Vector3(0, -SRC_BOTTOM * s, 0)
		add_child(m)
	_player = AudioStreamPlayer3D.new()
	_player.name = "Speaker"
	var song := load(SONG) as AudioStreamOggVorbis
	if song:
		song.loop = true
		_player.stream = song
	_player.position = (SPEAKER - Vector3(0, SRC_BOTTOM, 0)) * s
	_player.volume_db = volume_db
	_player.unit_size = unit_size
	_player.max_distance = max_distance
	# A wall or two away, it's muffled.
	_player.attenuation_filter_cutoff_hz = 3000.0
	_player.attenuation_filter_db = -12.0
	add_child(_player)
	if playing and not Engine.is_editor_hint():
		_player.play()


func set_playing(on: bool) -> void:
	playing = on
	if _player == null:
		return
	if on and not _player.playing:
		_player.play()
	elif not on:
		_player.stop()
