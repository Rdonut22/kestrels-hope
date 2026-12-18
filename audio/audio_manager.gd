class_name AudioHub
extends Node

## The game's audio hub (autoload "AudioManager"); the rules it follows are in
## .claude/rules/godot-audio.md, the tracks in audio/MUSIC_MANIFEST.md.
##
## 1. Buses (default_bus_layout.tres, made by tools/make_bus_layout.gd):
##    Master <- Music, SFX, Ambience, UI, Dialogue, all at 0 dB. Every
##    AudioStreamPlayer/2D/3D that enters the tree still on "Master" is sent
##    to its bus here (ROUTES, by the script that owns it), so no sound in
##    the game plays straight to Master.
##
## 2. Music by state: SILENCE, MENU, OPENING, EXPLORE, SAFE_HUB, TENSION.
##    set_state() changes it and emits state_changed. MENU and OPENING play
##    their track (TRACKS) on a pair of players, crossfading A <-> B; EXPLORE
##    is the crash site's music, which world/ambient_music.gd (AmbientMusic)
##    plays in cues while the state is EXPLORE. play_music() / stop_music() /
##    music_volume() are for scenes that score a moment themselves (the
##    opening in the ship).
##
## 3. Ducking: while the game is paused, or a node in the "music_duckers"
##    group says wants_music_ducked() (the HUD: dialogue, terminals, the
##    book reader...), the Music bus dips DUCK_DB and a low-pass closes to
##    DUCK_CUTOFF_HZ. Near a playing in-world music source (the "diegetic_music"
##    group: the galley radio, the holo player, each with music_emitter()),
##    the score fades down so the two don't clash.
##
## Runs while paused (PROCESS_MODE_ALWAYS), so the ducking and fades carry on
## behind the pause menu.
##
## From other scripts: AudioHub.get_manager().set_state(AudioHub.State.MENU).
## get_manager() also works without autoloads (the scene builder and the
## test scripts), like Game.state().

signal state_changed(state: State)

enum State { SILENCE, MENU, OPENING, EXPLORE, SAFE_HUB, TENSION }

const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"
const BUS_AMBIENCE := &"Ambience"
const BUS_UI := &"UI"
const BUS_DIALOGUE := &"Dialogue"
const BUSES := [BUS_MUSIC, BUS_SFX, BUS_AMBIENCE, BUS_UI, BUS_DIALOGUE]

## Each state's own track and level. A state without a file here (or whose
## file doesn't exist yet) is silent.
const TRACKS := {
	# TODO: no menu theme in the project yet (menu.gd used to look for these).
	State.MENU: ["res://audio/menu_theme.ogg", -6.0],
	# TODO: the opening's piano isn't in the project yet (intro.gd's slot).
	State.OPENING: ["res://audio/music/opening_piano.ogg", -8.0],
	# TODO: SAFE_HUB and TENSION have no tracks yet.
}
## Crossfade between tracks (seconds).
const CROSSFADE := 2.0
const SILENT_DB := -60.0

const DUCK_DB := -7.0
const DUCK_CUTOFF_HZ := 900.0
const OPEN_CUTOFF_HZ := 20000.0
## How fast the bus follows (dB per second; the cutoff moves in step).
const DUCK_SPEED := 14.0
## Near an in-world music source: down by NEAR_DB within NEAR_FULL metres of
## it, easing back to nothing at NEAR_NONE.
const NEAR_DB := -24.0
const NEAR_FULL := 3.0
const NEAR_NONE := 9.0

## Where each sound goes, by the path of the script that owns its player
## (the player's own, or its nearest scripted parent's): the first match in
## order; anything else is SFX.
const ROUTES := [
	["res://world/ambient_music.gd", BUS_MUSIC],
	["res://audio/audio_manager.gd", BUS_MUSIC],
	["res://ui/dialogue/", BUS_DIALOGUE],
	["res://ui/ear_ring.gd", BUS_SFX],
	["res://ui/", BUS_UI],
	["res://menu.gd", BUS_UI],
	["res://world/outdoor_music.gd", BUS_AMBIENCE],
	["res://world/storm/", BUS_AMBIENCE],
	["res://world/tree_creaks.gd", BUS_AMBIENCE],
	["res://world/cliffs/waterfall.gd", BUS_AMBIENCE],
	["res://ship/ship_hum.gd", BUS_AMBIENCE],
	["res://ship/wreck_ambience.gd", BUS_AMBIENCE],
	["res://ship/galley_radio.gd", BUS_AMBIENCE],
	["res://interactables/holo_media_player.gd", BUS_AMBIENCE],
]

## The AudioManager autoload (made and added if it isn't loaded).
static func get_manager() -> AudioHub:
	var root := (Engine.get_main_loop() as SceneTree).root
	var am := root.get_node_or_null("AudioManager") as AudioHub
	if am:
		return am
	if not root.has_meta("audio_manager"):
		am = (load("res://audio/audio_manager.gd") as GDScript).new()
		am.name = "AudioManager"
		root.set_meta("audio_manager", am)
		root.add_child.call_deferred(am)
	return root.get_meta("audio_manager")


var state := State.SILENCE
var music_player_a: AudioStreamPlayer
var music_player_b: AudioStreamPlayer
var _active: AudioStreamPlayer
var _fades := {}   # player -> Tween
var _music_bus := -1
var _duck := 0.0   # 0 open .. 1 ducked
var _near_db := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_music_bus = AudioServer.get_bus_index(BUS_MUSIC)
	music_player_a = _music_player("MusicA")
	music_player_b = _music_player("MusicB")
	_active = music_player_a
	get_tree().node_added.connect(_on_node_added)
	for n in get_tree().root.find_children("*", "", true, false):
		_on_node_added(n)


func _music_player(name_: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = name_
	p.bus = BUS_MUSIC
	p.volume_db = SILENT_DB
	add_child(p)
	return p


## The buses, if default_bus_layout.tres is missing (a fresh checkout before
## Godot has read it, or a test's own SceneTree): the same layout.
func _ensure_buses() -> void:
	for name_ in BUSES:
		if AudioServer.get_bus_index(name_) == -1:
			var i := AudioServer.bus_count
			AudioServer.add_bus(i)
			AudioServer.set_bus_name(i, name_)
			AudioServer.set_bus_send(i, &"Master")
	var m := AudioServer.get_bus_index(BUS_MUSIC)
	var has_lp := false
	for e in AudioServer.get_bus_effect_count(m):
		if AudioServer.get_bus_effect(m, e) is AudioEffectLowPassFilter:
			has_lp = true
	if not has_lp:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = OPEN_CUTOFF_HZ
		AudioServer.add_bus_effect(m, lp)


# ------------------------------------------------------------------ routing

func _on_node_added(n: Node) -> void:
	if n is AudioStreamPlayer or n is AudioStreamPlayer2D or n is AudioStreamPlayer3D:
		# Deferred: a script that sets its player's bus just after adding it wins.
		_route.call_deferred(n)


func _route(n: Node) -> void:
	if not is_instance_valid(n) or StringName(n.get("bus")) != &"Master":
		return
	n.set("bus", bus_for(n))


## The bus a player belongs on (ROUTES).
func bus_for(n: Node) -> StringName:
	var owner_path := ""
	var at := n
	while at:
		var sc := at.get_script() as Script
		if sc and sc.resource_path != "":
			owner_path = sc.resource_path
			break
		at = at.get_parent()
	for r: Array in ROUTES:
		if owner_path.begins_with(r[0]):
			return r[1]
	return BUS_SFX


# -------------------------------------------------------------------- music

func set_state(to: State, fade := CROSSFADE) -> void:
	if to == state:
		return
	state = to
	var track: Array = TRACKS.get(to, [])
	if not track.is_empty() and ResourceLoader.exists(track[0]):
		play_music(track[0], track[1], fade)
	else:
		# Silent states, EXPLORE (AmbientMusic's cues) and states whose
		# track isn't in the project yet.
		stop_music(fade)
	state_changed.emit(to)


## Crossfades to `stream` (a path or an AudioStream); `loop` false plays it
## once (a scored moment).
func play_music(stream: Variant, db := -8.0, fade := CROSSFADE, from := 0.0, loop := true) -> void:
	var s := (load(stream) if stream is String else stream) as AudioStream
	if s == null:
		push_warning("AudioManager: no music at %s" % [stream])
		return
	if "loop" in s:
		s.set("loop", loop)
	var old := _active
	var next := music_player_b if _active == music_player_a else music_player_a
	_active = next
	next.stream = s
	next.volume_db = SILENT_DB
	next.play(from)
	_fade(next, db, fade)
	if old.playing:
		_fade(old, SILENT_DB, fade, true)


func stop_music(fade := CROSSFADE) -> void:
	for p in [music_player_a, music_player_b]:
		if p.playing:
			_fade(p, SILENT_DB, fade, true)


## The playing track's level, eased there over `secs`.
func music_volume(db: float, secs := 2.0) -> void:
	if _active.playing:
		_fade(_active, db, secs)


func is_music_playing() -> bool:
	return music_player_a.playing or music_player_b.playing


## dB fades on a sine curve (equal-power-ish over a dB scale).
func _fade(p: AudioStreamPlayer, db: float, secs: float, then_stop := false) -> void:
	var old: Tween = _fades.get(p)
	if old and old.is_valid():
		old.kill()
	if secs <= 0.0:
		p.volume_db = db
		if then_stop:
			p.stop()
		return
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(p, "volume_db", db, secs)
	if then_stop:
		tw.tween_callback(p.stop)
	_fades[p] = tw


# ------------------------------------------------------------------ ducking

func _process(delta: float) -> void:
	if _music_bus < 0:
		return
	var want := 1.0 if _wants_duck() else 0.0
	_duck = move_toward(_duck, want, delta * DUCK_SPEED / absf(DUCK_DB))
	_near_db = move_toward(_near_db, _near_target(), delta * DUCK_SPEED)
	AudioServer.set_bus_volume_db(_music_bus, DUCK_DB * _duck + _near_db)
	# The cutoff moves on a log scale with the dip; fully open, the filter
	# is switched off so it doesn't colour the top end.
	var lp_on := _duck > 0.001
	AudioServer.set_bus_effect_enabled(_music_bus, 0, lp_on)
	if lp_on:
		var lp := AudioServer.get_bus_effect(_music_bus, 0) as AudioEffectLowPassFilter
		if lp:
			lp.cutoff_hz = exp(lerpf(log(OPEN_CUTOFF_HZ), log(DUCK_CUTOFF_HZ), _duck))


func _wants_duck() -> bool:
	if get_tree().paused:
		return true
	for n in get_tree().get_nodes_in_group("music_duckers"):
		if n.has_method("wants_music_ducked") and n.call("wants_music_ducked"):
			return true
	return false


## How far down the score goes for the nearest playing in-world music.
func _near_target() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var best := 0.0
	for n in get_tree().get_nodes_in_group("diegetic_music"):
		if not n.has_method("music_emitter"):
			continue
		var p := n.call("music_emitter") as AudioStreamPlayer3D
		if p == null or not p.playing or not p.is_inside_tree():
			continue
		var d := cam.global_position.distance_to(p.global_position)
		var k := 1.0 - clampf((d - NEAR_FULL) / (NEAR_NONE - NEAR_FULL), 0.0, 1.0)
		best = minf(best, NEAR_DB * k)
	return best
