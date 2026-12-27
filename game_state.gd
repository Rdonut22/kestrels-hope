extends Node

## Story flags and the player's inventory, kept across scenes (autoload),
## and the save game: one slot in user://savegame.json holding all of this
## plus where Gana is (scene, position, facing, the pilot seat) and the time
## of day. Saved from the pause menu, automatically whenever the story moves
## on (a flag, an item, Meki or the power), and on Quit to Menu; loaded by
## Continue on the title screen.
##
## Named saves (the save/load screen, ui/save_menu/save_screen.gd) are extra
## files in user://saves/, one per save, in the same format plus a name, the
## place (SavePlaces) and the play time. The single autosave above stays the
## game in progress: Continue still loads it, and it's listed as CURRENT.

signal meki_online_changed(online: bool)
signal power_restored_changed(on: bool)
signal flag_set(flag: String)
signal inventory_changed
signal day_changed(day: int)
signal vines_changed
## Discoveries (discoveries/objectives.gd): a Mission or Task was unlocked,
## changed (tracked, untracked, finished) or finished.
signal objective_added(id: String)
signal objective_changed(id: String)
signal objective_completed(id: String)
## A vital changed (vitals), or a timed modifier began or ran out.
signal vitals_changed
## The cooking supplies changed (stores, at_counter).
signal pantry_changed

## Everything that can be carried. Tools aren't used up by repairs.
const ITEMS := {
	"module": {"name": "Control module", "desc": "Drone-sized control board. Looks unused.",
		"shape": "module", "color": Color(0.85, 0.62, 0.22)},
	"fuse": {"name": "Glass fuse", "desc": "Ten amp. Still good.", "shape": "fuse", "color": Color(0.75, 0.85, 0.9)},
	"coil": {"name": "Copper coil", "desc": "A tidy spool of copper winding.", "shape": "coil", "color": Color(0.8, 0.45, 0.2)},
	"tape": {"name": "Duct tape", "desc": "Half a roll. Fixes everything, allegedly.", "shape": "tape", "color": Color(0.6, 0.62, 0.6)},
	"welder": {"name": "Welding torch", "desc": "Pocket arc welder. Half a charge left.", "shape": "torch", "color": Color(0.95, 0.55, 0.15), "tool": true},
	"ratchet": {"name": "Ratchet", "desc": "Half-inch drive, 13 mm socket already on it.", "shape": "wrench", "color": Color(0.66, 0.67, 0.68), "tool": true},
}
## Items that no longer exist, for saves from before (December 2026): what
## each has become, "" for nothing. The module took over Meki's repair from
## the round capacitor.
const OLD_ITEMS := {"cap_round": "module", "cap_square": "", "wrench": ""}

## Meki is the ship's drone and its link to the ship's computer; until he's
## repaired the ship runs on emergency power.
var meki_online := false:
	set(value):
		if value != meki_online:
			meki_online = value
			meki_online_changed.emit(value)
## Backup cell rerouted (Meki's puzzle at the engineering computer): the
## ship's lights, galley, lounge and cockpit switches have power again.
var power_restored := false:
	set(value):
		if value != power_restored:
			power_restored = value
			power_restored_changed.emit(value)
var items: Array[String] = []
## Meki rebuilds Hale's corrupted file in the background once the power is
## back. It sits just short of done until Gana tries to land; then Meki
## finishes it and shows him (see the windshield HUD).
var hale_file := 0.0
const HALE_FILE_CAP := 97.0
const HALE_FILE_RATE := 0.25  # percent per second
## One-off story flags ("seen_tab_nav", "thought_bunk", ...).
var flags := {}
## Days since the crash, counted by the crash site's day-night cycle (1 on
## the day Gana wakes up). Drives the vines reclaiming the wreck.
var day := 1:
	set(value):
		if value != day:
			day = value
			day_changed.emit(value)
## Vine and plant groups cut back from the wreck (world/vine_growth.gd ids).
var cut_vines: Array[String] = []
## Discovered objectives (definitions in discoveries/objectives/), by id:
## {"tracked": bool, "done": bool, "order": int (discovery order)}.
var objectives := {}
## The tracked objective the player chose to emphasise on the HUD ("" =
## automatic). See focused_objective().
var objective_focus := ""
## Where the hover bike was left (world/vehicles/hoverbike.gd save_state),
## from the save file; {} = where the scene puts it.
var hoverbike := {}

## Gana's vitals, 0..100 except temp (°C), shown by ui/vitals/vitals_panel.gd.
## "hunger" is how fed he is (100 = full). Food and drink change them
## (cooking/recipe_def.gd nutrition).
const VITALS := {"health": 100.0, "hunger": 80.0, "hydration": 75.0, "stamina": 100.0, "temp": 36.6}
var vitals := VITALS.duplicate()
## Temporary attribute modifiers from food and drink: each
## {"stat": "move_speed", "mult": 1.1, "left": seconds}. modifier() gives
## a stat's combined multiplier ("move_speed", "strength", "stamina_regen",
## "env_resistance").
var modifiers: Array = []

## Cooking supplies. `stores`: what's in the galley cupboard (meal packs by
## count; coffee and the water tap don't run out). `at_counter`: what Gana
## has brought to the cooking counter: "coffee_grounds" 1 (the tin),
## "water" the jug's fill 0..1, "meal_pack" a count.
const STORES := {"meal_pack": 6}
var stores := STORES.duplicate()
var at_counter := {}

const SAVE_PATH := "user://savegame.json"
## Where named saves go (a test points this somewhere of its own).
var saves_dir := "user://saves"
const SAVE_VERSION := 1
## Scenes you can save in (not the title screen or the intro).
const SAVE_SCENES := ["res://main.tscn", "res://crash_site.tscn"]
## Flags only meant for the next scene load, never saved.
const TRANSIENT_FLAGS := ["wake_after_crash", "crash_cinematic"]

## Seconds played in this game (counted while playing, not paused or on the
## title screen), shown on save cards.
var play_time := 0.0

var _autosave_queued := false
var _loading := false
## Scenes loading in the background (prefetch()), by path; each holds the
## loaded scene once change_scene() has taken it, until the change is done.
var _prefetch := {}


func _ready() -> void:
	# Physics interpolation (project setting) smooths movement between the
	# 60 Hz physics steps on faster screens. Only what the player watches
	# move takes part (player.gd, the hover bike turn it on for themselves);
	# everything else stays as it is, moved where its scripts put it.
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Controller buttons on the menus from the start (ui/gamepad.gd; the
	# player adds the rest when it loads).
	Gamepad.bind_all()
	for sig in [flag_set, inventory_changed, meki_online_changed, power_restored_changed, day_changed, vines_changed, objective_changed]:
		sig.connect(func(_a = null) -> void: _queue_autosave())


## Back to the very start (New Game).
func reset() -> void:
	meki_online = false
	power_restored = false
	items.clear()
	flags.clear()
	hale_file = 0.0
	day = 1
	play_time = 0.0
	cut_vines.clear()
	objectives.clear()
	objective_focus = ""
	hoverbike = {}
	vitals = VITALS.duplicate()
	modifiers.clear()
	stores = STORES.duplicate()
	at_counter = {}
	inventory_changed.emit()
	vitals_changed.emit()
	pantry_changed.emit()


## The opening's first task: Gana makes something to eat.
##
## HOOK (cooking, not built yet): when Gana has prepared and eaten his
## meal, call
##     Game.state().complete_objective(Game.state().EAT_TASK)
## That finishes the task (its badge goes, a "TASK COMPLETE" notification
## shows), unlocks the cockpit door and Meki's repairs (opening_locked),
## and emits objective_completed("make_something_to_eat") for whatever
## comes next to start from.
const EAT_TASK := "make_something_to_eat"


## The opening (ship/opening_cinematic.gd) sets "opening_started"; until
## Gana has checked the emergency beacon in his quarters
## (interactables/desk_display.gd sets "beacon_checked") he can't leave the
## quarters and the cockpit door stays shut.
func opening_locked() -> bool:
	return has_flag("opening_started") and not has_flag("beacon_checked")


# --------------------------------------------------------------- objectives
# Discoveries: Missions and Tasks. Definitions are data (ObjectiveDef in
# discoveries/objectives/); what's been found, tracked and finished lives
# here and is saved.

## Unlock an objective: it appears in Discoveries and the HUD announces it.
## False if it's unknown or already discovered (so a clue found twice
## doesn't add it twice).
func add_objective(id: String) -> bool:
	var def := Objectives.get_def(id)
	if def == null:
		push_error("No objective with id '%s' (discoveries/objectives/)" % id)
		return false
	if objectives.has(id):
		return false
	objectives[id] = {"tracked": def.required or def.track_on_discovery, "done": false, "order": objectives.size()}
	objective_added.emit(id)
	objective_changed.emit(id)
	return true


## Finish an objective (discovering it first if need be). Required ones
## release their gate (see opening_locked).
func complete_objective(id: String) -> bool:
	if not objectives.has(id) and not add_objective(id):
		return false
	var o: Dictionary = objectives[id]
	if o["done"]:
		return false
	o["done"] = true
	o["tracked"] = false
	if objective_focus == id:
		objective_focus = ""
	objective_completed.emit(id)
	objective_changed.emit(id)
	return true


func has_objective(id: String) -> bool:
	return objectives.has(id)


func objective_done(id: String) -> bool:
	return objectives.has(id) and objectives[id]["done"]


func objective_active(id: String) -> bool:
	return objectives.has(id) and not objectives[id]["done"]


## Tracked: shown on the HUD and the compass. Required objectives always
## are while they're active.
func objective_tracked(id: String) -> bool:
	if not objective_active(id):
		return false
	var def := Objectives.get_def(id)
	return (def != null and def.required) or objectives[id]["tracked"]


## Only active, optional objectives can be untracked.
func can_untrack(id: String) -> bool:
	var def := Objectives.get_def(id)
	return objective_active(id) and def != null and not def.required


## Track or untrack an objective; false when that isn't allowed (required,
## finished or unknown).
func set_objective_tracked(id: String, on: bool) -> bool:
	if not objective_active(id) or (not on and not can_untrack(id)):
		return false
	if objectives[id]["tracked"] == on:
		return true
	objectives[id]["tracked"] = on
	if not on and objective_focus == id:
		objective_focus = ""
	objective_changed.emit(id)
	return true


## Choose which tracked objective the HUD emphasises.
func set_objective_focus(id: String) -> bool:
	if not objective_tracked(id):
		return false
	objective_focus = id
	objective_changed.emit(id)
	return true


## Active objectives in discovery order, optionally only one category.
func objective_ids(category := "", include_done := false) -> Array[String]:
	var ids: Array[String] = []
	for id: String in objectives:
		var def := Objectives.get_def(id)
		if def == null or (category != "" and def.category != category):
			continue
		if include_done or not objectives[id]["done"]:
			ids.append(id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var da: bool = objectives[a]["done"]
		var db: bool = objectives[b]["done"]
		if da != db:
			return db  # finished ones last
		return int(objectives[a]["order"]) < int(objectives[b]["order"]))
	return ids


func tracked_objectives() -> Array[String]:
	return objective_ids().filter(func(id: String) -> bool: return objective_tracked(id))


## The one objective the HUD emphasises: a required progression objective
## that takes precedence, else the player's choice, else the most recently
## discovered tracked one. "" when nothing is tracked.
func focused_objective() -> String:
	var tracked := tracked_objectives()
	for id in tracked:
		var def := Objectives.get_def(id)
		if def.required and def.takes_precedence:
			return id
	if objective_focus in tracked:
		return objective_focus
	return tracked[-1] if not tracked.is_empty() else ""


func has_flag(flag: String) -> bool:
	return flags.get(flag, false)


func set_flag(flag: String) -> void:
	if not has_flag(flag):
		flags[flag] = true
		flag_set.emit(flag)


func add_item(id: String) -> void:
	items.append(id)
	inventory_changed.emit()


func has_item(id: String) -> bool:
	return id in items


func remove_item(id: String) -> void:
	items.erase(id)
	inventory_changed.emit()


func item(id: String) -> Dictionary:
	return ITEMS.get(id, {})


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## The scene the saved game is in ("" with no usable save).
func saved_scene() -> String:
	return String(_read_save().get("scene", ""))


## Models and pictures a scene's scripts load as it starts, one after another
## (seconds, on top of the scene itself): loaded in the background with it.
## Only speed depends on this list; what's missing from it still loads.
const SHIP_EXTRAS: Array[String] = [
	"res://ship/models/wall_light/wall_light.glb", "res://ship/models/wall_light/wall_light_glow.png",
	"res://ship/models/ceiling_panel/ceiling_panel.glb", "res://ui/minimap/minimap_map.png",
]
const SITE_EXTRAS: Array[String] = [
	"res://world/vehicles/hoverbike/hoverbike.glb",
	"res://world/vehicles/hoverbike/parts/steering_console.glb",
	"res://world/vehicles/hoverbike/parts/switch_panel.glb",
	"res://world/vehicles/hoverbike/parts/brake_lever_grip.glb",
	"res://world/vehicles/hoverbike/parts/throttle_grip.glb",
	"res://world/models/greenhouse/ivy_column_albedo.jpg", "res://world/models/greenhouse/ivy_column_normal.jpg",
	"res://world/models/greenhouse/old_tree_albedo.jpg", "res://world/models/greenhouse/old_tree_normal.jpg",
	"res://world/models/greenhouse/mossy_stump_albedo.jpg", "res://world/models/greenhouse/mossy_stump_normal.jpg",
]


func _extras(path: String) -> Array[String]:
	match path:
		"res://main.tscn":
			return SHIP_EXTRAS
		"res://crash_site.tscn":
			return SHIP_EXTRAS + SITE_EXTRAS
	return []


## Starts loading a scene in the background (the title screen does this for
## where its buttons lead), so change_scene() needn't wait for it.
func prefetch(path: String) -> void:
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	for p: String in [path] + _extras(path):
		if not _prefetch.has(p) and ResourceLoader.exists(p) and ResourceLoader.load_threaded_request(p) == OK:
			_prefetch[p] = null


## Changes to a scene, using its background load if one was started (waiting
## for it to finish if it hasn't yet).
func change_scene(path: String) -> void:
	prefetch(path)
	var held: Array[String] = [path]
	held.append_array(_extras(path))
	for p in held:
		if _prefetch.has(p) and _prefetch[p] == null:
			# Held here so the scene finds it already loaded.
			_prefetch[p] = ResourceLoader.load_threaded_get(p)
	get_tree().change_scene_to_file(path)
	get_tree().create_timer(5.0).timeout.connect(func() -> void:
		for p in held:
			_prefetch.erase(p))


## True when the game can be saved right now: in a playable scene, Gana
## present, no cinematic (the landing) running, and not the title screen's
## crash-site preview.
func can_save() -> bool:
	var tree := get_tree()
	if tree == null or tree.root.has_meta("preview"):
		return false
	var scene := tree.current_scene
	if scene == null or not scene.scene_file_path in SAVE_SCENES or scene.get_node_or_null("Player") == null:
		return false
	# Not mid-cutscene.
	if tree.get_first_node_in_group("cinematic"):
		return false
	var descent := scene.get_node_or_null("Descent")
	return not (descent and descent.get("running"))


## Writes the save file. Returns false if saving isn't possible right now.
func save_game() -> bool:
	if _loading or not can_save():
		return false
	return _write(SAVE_PATH, _save_data())


## Everything a save holds, from the game as it is now (can_save() first).
func _save_data() -> Dictionary:
	var scene := get_tree().current_scene
	var player: Node3D = scene.get_node("Player")
	var pivot: Node3D = player.get_node("CameraPivot")
	var model: Node3D = player.get_node("Model")
	var seat: Node = player.get("_seat")
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"scene": scene.scene_file_path,
		"meki_online": meki_online,
		"power_restored": power_restored,
		"items": Array(items),
		"hale_file": hale_file,
		"day": day,
		"play_time": play_time,
		"place": String(SavePlaces.at(scene.scene_file_path, player.global_position)["id"]),
		"cut_vines": Array(cut_vines),
		"objectives": objectives,
		"objective_focus": objective_focus,
		"vitals": vitals,
		"modifiers": modifiers,
		"stores": stores,
		"at_counter": at_counter,
		"flags": flags.keys().filter(func(f: String) -> bool: return not f in TRANSIENT_FLAGS),
		"player": {
			"position": [player.global_position.x, player.global_position.y, player.global_position.z],
			"yaw": pivot.rotation.y,
			"pitch": pivot.rotation.x,
			"model_yaw": model.rotation.y,
			"pilot_seat": seat != null and seat.is_in_group("pilot_seat"),
			"riding": player.get("_bike") != null,
		},
	}
	var bike := get_tree().get_first_node_in_group("hoverbike")
	if bike and bike.get_tree().current_scene == scene:
		data["hoverbike"] = bike.save_state()
	var clock := get_tree().get_first_node_in_group("day_night")
	if clock:
		data["hour"] = clock.get("hour")
	return data


func _write(path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Couldn't write the save file: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


# ---------------------------------------------------------------- named saves

## Every save to show on the save/load screen, the autosave (CURRENT) first,
## then the named saves, newest first. Each: path, name, place (SavePlaces
## entry), day, saved_at ("YYYY-MM-DD HH:MM:SS"), play_time (s), current.
func list_saves(include_current := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var named: Array[Dictionary] = []
	for f in DirAccess.get_files_at(saves_dir):
		if f.ends_with(".json"):
			var info := _slot_info(saves_dir.path_join(f))
			if not info.is_empty():
				named.append(info)
	named.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["saved_at"]) > String(b["saved_at"]))
	if include_current:
		var cur := _slot_info(SAVE_PATH)
		if not cur.is_empty():
			cur["current"] = true
			out.append(cur)
	out.append_array(named)
	return out


## Saves the game as a new named save. Returns its path ("" if saving isn't
## possible right now).
func save_new() -> String:
	if _loading or not can_save():
		return ""
	DirAccess.make_dir_recursive_absolute(saves_dir)
	var stamp := Time.get_datetime_string_from_system(false, false).replace(":", "").replace("-", "").replace("T", "_")
	var path := saves_dir.path_join("save_%s.json" % stamp)
	var n := 2
	while FileAccess.file_exists(path):
		path = saves_dir.path_join("save_%s_%d.json" % [stamp, n])
		n += 1
	return path if _write(path, _save_data()) else ""


## Saves the game over a named save, keeping its name if it was renamed.
func save_over(path: String) -> bool:
	if _loading or not can_save() or not _is_named(path):
		return false
	var data := _save_data()
	var old := _read_save(path)
	if old.has("name"):
		data["name"] = old["name"]
	return _write(path, data)


## Gives a named save a name of its own ("" goes back to the place's name).
func rename_save(path: String, new_name: String) -> bool:
	var data := _read_save(path)
	if data.is_empty() or not _is_named(path):
		return false
	new_name = new_name.strip_edges().left(32)
	if new_name.is_empty():
		data.erase("name")
	else:
		data["name"] = new_name
	return _write(path, data)


## Deletes a named save (never the autosave).
func delete_save(path: String) -> bool:
	return _is_named(path) and FileAccess.file_exists(path) and DirAccess.remove_absolute(path) == OK


func _is_named(path: String) -> bool:
	return path.get_base_dir() == saves_dir and path.ends_with(".json")


func _slot_info(path: String) -> Dictionary:
	var data := _read_save(path)
	if data.is_empty():
		return {}
	var place: Dictionary = SavePlaces.by_id(String(data.get("place", "")))
	# Saves from before places: aboard or at the wreck was all there was.
	if not data.has("place"):
		var pos: Array = data.get("player", {}).get("position", [0, 0, 0])
		place = SavePlaces.at(String(data.get("scene", "")), Vector3(pos[0], pos[1], pos[2]) if pos.size() == 3 else Vector3.ZERO)
	return {
		"path": path,
		"name": String(data.get("name", place["name"])),
		"place": place,
		"day": int(data.get("day", 1)),
		"saved_at": String(data.get("saved_at", "")),
		"play_time": float(data.get("play_time", 0.0)),
		"current": false,
	}


## When and where the save was made, for the title screen ({} if none).
func save_info() -> Dictionary:
	var data := _read_save()
	if data.is_empty():
		return {}
	return {"saved_at": data.get("saved_at", ""), "outside": data.get("scene", "") == "res://crash_site.tscn"}


## Restores the saved game and loads its scene. Returns false if there's no
## usable save.
func load_game(path := "") -> bool:
	var data := _read_save(path if not path.is_empty() else SAVE_PATH)
	if data.is_empty() or not ResourceLoader.exists(data.get("scene", "")):
		return false
	_loading = true
	reset()
	meki_online = data.get("meki_online", false)
	power_restored = data.get("power_restored", false)
	for saved in data.get("items", []):
		var id: String = OLD_ITEMS.get(String(saved), String(saved))
		if id != "":
			items.append(id)
	hale_file = data.get("hale_file", 0.0)
	day = int(data.get("day", 1))
	play_time = float(data.get("play_time", 0.0))
	for id in data.get("cut_vines", []):
		cut_vines.append(String(id))
	for f in data.get("flags", []):
		flags[String(f)] = true
	var saved_objectives: Variant = data.get("objectives", {})
	if saved_objectives is Dictionary:
		for id: String in saved_objectives:
			var o: Dictionary = saved_objectives[id]
			if Objectives.get_def(id) == null:
				continue  # an objective that no longer exists
			objectives[id] = {"tracked": bool(o.get("tracked", true)), "done": bool(o.get("done", false)), "order": int(o.get("order", objectives.size()))}
	objective_focus = String(data.get("objective_focus", ""))
	var saved_vitals: Variant = data.get("vitals", {})
	if saved_vitals is Dictionary:
		for k: String in saved_vitals:
			vitals[k] = float(saved_vitals[k])
	for m: Variant in data.get("modifiers", []):
		if m is Dictionary:
			modifiers.append({"stat": String(m.get("stat", "")), "mult": float(m.get("mult", 1.0)), "left": float(m.get("left", 0.0))})
	var saved_stores: Variant = data.get("stores", {})
	if saved_stores is Dictionary:
		for k: String in saved_stores:
			stores[k] = float(saved_stores[k])
	var saved_counter: Variant = data.get("at_counter", {})
	if saved_counter is Dictionary:
		for k: String in saved_counter:
			at_counter[k] = float(saved_counter[k])
	vitals_changed.emit()
	pantry_changed.emit()
	var saved_bike: Variant = data.get("hoverbike", {})
	hoverbike = saved_bike if saved_bike is Dictionary else {}
	# Saves from before Discoveries kept the eat task as a flag.
	if flags.has("objective_eat") and not objectives.has(EAT_TASK):
		objectives[EAT_TASK] = {"tracked": true, "done": flags.has("ate_meal"), "order": objectives.size()}
	inventory_changed.emit()
	var spawn: Dictionary = data.get("player", {})
	if data.has("hour"):
		spawn["hour"] = data["hour"]
	get_tree().root.set_meta("load_spawn", spawn)
	change_scene(data["scene"])
	_loading = false
	return true


func _read_save(path := SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int((parsed as Dictionary).get("version", 0)) > SAVE_VERSION:
		return {}
	return parsed


## Saves at the end of the frame, once however many things changed at once.
func _queue_autosave() -> void:
	if _loading or _autosave_queued:
		return
	_autosave_queued = true
	(func() -> void:
		_autosave_queued = false
		save_game()).call_deferred()


func _process(delta: float) -> void:
	_tick_modifiers(delta)
	var tree := get_tree()
	if not tree.paused and tree.current_scene and tree.current_scene.scene_file_path in SAVE_SCENES \
			and not tree.root.has_meta("preview"):
		play_time += delta


# ---------------------------------------------------------------- vitals

## Changes a vital by `amount` (kept 0..100, except temp).
func change_vital(id: String, amount: float) -> void:
	if not vitals.has(id):
		return
	var v: float = vitals[id] + amount
	vitals[id] = v if id == "temp" else clampf(v, 0.0, 100.0)
	vitals_changed.emit()


## Starts a timed modifier (a stat's multiplier for `secs` seconds).
func add_modifier(stat: String, mult: float, secs: float) -> void:
	modifiers.append({"stat": stat, "mult": mult, "left": secs})
	vitals_changed.emit()


## The combined multiplier of a stat's active modifiers (1 = none).
func modifier(stat: String) -> float:
	var m := 1.0
	for e: Dictionary in modifiers:
		if e["stat"] == stat:
			m *= float(e["mult"])
	return m


func _tick_modifiers(delta: float) -> void:
	if modifiers.is_empty() or get_tree().paused:
		return
	var expired := false
	for e: Dictionary in modifiers:
		e["left"] = float(e["left"]) - delta
		expired = expired or float(e["left"]) <= 0.0
	if expired:
		modifiers = modifiers.filter(func(e: Dictionary) -> bool: return float(e["left"]) > 0.0)
		vitals_changed.emit()


## Eating or drinking a finished dish: its nutrition into the vitals, its
## modifiers started, its first-time flag set.
func consume_recipe(r: CookRecipe) -> void:
	for id: String in r.nutrition:
		change_vital(id, float(r.nutrition[id]))
	for stat: String in r.modifiers:
		add_modifier(stat, float(r.modifiers[stat]), r.effect_duration)
	if r.first_time_flag != "" and not has_flag(r.first_time_flag):
		set_flag(r.first_time_flag)


# ---------------------------------------------------------------- pantry

## How much of an ingredient Gana has at the counter (0 = none).
func counter_amount(id: String) -> float:
	return float(at_counter.get(id, 0.0))


func set_counter_amount(id: String, amount: float) -> void:
	if amount <= 0.0 and id != "water":
		at_counter.erase(id)
	else:
		at_counter[id] = amount
	pantry_changed.emit()


func set_store_amount(id: String, amount: float) -> void:
	stores[id] = maxf(amount, 0.0)
	pantry_changed.emit()
