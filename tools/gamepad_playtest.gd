extends SceneTree

## Controller support (ui/gamepad.gd), driven by synthetic controller
## events: every action has its button or stick; the left stick walks; the
## right stick turns the view on foot and in the pilot seat; the use button
## works the keycap's object and the keycap names it; B never pauses, Start
## does; in the pilot seat the right trigger takes the throttle and the
## right stick pushes it (and not the view). Needs no real controller.
##   godot --headless --path . --script tools/gamepad_playtest.gd

var fails := 0


func _check(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	Game.state().reset()
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _button(b: int, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	ev.pressed = down
	Input.parse_input_event(ev)
	await process_frame
	await process_frame


func _axis(a: int, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = a
	ev.axis_value = v
	Input.parse_input_event(ev)
	await process_frame


func _run() -> void:
	await _frames(30)
	var scene := current_scene
	var player: Node3D = scene.get_node("Player")
	# Every action in the tables got its controller event.
	var missing := []
	for a in Gamepad.BUTTONS.keys() + Gamepad.AXES.keys():
		if a == "toggle_vitals" and not InputMap.has_action(a):
			continue
		if not InputMap.has_action(a) or not InputMap.action_get_events(a).any(func(e: InputEvent) -> bool:
				return e is InputEventJoypadButton or e is InputEventJoypadMotion):
			missing.append(a)
	_check(missing.is_empty(), "every action has a controller button or stick %s" % [missing])
	_check(InputMap.action_get_events("interact").any(func(e: InputEvent) -> bool: return e is InputEventKey),
		"the keyboard keys are still there")
	# The left stick walks.
	var from := player.global_position
	await _axis(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(45)
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	_check(player.global_position.distance_to(from) > 0.4, "the left stick walks Gana (%.2f m)" % player.global_position.distance_to(from))
	_check(Gamepad.using_pad, "a controller in hand is noticed")
	# The right stick turns the view.
	var pivot: Node3D = player.get("pivot")
	var yaw := pivot.rotation.y
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(20)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	_check(pivot.rotation.y < yaw - 0.3, "the right stick turns the view (right turns right)")
	var pitch := pivot.rotation.x
	await _axis(JOY_AXIS_RIGHT_Y, -1.0)
	await _frames(10)
	await _axis(JOY_AXIS_RIGHT_Y, 0.0)
	_check(pivot.rotation.x > pitch + 0.1, "pushing the right stick up looks up")
	# Keycaps name the controller's use button.
	_check(Gamepad.label("interact", "E") == Gamepad.button_name(JOY_BUTTON_X), "the keycap shows the use button (%s)" % Gamepad.label("interact", "E"))
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = false
	Input.parse_input_event(key)
	await process_frame
	_check(Gamepad.label("interact", "E") == "E", "back on the keyboard, it shows E again")
	# B doesn't pause; Start does, and B closes it.
	await _button(JOY_BUTTON_B, true)
	await _button(JOY_BUTTON_B, false)
	_check(not paused, "B (back) doesn't pause the game")
	await _button(JOY_BUTTON_START, true)
	await _button(JOY_BUTTON_START, false)
	_check(paused, "Start pauses")
	# (Headless draws no frames, so the menu that shows after the next frame
	# is shown here.)
	var menu: Control = root.get_node("PauseMenu").get("_root")
	await _frames(5)
	if not menu.visible:
		menu.show()
	await _button(JOY_BUTTON_B, true)
	await _button(JOY_BUTTON_B, false)
	_check(not paused, "B closes the pause menu")
	# The pilot seat: look with the stick, take the throttle with the trigger,
	# push it with flicks of the left stick.
	Game.state().set_flag("cockpit_briefed")
	var seat: Node3D = get_first_node_in_group("pilot_seat")
	player.call("sit", seat)
	await _frames(10)
	var before: Vector2 = player.get("_sit_look")
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(10)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	_check((player.get("_sit_look") as Vector2).x < before.x - 0.1, "the right stick looks round the cockpit")
	# Aim at the throttle (as the playtests do), then trigger and stick.
	var panel: Node = seat.call("_panel")
	var cam: Camera3D = player.get("_sit_cam")
	var lim: Vector4 = seat.call("look_limits")
	var best := Vector2.ZERO
	var best_a := INF
	var at: Vector3 = panel.call("lever_point", 0)
	var y := -lim.x
	while y <= lim.y:
		var p := -lim.z
		while p <= lim.w:
			player.set("_sit_look", Vector2(y, p))
			player.call("_aim_sit_cam")
			var a := (-cam.global_basis.z).angle_to(at - cam.global_position)
			if a < best_a:
				best_a = a
				best = Vector2(y, p)
			p += 0.02
		y += 0.02
	player.set("_sit_look", best)
	player.call("_aim_sit_cam")
	await _frames(5)
	_check(seat.get("_looking") == "throttle", "looking at the throttle")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _frames(3)
	_check(seat.get("_grip") == true, "the right trigger takes hold of the throttle")
	var view: Vector2 = player.get("_sit_look")
	var high := 0.0
	for i in 8:
		await _axis(JOY_AXIS_LEFT_Y, -1.0)
		await _axis(JOY_AXIS_LEFT_Y, 0.0)
		high = maxf(high, float(seat.get("_throttle")))
		if seat.get("_busy"):
			break
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(5)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check(high > 0.2, "flicks of the left stick push the throttle up (reached %.2f)" % high)
	_check((player.get("_sit_look") as Vector2).distance_to(view) < 0.01, "while it's held the view stays put")
	print("FAILS: %d" % fails)
	quit(1 if fails else 0)
