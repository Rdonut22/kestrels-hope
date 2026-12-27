extends SceneTree

## Wrist terminal UI (ui/wrist_ui): Tab opens it on the G-07 model, the
## tabs by keys and mouse, the inventory, Back/Home, reopening the
## last section, unread markers, and the player frozen while it's open.
## Saves screenshots.
##   godot --path . -s tools/wrist_ui_playtest.gd [-- <out_dir>]

var fails := 0
var out := "user://wrist_ui_shots"
var hud: Node
var view: WristTerminalView


func _check(c: bool, w: String) -> void:
	print(("PASS " if c else "FAIL ") + w)
	if not c:
		fails += 1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _key(k: Key) -> void:
	var opening := k == KEY_TAB and view != null and not view.visible
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _wait(2)
	if opening:
		# Gana raises his arm first; the screen opens after.
		await create_timer(WristTerminalView.RAISE_SECS + 0.3).timeout
		await _wait(2)


## Click at a point in the view's coordinates (converted to window pixels:
## the game's canvas is scaled to the window).
func _click(local: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var at := view.get_global_transform_with_canvas() * local
	at = root.get_final_transform() * at
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	await _wait(2)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.position = at
		ev.global_position = at
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _wait(2)


func _shot(name: String) -> void:
	await _wait(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + name + ".png")


func _run() -> void:
	await _wait(30)
	hud = current_scene.get_node("HUD")
	view = hud.get_node_or_null("WristTerminalView") as WristTerminalView
	_check(view != null, "wrist terminal is part of the HUD")
	if view == null:
		print("FAILS: ", fails)
		quit()
		return
	_check(not view.visible, "closed at the start")
	var player: Node = current_scene.get_node("Player")

	await _key(KEY_TAB)
	_check(view.visible, "Tab opens the terminal (after Gana raises his arm)")
	var model = current_scene.get_node("Player").mesh
	_check(model._raise != null and model._raise.amount > 0.5, "Gana's arm is raised")
	_check(hud.is_busy(), "the player is frozen while it's open")
	_check(view.ui.section == -1 and view.ui.selected == 0, "opens on the tabs with MAP chosen")
	_check(view.terminal.get_display().material_override != null, "the UI is on the G-07 model's display")
	await _shot("01_tabs")

	# Tabs.
	var knob := view.terminal.knob_angle
	await _key(KEY_RIGHT)
	_check(view.ui.selected == 1, "Right goes to DISCOVERIES")
	_check(view.terminal.knob_angle != knob, "the knob turns with the selection")
	await _key(KEY_DOWN)
	_check(view.ui.selected == 1 and view.ui.section == -1, "Down doesn't open the Discoveries panel")
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	_check(view.ui.selected == 0, "the tabs stop at the first one")
	var pos: Vector3 = player.global_position
	for i in 3:
		await _key(KEY_D)
	_check(view.ui.selected == 3 and view.ui.section == -1, "D (WASD) goes along to INVENTORY")
	_check(player.global_position.distance_to(pos) < 0.01, "movement keys don't move Gana while it's open")

	# Inventory: what Gana really carries.
	var gs: Node = Game.state()
	var kept: Array = gs.items.duplicate()
	gs.items.clear()
	_check(view.ui.carried().is_empty(), "nothing carried: the inventory is empty")
	await _shot("02_inventory_empty")
	for id in ["fuse", "ratchet", "fuse", "tape"]:
		gs.items.append(id)
	_check(view.ui.carried() == [["fuse", 2], ["ratchet", 1], ["tape", 1]], "items are listed once each, with how many")
	await _key(KEY_DOWN)
	_check(view.ui.section == 3 and view.ui.item_index == 0, "Down goes into the inventory, on its first item")
	await _key(KEY_S)
	_check(view.ui.item_index == 1, "S selects the next item")
	await _shot("03_inventory")
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	_check(view.ui.item_index == 2, "the selection stops at the last item")
	await _key(KEY_E)
	await _key(KEY_X)
	_check(gs.items.size() == 4, "Equip and Drop don't lose anything")
	for i in 3:
		await _key(KEY_W)
	_check(view.ui.section == -1 and view.ui.selected == 3, "Up from the first item goes back to the tabs")

	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	_check(view.ui.section == 4, "Enter opens ARM SYSTEMS")
	await _shot("04_section")
	await _key(KEY_ESCAPE)
	_check(view.ui.section == -1 and view.visible, "Esc goes back to the tabs")
	_check(not get_root().get_tree().paused, "Esc doesn't open the pause menu")
	await _key(KEY_E)
	_check(view.ui.section == 4, "E opens the chosen tab")
	await _key(KEY_H)
	_check(view.ui.section == -1, "H goes back to the tabs")
	await _key(KEY_ESCAPE)
	_check(not view.visible and not hud.is_busy(), "Esc on the tabs closes it")

	# Reopens the last-used section.
	await _key(KEY_TAB)
	await _key(KEY_ENTER)  # ARM SYSTEMS (still chosen)
	await _key(KEY_TAB)
	_check(not view.visible, "Tab closes it from a section")
	await _key(KEY_TAB)
	_check(view.visible and view.ui.section == 4, "reopens on the last-used section")
	await _key(KEY_H)

	# Mouse on the 3D screen.
	var tab := view.ui._tile_rect(1).get_center()
	var at := view.control_point(tab)
	var back: Variant = view.screen_point(at)
	_check(back != null and (back as Vector2).distance_to(tab) < 4.0, "mouse maps onto the screen (%s -> %s)" % [tab, back])
	await _click(view.control_point(view.ui._tile_rect(2).get_center()))
	_check(view.ui.section == 2, "clicking a tab opens it (COMMS)")
	await _click(view.control_point(view.ui._tile_rect(3).get_center()))
	_check(view.ui.section == 3, "clicking another goes straight to it (INVENTORY)")
	await _click(view.control_point(view.ui._row_rect(1).get_center()))
	_check(view.ui.item_index == 1, "clicking an item selects it")
	gs.items.assign(kept)
	# DISCOVERIES opens its own panel (ui/discoveries); Esc comes back.
	await _click(at)
	_check(view.ui.section == 1 and view.discoveries_open(), "clicking DISCOVERIES opens the Discoveries panel")
	await _key(KEY_BACKSPACE)
	_check(view.ui.section == -1 and not view.discoveries_open(), "Backspace returns from Discoveries to the tabs")
	await _click(view.control_point(view.ui._tile_rect(5).get_center()), MOUSE_BUTTON_RIGHT)
	_check(not view.visible, "right-click on the tabs closes it")

	# Unread markers.
	await _key(KEY_TAB)
	view.set_unread("comms")
	_check(view.ui.is_unread("comms"), "a section can be marked unread")
	await _shot("05_unread")
	view.ui.open_section(2)
	_check(not view.ui.is_unread("comms"), "opening it clears the marker")
	view.ui.home()
	await _key(KEY_TAB)
	print("FAILS: ", fails)
	quit()
