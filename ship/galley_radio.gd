class_name GalleyRadio
extends Node3D

## The radio on the galley's window counter, right of the stove (the user's
## model, ship/models/radio/radio.glb), playing a chiptune through its own
## speaker: audio/galley/radio_song.ogg, the user's track run through a
## radio chain (mono; 300 Hz high-pass, 4 kHz low-pass, +3 dB at 1.2 kHz;
## 6:1 compression; soft clipping, 16 kHz / 12-bit grit; slow vibrato; pink
## static and tuning crackle 21 dB under the music, band-passed the same).
## The sound comes from the speaker grille and fades with distance; while it
## plays, tiny glowing notes (the user's, ship/models/radio/notes.png: eight
## frames) drift up from it and fade away. E turns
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
const NOTES := "res://ship/models/radio/notes.png"
const NOTE_SIZE := 0.055

## The radio's width (metres).
@export var width := 0.34
@export var volume_db := -19.0
## How far it carries: full loudness within unit_size, then fading.
@export var unit_size := 1.0
@export var max_distance := 10.0
@export var playing := true

var _player: AudioStreamPlayer3D
var _click: AudioStreamPlayer3D
var _notes: CPUParticles3D


func _ready() -> void:
	# The score fades down while you're near it playing (AudioManager).
	add_to_group("diegetic_music")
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
	_notes = _make_notes(_player.position + Vector3(0, 0.02, 0.02))
	add_child(_notes)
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
	_notes.emitting = playing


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
	if _notes:
		_notes.emitting = on
	if on and not _player.playing:
		_player.play()
	elif not on:
		_player.stop()


## Tiny notes rising from the speaker and fading: one every half second or
## so, each a random frame of the note sheet, drifting up and a little to
## the side, tilting, growing in and shrinking away.
func _make_notes(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Notes"
	p.position = at
	p.amount = 6
	p.lifetime = 3.2
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.02
	p.direction = Vector3(0, 1, 0.35)
	p.spread = 35.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.1
	p.gravity = Vector3(0, 0.012, 0)
	p.damping_min = 0.01
	p.damping_max = 0.02
	p.angle_min = -25.0
	p.angle_max = 25.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.15
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.4))
	sc.add_point(Vector2(0.15, 1.0))
	sc.add_point(Vector2(0.7, 0.9))
	sc.add_point(Vector2(1.0, 0.3))
	p.scale_amount_curve = sc
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 0.95))
	fade.add_point(0.6, Color(1, 1, 1, 0.8))
	p.color_ramp = fade
	# A random note each (the sheet's 4 x 2 frames, chosen by offset).
	p.anim_offset_min = 0.0
	p.anim_offset_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(NOTE_SIZE, NOTE_SIZE)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(NOTES)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.6, 1.35, 1.1)    # glowing: brighter than the room
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.particles_anim_h_frames = 4
	m.particles_anim_v_frames = 2
	m.particles_anim_loop = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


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


## For AudioManager: the player the radio's song plays from.
func music_emitter() -> AudioStreamPlayer3D:
	return _player
