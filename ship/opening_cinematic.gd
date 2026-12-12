extends Node

## The opening in the ship (main.tscn), after the exterior drift (intro.gd):
##
##   montage   cockpit, lounge, kitchen: three slow 2-second shots.
##   wake      (cutscene, control locked) from Gana's sleeping pod, Meki
##             floats over and wakes him; they talk; "See for yourself."
##   free      control enabled in the quarters. E "Look outside" at the
##             round window starts...
##   window    (cutscene) the camera moves to the glass until the moon
##             fills the frame; piano and pads swell; a long hold.
##   beacon    Gana can't leave the quarters until he has checked the
##             emergency beacon on the desk display ("I should check the
##             beacon."). GameState.opening_locked() keeps the cockpit door
##             shut until then too.
##   cockpit   the first time he walks into the cockpit he stops while
##             Meki tells him they'll have to land. Then the pilot seat
##             takes over (interactables/pilot_seat.gd).
##
## Started by player.gd (root meta "opening_cinematic"; `start_at` "free"
## when a save from after the wake-up is loaded).
## Positions are in the ship's frame (forward -Z, floor y 0).

## Music slots (no suitable tracks in the project yet: the scene plays
## without them). The piano starts in intro.gd (root "OpeningMusic").
const MELODY := "res://audio/music/opening_melody.ogg"   # piano and pads at the window
const MUSIC_DB := -6.0

## Montage shots: [eye from, eye to, look at].
const MONTAGE := [
	[Vector3(4.0, 1.6, -9.6), Vector3(4.0, 1.52, -10.05), Vector3(4.0, 1.15, -13.6)],   # cockpit
	[Vector3(3.15, 1.7, 4.9), Vector3(3.35, 1.62, 4.45), Vector3(6.0, 0.7, 0.6)],      # lounge
	[Vector3(3.3, 1.65, -6.2), Vector3(3.5, 1.6, -5.95), Vector3(4.7, 1.05, -4.0)],    # kitchen
]
const SHOT_SECS := 2.0

## Gana's own pod is SleepPod1 (pillow at x -4.45, z -7.25): the wake-up
## is seen from his pillow, looking out at Meki. Then he stands here.
const GANA_AT := Vector3(-1.75, 0.0, -7.4)
const POD_EYE := Vector3(-4.15, 0.78, -7.25)
const MEKI_WAKE := Vector3(-3.15, 1.05, -7.15)
const MEKI_DRIFT := Vector3(-3.4, 0.98, -7.2)
## The round window (QuartersWindow: centre x -0.4, y 1.5, wall z -9.6).
const WINDOW_HOOK := Vector3(-0.4, 1.2, -9.25)
const WINDOW_EYE := Vector3(-0.4, 1.56, -9.42)
const WINDOW_LOOK := Vector3(-0.42, 0.05, -14.0)
## The quarters, for "has he left": x, z ranges.
const QUARTERS_X := Vector2(-4.8, 1.9)
const QUARTERS_Z := Vector2(-9.7, -5.85)
## Where he's put back when he tries to leave before checking the beacon.
const QUARTERS_BACK := Vector3(0.6, 0.0, -7.2)
## The cockpit (past its door at z -6.9): x, z ranges.
const COCKPIT_X := Vector2(2.2, 6.0)
const COCKPIT_Z := Vector2(-14.0, -7.5)

@export var start_at := "start"   # "start" or "free"

var _ship: Node3D
var _player: Node
var _hud: CanvasLayer
var _cam: Camera3D
var _ui: CanvasLayer
var _bars: Array[ColorRect] = []
var _fade: ColorRect
var _box: DialogueBox
var _melody: AudioStreamPlayer
var _tone: AudioStreamPlayer
var _hook: Node3D
var _meki: Node3D
var _watching := false
var _nudged := false
var _ran := false


func _ready() -> void:
	_player = get_parent().get_node_or_null("Player")
	_ship = get_parent().get_node_or_null("ShipInterior")
	_hud = get_parent().get_node_or_null("HUD")
	run.call_deferred()


func run() -> void:
	if _ran or _ship == null or _player == null:
		return
	_ran = true
	_build_ui()
	_build_audio()
	_meki = get_tree().get_first_node_in_group("meki") as Node3D
	Game.state().meki_online = true
	if _meki:
		_meki.call("wake_quiet")
	if start_at == "free":
		if not Game.state().has_flag("opening_window_done"):
			_add_window_hook()
		_watching = true
		return
	Game.state().set_flag("opening_started")
	add_to_group("cinematic")
	_lock(true)
	_cam = Camera3D.new()
	_cam.fov = 55
	_cam.near = 0.05
	_cam.far = 20000
	_ship.add_child(_cam)
	_cam.make_current()
	_fade.color.a = 1.0
	await _montage()
	await _wake()
	_enable_control()


# ---------- setup ----------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 5
	add_child(_ui)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 0.88
		bar.anchor_bottom = 0.12 if top else 1.0
		bar.visible = start_at != "free"
		_ui.add_child(bar)
		_bars.append(bar)
	_box = (load("res://ui/dialogue/dialogue_box.tscn") as PackedScene).instantiate()
	_box.set("width_share", 0.5)
	_box.set("max_width", 860.0)
	_ui.add_child(_box)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fade)


func _build_audio() -> void:
	_melody = AudioStreamPlayer.new()
	_melody.bus = "Master"
	add_child(_melody)
	if ResourceLoader.exists(MELODY):
		_melody.stream = load(MELODY)
	_tone = AudioStreamPlayer.new()
	_tone.stream = load("res://audio/sfx/beep.ogg")
	add_child(_tone)


## Player control and the gameplay HUD off (cutscene) or back on.
func _lock(on: bool) -> void:
	_player.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	if _hud:
		_hud.visible = not on
	for b in _bars:
		create_tween().tween_property(b, "modulate:a", 1.0 if on else 0.0, 0.8)
		b.visible = true


# ---------- beats ----------

func _montage() -> void:
	for i in MONTAGE.size():
		var shot: Array = MONTAGE[i]
		_place_cam(shot[0], shot[2])
		var tw := create_tween()
		tw.tween_method(func(k: float) -> void: _place_cam((shot[0] as Vector3).lerp(shot[1], k), shot[2]), 0.0, 1.0, SHOT_SECS)
		create_tween().tween_property(_fade, "color:a", 0.0, 0.5 if i == 0 else 0.25)
		await _wait(SHOT_SECS - 0.25)
		await _to(_fade, "color:a", 1.0, 0.25)


func _wake() -> void:
	# From his pillow: the pod's dark, Meki's lens drifts in and beeps.
	if _meki:
		_meki.global_position = _ship.to_global(MEKI_DRIFT + Vector3(0.8, 0.3, 0.0))
		_meki.call("hold_at", _ship.to_global(MEKI_DRIFT), _ship.to_global(POD_EYE))
	(_player.get("mesh") as Node3D).visible = false
	_place_cam(POD_EYE, MEKI_WAKE)
	for b in _bars:
		b.modulate.a = 1.0
	var settle := create_tween()
	settle.tween_property(_fade, "color:a", 0.35, 1.2)
	await settle.finished
	await _wait(0.6)
	if _meki:
		_meki.call("hold_at", _ship.to_global(MEKI_WAKE), _ship.to_global(POD_EYE))
	_beep()
	await _wait(0.5)
	_beep()
	await _to(_fade, "color:a", 0.0, 1.4)
	await _wait(0.6)
	await _say("ganna", "Another day drifting nowhere... maybe the corporation got my signal.", 1.4)
	await _say("meki", "Morning, Gana. Ship diagnostics: turbine is badly damaged, fuel remains low at 12%.", 1.2)
	await _say("ganna", "Wh... where are we?", 1.0)
	await _say("meki", "We've been drifting off course for 43 days.", 1.0)
	await _say("meki", "I received a signal from this moon and was forced to stabilize the Kestrel in her orbit.", 1.4)
	await _say("ganna", "...Moon?", 1.0)
	await _say("meki", "See for yourself.", 1.2)


## Control enabled in the quarters, facing the window; E at the window
## starts the window scene.
func _enable_control() -> void:
	await _to(_fade, "color:a", 1.0, 0.5)
	if _meki:
		_meki.call("release")
	var yaw := atan2(-(WINDOW_HOOK.x - GANA_AT.x), -(WINDOW_HOOK.z - GANA_AT.z))
	(_player as Node3D).global_position = _ship.to_global(GANA_AT + Vector3(0, 1.0, 0))
	if _player.has_method("_jumped"):
		_player.call("_jumped")
	(_player.get("pivot") as Node3D).rotation = Vector3(-0.1, yaw, 0)
	(_player.get("mesh") as Node3D).rotation.y = yaw
	(_player.get("mesh") as Node3D).visible = true
	(_player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D).make_current()
	_lock(false)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.8)
	_watching = true
	_add_window_hook()


func _add_window_hook() -> void:
	_hook = Node3D.new()
	_hook.set_script(load("res://interactables/cockpit_hook.gd"))
	_hook.name = "LookOutside"
	_hook.set("hook_id", "quarters_window")
	_hook.set("prompt", "Look outside")
	_hook.set("interact_range", 1.9)
	_hook.set("enabled", true)
	_hook.position = WINDOW_HOOK
	_ship.add_child(_hook)
	_hook.add_to_group("interactables")
	_hook.connect("used", func(_id: String, _p: Node) -> void: _window())


func _window() -> void:
	_hook.queue_free()
	add_to_group("cinematic")
	_lock(true)
	if not _cam:
		_cam = Camera3D.new()
		_cam.fov = 55
		_cam.near = 0.05
		_cam.far = 20000
		_ship.add_child(_cam)
	var pcam := _player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	var from := _ship.to_local(pcam.global_position)
	var from_look := _ship.to_local(pcam.global_position - pcam.global_basis.z * 4.0)
	_place_cam(from, from_look)
	_cam.make_current()
	(_player.get("mesh") as Node3D).visible = false
	var move := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_method(func(k: float) -> void: _place_cam(from.lerp(WINDOW_EYE, k), from_look.lerp(WINDOW_LOOK, k)), 0.0, 1.0, 3.5)
	_music_down(-14.0)
	if _melody.stream:
		_melody.volume_db = -30.0
		_melody.play()
		create_tween().tween_property(_melody, "volume_db", MUSIC_DB, 3.0)
	await move.finished
	await _wait(9.0)
	# The music fades into the hum of the ship.
	for p in [_melody, _opening_music()]:
		if p and p.playing:
			create_tween().tween_property(p, "volume_db", -50.0, 4.0)
	await _wait(1.0)
	await _to(_fade, "color:a", 1.0, 0.8)
	(_player.get("mesh") as Node3D).visible = true
	pcam.make_current()
	_cam.queue_free()
	_cam = null
	_lock(false)
	Game.state().set_flag("opening_window_done")
	remove_from_group("cinematic")
	await _to(_fade, "color:a", 0.0, 0.8)
	var m := _opening_music()
	if m:
		m.queue_free()


## The beacon gate and the cockpit beat, while Gana walks about.
func _process(_delta: float) -> void:
	if not _watching or _player.process_mode == Node.PROCESS_MODE_DISABLED:
		return
	if (_hud and _hud.is_busy()) or _box.is_open():
		return
	var gs := Game.state()
	var p := _ship.to_local((_player as Node3D).global_position)
	var in_quarters := p.x > QUARTERS_X.x and p.x < QUARTERS_X.y and p.z > QUARTERS_Z.x and p.z < QUARTERS_Z.y
	if not gs.has_flag("beacon_checked"):
		if in_quarters:
			_nudged = false
		elif not _nudged:
			_nudged = true
			_back_inside()
		return
	var in_cockpit := p.x > COCKPIT_X.x and p.x < COCKPIT_X.y and p.z > COCKPIT_Z.x and p.z < COCKPIT_Z.y
	if in_cockpit and not gs.has_flag("cockpit_briefed"):
		_watching = false
		_cockpit()


## Out of the quarters before checking the beacon: he stops and turns back.
func _back_inside() -> void:
	var body := _player as CharacterBody3D
	body.velocity = Vector3.ZERO
	body.global_position = _ship.to_global(QUARTERS_BACK + Vector3(0, 1.0, 0))
	if _player.has_method("_jumped"):
		_player.call("_jumped")
	_hud.think(["I should check the beacon."])


## Walking into the cockpit: he stops in place while Meki talks.
func _cockpit() -> void:
	var body := _player as CharacterBody3D
	body.velocity = Vector3.ZERO
	(_player.get("mesh") as Node3D).call("set_move", 0.0)
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	# Meki floats round in front of him to talk, out of the camera's way.
	if _meki:
		var head := body.global_position + Vector3(0, 0.6, 0)
		var ahead := -(_player.get("pivot") as Node3D).global_basis.z
		ahead.y = 0
		ahead = ahead.normalized()
		_meki.call("hold_at", head + ahead * 1.3 + Vector3(0, 0.15, 0), head)
	await _wait(0.3)
	_beep()
	await _say("meki", "Gana, we have very low fuel and the left turbine is badly damaged.", 1.0)
	await _say("meki", "We'll have to attempt a landing on this moon.", 1.2)
	await _say("ganna", "What are the odds of survival?", 1.0)
	await _wait(1.2)
	await _say("meki", "23 percent.", 1.4)
	await _say("ganna", "And they say droids don't have empathy.", 1.2)
	Game.state().set_flag("cockpit_briefed")
	if _meki:
		_meki.call("release")
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	remove_from_group("cinematic")
	queue_free()


# ---------- helpers ----------

func _say(who: String, text: String, hold: float) -> void:
	await _box.show_line(who, text, {"hold": hold})


func _beep() -> void:
	_tone.volume_db = -16.0
	_tone.pitch_scale = 0.85
	_tone.play()


func _opening_music() -> AudioStreamPlayer:
	return get_tree().root.get_node_or_null("OpeningMusic") as AudioStreamPlayer


func _music_down(db: float) -> void:
	var m := _opening_music()
	if m and m.playing:
		create_tween().tween_property(m, "volume_db", db, 2.0)


func _place_cam(eye: Vector3, look: Vector3) -> void:
	_cam.position = eye
	_cam.look_at(_ship.to_global(look))


func _to(obj: Object, prop: String, to: Variant, secs: float) -> void:
	var tw := create_tween()
	tw.tween_property(obj, prop, to, secs)
	await tw.finished


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs, false).timeout
