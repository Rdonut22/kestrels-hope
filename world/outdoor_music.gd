extends Node

## Wind ambience outside the crashed ship. Silent until the player first steps out
## of the wreck, then plays on loop while outside and fades down inside. Also
## sets up the distant creaking trees (world/tree_creaks.gd).

@export var stream: AudioStream = preload("res://audio/wind_ambience.ogg")
@export var outside_db := -4.0
## Inside the wreck the wind is gone: the hull is quiet, and the ship's own
## sounds (ship/wreck_ambience.gd, the sparking wires and flickering lights
## in world/crash_story.gd) carry the interior.
@export var inside_db := -60.0
@export var fade_speed := 12.0  # dB per second

var _player: Node3D
var _ship: Node3D
var _music: AudioStreamPlayer
var _started := false


func _ready() -> void:
	_player = get_parent().get_node("Player")
	_ship = get_parent().get_node("Ship")
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	if "loop" in stream:
		stream.loop = true
	_music.volume_db = -60.0
	add_child(_music)
	# Trees creaking far off in the forest now and then (world/tree_creaks.gd).
	var creaks: Node3D = preload("res://world/tree_creaks.gd").new()
	creaks.name = "TreeCreaks"
	creaks.player = _player
	creaks.is_outside = is_outside
	add_child(creaks)
	# Inside the wreck: emergency-light buzz and the hull settling.
	var wreck: Node = preload("res://ship/wreck_ambience.gd").new()
	wreck.name = "WreckAmbience"
	wreck.player = _player
	wreck.is_outside = is_outside
	add_child(wreck)


func is_outside() -> bool:
	var p := _ship.to_local(_player.global_position)
	return p.x > 7.0 or p.x < -7.7 or p.z < -14.4 or p.z > 11.3 or p.y > 4.5


func _process(delta: float) -> void:
	var outside := is_outside()
	if outside and not _started:
		_started = true
		_music.play()
		# Out in the open: the crash site's music (AmbientMusic's cues).
		AudioHub.get_manager().set_state(AudioHub.State.EXPLORE)
	if not _started:
		return
	var target := outside_db if outside else inside_db
	_music.volume_db = move_toward(_music.volume_db, target, fade_speed * delta)
	# Faded right out inside: stopped, not just quiet.
	if _music.volume_db <= -59.0 and _music.playing:
		_music.stop()
	elif _music.volume_db > -59.0 and not _music.playing:
		_music.play()
