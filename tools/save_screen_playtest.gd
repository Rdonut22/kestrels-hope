extends SceneTree

## The save/load screen (ui/save_menu/save_screen.gd), headless: from the
## pause menu, saves into an empty slot (named after the Kestrel), renames it,
## saves over it, deletes one, and loads one back; checks the place naming
## round the wreck and the play time. Named saves go to a test folder of its
## own (user://test_saves), emptied at the end; the autosave it writes is the
## real one (tools/check.sh backs up and restores it round the suite).
##   godot --headless --path . --script tools/save_screen_playtest.gd

const TEST_DIR := "user://test_saves"

var fails := 0


func _check(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(2)


func _screen() -> SaveScreen:
	for c in root.get_node("PauseMenu").get_children():
		if c is SaveScreen and not c.is_queued_for_deletion():
			return c
	return null


func _clear_test_dir() -> void:
	for f in DirAccess.get_files_at(TEST_DIR):
		DirAccess.remove_absolute(TEST_DIR.path_join(f))


func _run() -> void:
	var gs: Node = Game.state()
	gs.saves_dir = TEST_DIR
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	_clear_test_dir()
	await _frames(120)
	# Places.
	_check(SavePlaces.at("res://main.tscn", Vector3(5, 0, -12))["id"] == "kestrel", "aboard the ship is the Kestrel")
	_check(SavePlaces.at("res://crash_site.tscn", Vector3(30, 0, 25))["id"] == "kestrel", "beside the wreck is the Kestrel")
	_check(SavePlaces.at("res://crash_site.tscn", Vector3(400, 0, 0))["id"] == "uncharted", "far from the wreck isn't")
	_check(SavePlaces.at("res://crash_site.tscn", Vector3(140, 0, -10))["id"] == "great_ring", "by the ring is the Great Ring")
	_check(SavePlaces.at("res://crash_site.tscn", Vector3(450, 0, 20))["id"] == "greenhouse", "in the dome is the Greenhouse")
	_check(ResourceLoader.exists(SavePlaces.by_id("great_ring")["image"]) and ResourceLoader.exists(SavePlaces.by_id("greenhouse")["image"]), "their pictures are there")
	_check(SaveIcons.nice_when("2026-12-14 23:41:05") == PackedStringArray(["Dec 14, 2026", "11:41 PM"]), "date and time read nicely")
	_check(SaveIcons.nice_play(5 * 3600 + 32 * 60) == "5h 32m", "play time reads nicely")
	var t0: float = gs.play_time
	await _frames(30)
	_check(gs.play_time > t0, "play time counts while playing (%.2f s)" % gs.play_time)
	if not gs.can_save():
		# The opening's cinematic may still be running; wait it out.
		await _frames(600)
	_check(gs.can_save(), "can save here")

	# Save screen from the pause menu.
	var pm := root.get_node("PauseMenu")
	paused = true
	pm.get("_root").show()
	pm.call("_open_saves", SaveScreen.Mode.SAVE)
	await _frames(3)
	var s := _screen()
	_check(s != null, "Save Game opens the save screen")
	_check(not (pm.get("_box") as Control).visible, "the pause menu hides behind it")
	var save_width := _panel_width(s)
	_check(s.cards().size() == SaveScreen.SLOTS, "%d slots" % SaveScreen.SLOTS)
	_check(s.cards()[0].is_current(), "the game in progress first")
	_check(String(s.cards()[0].info["name"]) == "The Kestrel" and s.cards()[0].get("_tex") != null, "named after the Kestrel, with its picture")
	var empties := s.cards().filter(func(c: SaveCard) -> bool: return c.is_empty())
	_check(empties.size() == SaveScreen.SLOTS - 1, "the rest are empty slots")
	_check(empties.all(func(c: SaveCard) -> bool: return c.focus_mode != Control.FOCUS_NONE), "empty slots can be picked when saving")
	empties[0].grab_focus()
	await _key(KEY_E)
	_check(s.cards().size() == SaveScreen.SLOTS, "saving into an empty slot keeps %d slots" % SaveScreen.SLOTS)
	var files := DirAccess.get_files_at(TEST_DIR)
	_check(files.size() == 1, "one save file written")
	var first := s.cards()[1]
	_check(s.selected() == first, "the new save is selected")
	_check(String(first.info["name"]) == "The Kestrel" and int(first.info["day"]) == int(gs.day), "it reads The Kestrel, day %d" % gs.day)
	_check(not String(first.info["saved_at"]).is_empty(), "with the date and time")
	var path := String(first.info["path"])

	# Rename.
	await _key(KEY_R)
	var edit: LineEdit = s.get("_rename")
	_check(edit != null, "R opens a name box")
	if edit:
		edit.text = "Before the forest"
		edit.text_submitted.emit(edit.text)
		await _frames(3)
	var named := _find(s, path)
	_check(named != null and String(named.info["name"]) == "Before the forest", "the name sticks")

	# Save over, after asking.
	var before := FileAccess.get_modified_time(ProjectSettings.globalize_path(path))
	gs.day = 7
	named.grab_focus()
	await _key(KEY_E)
	_check(s.get("_dialog") != null, "saving over asks first")
	await _key(KEY_E)
	named = _find(s, path)
	_check(named != null and int(named.info["day"]) == 7, "saving over wrote the new day")
	_check(named != null and String(named.info["name"]) == "Before the forest", "and kept the name")
	_check(FileAccess.get_modified_time(ProjectSettings.globalize_path(path)) >= before, "same file")

	# A second save, then delete it (Esc first keeps it).
	s.cards().filter(func(c: SaveCard) -> bool: return c.is_empty())[0].grab_focus()
	await _key(KEY_E)
	_check(DirAccess.get_files_at(TEST_DIR).size() == 2, "a second save")
	var second := s.selected()
	_check(second != null and String(second.info["path"]) != path, "the second save is selected")
	await _key(KEY_X)
	_check(s.get("_dialog") != null, "X asks before deleting")
	await _key(KEY_ESCAPE)
	_check(s.get("_dialog") == null and DirAccess.get_files_at(TEST_DIR).size() == 2, "Esc keeps it")
	await _key(KEY_X)
	await _key(KEY_E)
	_check(DirAccess.get_files_at(TEST_DIR).size() == 1, "deleted after saying yes")
	_check(_screen() != null, "the screen stays open")
	await _key(KEY_ESCAPE)
	_check(_screen() == null, "Esc closes the save screen")
	_check((pm.get("_box") as Control).visible and paused, "back to the pause menu, still paused")

	# Load.
	pm.call("_open_saves", SaveScreen.Mode.LOAD)
	await _frames(3)
	s = _screen()
	_check(s != null, "Load Game opens the load screen")
	_check(s.cards().size() == SaveScreen.SLOTS, "%d slots when loading too" % SaveScreen.SLOTS)
	_check(s.cards()[0].is_current() and not s.cards()[1].is_empty(), "the game in progress, then the named save")
	var load_empties := s.cards().filter(func(c: SaveCard) -> bool: return c.is_empty())
	_check(load_empties.size() == SaveScreen.SLOTS - 2, "then empty slots")
	_check(load_empties.all(func(c: SaveCard) -> bool: return c.focus_mode == Control.FOCUS_NONE), "empty slots can't be picked when loading")
	_check(is_equal_approx(_panel_width(s), save_width), "the panel is the same width as when saving (%d, %d)" % [_panel_width(s), save_width])
	gs.day = 2
	_find(s, path).grab_focus()
	await _key(KEY_X)
	_check(s.get("_dialog") != null, "named saves can be deleted from here too (asks)")
	await _key(KEY_ESCAPE)
	s.cards()[0].grab_focus()
	await _key(KEY_X)
	_check(s.get("_dialog") == null, "the game in progress can't be deleted")
	_find(s, path).grab_focus()
	await _key(KEY_E)
	_check(s.get("_dialog") != null, "loading over a game in progress asks first")
	await _key(KEY_E)
	await _frames(90)
	_check(not paused, "loading unpauses")
	_check(gs.day == 7, "the named save loaded (day %d)" % gs.day)
	_check(current_scene != null and current_scene.scene_file_path == "res://main.tscn", "back in the ship")

	_clear_test_dir()
	DirAccess.remove_absolute(TEST_DIR)
	print("FAILS: %d" % fails)
	quit(1 if fails else 0)


func _panel_width(s: SaveScreen) -> float:
	return ((s.get("_root") as Control).get_child(1) as Control).size.x


func _find(s: SaveScreen, path: String) -> SaveCard:
	for c in s.cards():
		if c.info.get("path", "") == path:
			return c
	return null
