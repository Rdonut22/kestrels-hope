extends SceneTree

## Plays the December 2026 opening in the ship (ship/opening_cinematic.gd,
## interactables/pilot_seat.gd) from a fresh start, pressing to advance like
## a player would: the montage; Meki waking Gana in his pod; free control and
## "Look outside" at the window; the beacon gate (can't leave the quarters
## until the beacon's checked); the beacon; Meki's talk on walking into the
## cockpit; the pilot seat: the throttle fails, the reroute (simulated),
## "turn everything on", and holding the throttle until the crash site loads.
## Checks every line and speaker in order, the dialogue box's press rules,
## the locks (cockpit door, saving), and that the window move has no cuts.
##   godot --path . --script tools/opening_playtest.gd [-- <screenshot dir>]

const WAKE := [
	["ganna", "Another day drifting nowhere... maybe the corporation got my signal."],
	["meki", "Morning, Gana. Ship diagnostics: turbine is badly damaged, fuel remains low at 12%."],
	["ganna", "Wh... where are we?"],
	["meki", "We've been drifting off course for 43 days."],
	["meki", "I received a signal from this moon and was forced to stabilize the Kestrel in her orbit."],
	["ganna", "...Moon?"],
	["meki", "See for yourself."],
]
const BEACON := [
	["beacon", "EMERGENCY BEACON. Sent 43 days ago."],
	["ganna", "Mayday, this is the Kestrel."],
	["ganna", "We've been attacked by pirates off our mining course near Aphelion. Requesting extraction."],
	["beacon", "...No reply."],
]
const COCKPIT := [
	["meki", "Gana, we have very low fuel and the left turbine is badly damaged."],
	["meki", "We'll have to attempt a landing on this moon."],
	["ganna", "What are the odds of survival?"],
	["meki", "23 percent."],
	["ganna", "And they say droids don't have empathy."],
]
const REROUTE := [
	["meki", "I'll have to reroute the power. Meet me in engineering."],
]

var fails := 0
var shots := ""
var _once := {}
var _tested_typing := false
var _tested_hold := false


func _check(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c:
		fails += 1


func _check_once(what: String, c: bool) -> void:
	if not c and _once.get(what, true):
		_check(false, what)
	_once[what] = _once.get(what, true) and c


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[0] if args.size() > 0 else ""
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	Game.state().reset()
	root.set_meta("opening_cinematic", true)
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func _press(action := "interact", hold := 0) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	Input.action_press(action)
	await process_frame
	for i in hold:
		await process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	Input.action_release(action)
	await process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _speaker(box: DialogueBox) -> String:
	var shown := box.current_speaker_name()
	for s in ["ganna", "meki", "beacon", "ganna_recording"]:
		if shown == String(DialogueSpeakers.SPEAKERS[s]["name"]).to_upper():
			return "ganna" if s == "ganna_recording" else s
	return shown


## Press through `want` ([speaker, text] each) as a player would; returns
## the lines seen. `on_line` is called with the index of each new line.
func _play(box: DialogueBox, want: Array, on_line: Callable, watch_cam := false) -> Array:
	var seen := []
	var timeout := 0.0
	while seen.size() < want.size() or box.is_open():
		await process_frame
		timeout += 1.0 / 60.0
		if timeout > 400.0:
			_check(false, "dialogue timed out after %d lines" % seen.size())
			break
		if watch_cam:
			on_line.call(-1)
		if not box.is_open() or not box.is_waiting():
			continue
		var text: String = box.current_text()
		if seen.is_empty() or seen[-1][1] != text:
			var i := seen.size()
			seen.append([_speaker(box), text])
			_check_once("every opening line fits one box (no pages)", box.pages_left() == 0)
			_check_once("no choices in the opening", not (box.get("_choices") as Control).visible)
			await on_line.call(i)
		if box.is_typing():
			if not _tested_typing:
				await _press()
				_tested_typing = true
				_check(not box.is_typing() and box.is_open() and box.is_waiting(),
					"a press while typing completes the line instead of dismissing it")
			continue
		if not _tested_hold and float(box.get("_hold")) > 0.3:
			await _press()
			_tested_hold = true
			_check(box.is_open() and box.is_waiting() and box.current_text() == text,
				"a press inside the minimum hold doesn't dismiss the line")
			continue
		if not box.can_advance():
			continue
		await process_frame
		await _press()
		if seen.size() == want.size():
			break
	return seen


func _same(seen: Array, want: Array, what: String) -> void:
	_check(seen == want, "%s: every line, speaker and order (%d of %d)" % [what, seen.size(), want.size()])
	if seen != want:
		print("  saw: ", seen)


func _nothing(_i: int) -> void:
	pass


func _run() -> void:
	for i in 10:
		await process_frame
	var scene := current_scene
	var cine := scene.get_node_or_null("OpeningCinematic")
	_check(cine != null, "the opening cinematic starts in the ship")
	if cine == null:
		quit(1)
		return
	var player: CharacterBody3D = scene.get_node("Player")
	var hud: CanvasLayer = scene.get_node("HUD")
	var ship: Node3D = scene.get_node("ShipInterior")
	var gs: Node = Game.state()
	var meki: Node3D = get_first_node_in_group("meki")
	_check(player.process_mode == Node.PROCESS_MODE_DISABLED, "player control off")
	_check(not hud.visible, "gameplay HUD hidden")
	_check(not gs.can_save(), "no saving during the cutscene")
	_check(gs.opening_locked(), "opening locks on")
	_check(gs.meki_online and meki and not meki.get("dead"), "Meki is awake in space")
	# Montage: three 2-second shots (cockpit, lounge, kitchen).
	var mcam: Camera3D = cine.get("_cam")
	var fade: ColorRect = cine.get("_fade")
	var names := ["1_montage_cockpit", "2_montage_lounge", "3_montage_kitchen"]
	var montage: Array = cine.get("MONTAGE")
	for k in 3:
		var a: Vector3 = montage[k][0]
		var b: Vector3 = montage[k][1]
		var t0 := 0.0
		while t0 < 10.0 and not (mcam.position.distance_to(a.lerp(b, 0.5)) < 0.1 and fade.color.a < 0.05):
			await process_frame
			t0 += 1.0 / 60.0
		_check(t0 < 10.0, "montage shot %d shown" % (k + 1))
		await _shot(names[k])
	# Meki wakes Gana.
	var box: DialogueBox = cine.get("_box")
	var s1 := await _play(box, WAKE, func(i: int) -> void:
		if i == 0:
			await _shot("4_pod_wake"))
	_same(s1, WAKE, "wake-up")
	_check(meki.global_position.distance_to(ship.to_global(cine.get("MEKI_WAKE"))) < 0.6, "Meki floats over Gana's pod while they talk")
	# Free control in the quarters.
	await create_timer(2.5).timeout
	_check(player.process_mode != Node.PROCESS_MODE_DISABLED, "control enabled after the wake-up")
	_check(hud.visible, "HUD back for free roam")
	var local := ship.to_local(player.global_position)
	_check(local.z < -6.0 and local.z > -9.6, "Gana is in the quarters (z %.2f)" % local.z)
	var hook: Node = ship.get_node_or_null("LookOutside")
	_check(hook != null and hook.get("prompt") == "Look outside", "\"Look outside\" at the window")
	var door: Node = null
	for d in ship.find_children("*", "", true, false):
		if d.get("opening_lock") == true:
			door = d
	_check(door != null and door.name.contains("Cockpit"), "the cockpit door is locked for the opening")
	# The window: no lines, a long hold, music, no cuts.
	player.global_position = ship.to_global(Vector3(-0.4, 1.0, -8.7))
	await create_timer(0.3).timeout
	hook.interact(player)
	var cam: Camera3D = cine.get("_cam")
	var stats := {"jump": 0.0, "turn": 0.0, "last": cam.global_transform, "t": Time.get_ticks_usec()}
	for f in 4:
		await process_frame
	stats.last = cam.global_transform
	stats.t = Time.get_ticks_usec()
	_check(player.process_mode == Node.PROCESS_MODE_DISABLED, "control off at the window")
	var melody: AudioStreamPlayer = cine.get("_melody")
	_check(melody.stream != null and melody.playing, "piano and pads play at the window")
	var shot_taken := false
	var lines_at_window := 0
	while is_instance_valid(cam) and not gs.has_flag("opening_window_done"):
		await process_frame
		if is_instance_valid(cam):
			var now := Time.get_ticks_usec()
			var dt := maxf((now - int(stats.t)) / 1e6, 1.0 / 60.0)
			var last: Transform3D = stats.last
			stats.jump = maxf(stats.jump, cam.global_position.distance_to(last.origin) / dt)
			stats.turn = maxf(stats.turn, rad_to_deg((-cam.global_basis.z).angle_to(-last.basis.z)) / dt)
			stats.last = cam.global_transform
			stats.t = now
			if not shot_taken and cam.global_position.distance_to(ship.to_global(cine.get("WINDOW_EYE"))) < 0.05:
				shot_taken = true
				await _shot("5_window_moon")
		if box.is_open():
			lines_at_window += 1
	_check(lines_at_window == 0, "no dialogue at the window")
	_check(stats.jump < 3.0 and stats.turn < 90.0, "the camera moves to the glass with no cuts (fastest %.2f m/s, %.1f deg/s)" % [stats.jump, stats.turn])
	await create_timer(2.0).timeout
	_check(player.process_mode != Node.PROCESS_MODE_DISABLED, "control restored after the window")
	_check(gs.can_save(), "saving allowed again")
	# Trying to leave before checking the beacon.
	player.global_position = ship.to_global(Vector3(2.6, 1.0, -7.2))
	await create_timer(1.0).timeout
	local = ship.to_local(player.global_position)
	_check(local.x < 1.9 and local.z < -5.85, "leaving the quarters before the beacon: Gana is put back inside")
	await create_timer(3.5).timeout
	_check(gs.opening_locked(), "the cockpit door stays locked until the beacon's checked")
	# The beacon.
	var desk: Node = ship.get_node("Interactables/DeskDisplay")
	_check(desk.get_prompt() == "Emergency beacon", "the desk display is the emergency beacon")
	desk.interact(player)
	var hbox: DialogueBox = hud.dialogue()
	var b := await _play(hbox, BEACON, _nothing)
	_same(b, BEACON, "beacon")
	await create_timer(0.5).timeout
	_check(gs.has_flag("beacon_checked") and not gs.opening_locked(), "beacon checked: the way out opens")
	# Into the cockpit: Gana stops while Meki talks.
	player.global_position = ship.to_global(Vector3(4.0, 1.0, -8.2))
	await create_timer(0.5).timeout
	_check(player.process_mode == Node.PROCESS_MODE_DISABLED, "walking into the cockpit stops Gana in place")
	var c := await _play(box, COCKPIT, func(i: int) -> void:
		if i == 2:
			await _shot("6_twenty_three"))
	_same(c, COCKPIT, "cockpit")
	await create_timer(0.5).timeout
	_check(gs.has_flag("cockpit_briefed"), "cockpit talk recorded (cockpit_briefed)")
	_check(player.process_mode != Node.PROCESS_MODE_DISABLED, "control back after the cockpit talk")
	_check(not is_instance_valid(cine), "the opening cinematic ends")
	# The pilot seat: look at the throttle and push it.
	var seat: Node3D = get_first_node_in_group("pilot_seat")
	player.call("sit", seat)
	await create_timer(0.3).timeout
	_check(seat.seated_prompt(player) == "[Space] Stand up", "no menu in the seat, just [Space] Stand up")
	var panel: Node = seat.call("_panel")
	_look_at(player, panel.call("lever_point", 0))
	await create_timer(0.3).timeout
	_check(seat.get("_looking") == "throttle" and seat.seated_prompt(player) == "[E] Push the throttle", "looking at the left lever highlights the throttle")
	var ring: MeshInstance3D = seat.get("_ring")
	_check(ring != null and ring.visible, "the throttle lights up")
	await _shot("7_throttle")
	await _press()
	var r := await _play(hbox, REROUTE, _nothing)
	_same(r, REROUTE, "the throttle fails")
	_check(gs.has_flag("meki_waiting"), "Meki heads for engineering (meki_waiting)")
	var socket: Node = ship.get_node_or_null("Interactables/JackSocket")
	_check(socket != null and socket.call("_waiting"), "the jack socket is ready for the reroute")
	# The reroute puzzle is its own test (reroute_puzzle); here, solved.
	gs.power_restored = true
	await create_timer(0.3).timeout
	_look_at(player, (panel.call("lever_point", 1) + panel.call("lever_point", 2)) * 0.5)
	await create_timer(0.3).timeout
	_check(seat.seated_prompt(player) == "[E] Turn everything on", "with power, the systems levers: turn everything on")
	await _press()
	await create_timer(3.5).timeout
	_check(panel.call("systems_on"), "everything's on (all three switches)")
	_look_at(player, panel.call("lever_point", 0))
	await create_timer(0.3).timeout
	_check(seat.seated_prompt(player) == "[Hold E] Throttle up", "then the throttle: hold E")
	await _shot("8_throttle_up")
	Input.action_press("interact")
	var t := 0.0
	while t < 12.0 and not gs.has_flag("landing_started"):
		await create_timer(0.1).timeout
		t += 0.1
	Input.action_release("interact")
	_check(gs.has_flag("landing_started"), "holding the throttle starts the landing")
	t = 0.0
	while t < 15.0 and (current_scene == null or current_scene.scene_file_path != "res://crash_site.tscn"):
		await create_timer(0.1).timeout
		t += 0.1
	_check(current_scene != null and current_scene.scene_file_path == "res://crash_site.tscn", "the crash site takes over")
	_check(not gs.meki_online and gs.has_flag("meki_down"), "the crash knocks Meki out")
	for what in _once:
		if _once[what]:
			_check(true, what)
	print("FAILS: %d" % fails)
	quit(1 if fails else 0)


## Turn the seated camera to look at `at` (as the mouse would, inside the
## seat's look limits: player.gd clamps yaw to +-1.1, pitch -0.5..0.45).
func _look_at(player: Node, at: Vector3) -> void:
	var cam: Camera3D = player.get("_sit_cam")
	var best := Vector2.ZERO
	var best_a := INF
	var yaw := -1.1
	while yaw <= 1.1:
		var pitch := -0.5
		while pitch <= 0.45:
			player.set("_sit_look", Vector2(yaw, pitch))
			player.call("_aim_sit_cam")
			var a := (-cam.global_basis.z).angle_to(at - cam.global_position)
			if a < best_a:
				best_a = a
				best = Vector2(yaw, pitch)
			pitch += 0.02
		yaw += 0.02
	player.set("_sit_look", best)
	player.call("_aim_sit_cam")
	_check_once("the levers are in reach of the seated mouse-look", best_a < deg_to_rad(3.0))
