class_name GalleyRadio
extends Node3D

## The radio on the galley's window counter, right of the stove (the user's
## model, ship/models/radio/radio.glb), playing a chiptune through its own
## speaker: audio/galley/radio_song.ogg, the user's track run through a
## radio chain (mono; 300 Hz high-pass, 4 kHz low-pass, +3 dB at 1.2 kHz;
## 6:1 compression; soft clipping, 16 kHz / 12-bit grit; slow vibrato; pink
## static and tuning crackle 21 dB under the music, band-passed the same).
## The sound comes from the speaker grille and fades with distance. E turns
## it off and on (remembered in the save: the "radio_off" flag). Added by
## ship/galley_windows.gd.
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
@export var volume_db := -19.0
## How far it carries: full loudness within unit_size, then fading.
@export var unit_size := 1.0
@export var max_distance := 10.0
@export var playing := true

var _player: AudioStreamPlayer3D
var _click: AudioStreamPlayer3D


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
	_click = AudioStreamPlayer3D.new()
	_click.name = "Click"
	_click.stream = load("res://audio/sfx/click.ogg")
	_click.volume_db = -10.0
	_click.unit_size = 1.0
	_click.position = _player.position
	add_child(_click)
	# E: on and off.
	var knob := RadioSwitch.new()
	knob.name = "Switch"
	knob.radio = self
	add_child(knob)
	if Engine.is_editor_hint():
		return
	playing = not Game.state().has_flag("radio_off")
	if playing:
		_player.play()


## E: turn it off, or back on.
func toggle() -> void:
	set_playing(not playing)
	if _click:
		_click.play()
	Game.state().flags["radio_off"] = not playing


func set_playing(on: bool) -> void:
	playing = on
	if _player == null:
		return
	if on and not _player.playing:
		_player.play()
	elif not on:
		_player.stop()


## The radio's E prompt: outlines the radio, turns it off and on.
class RadioSwitch extends Interactable:
	var radio: GalleyRadio

	func _enter_tree() -> void:
		super()
		interact_range = 1.8

	func get_prompt() -> String:
		return "Turn the radio off" if radio and radio.playing else "Turn the radio on"

	func interact(_player: Node) -> void:
		if radio:
			radio.toggle()

	func _targets() -> Array[Node]:
		var t: Array[Node] = []
		var m := radio.get_node_or_null("Model") if radio else null
		if m:
			t.append(m)
		return t
