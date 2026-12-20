extends CanvasLayer

var _entries: Array = []
var _message_tween: Tween
var _sleeping := false
var _reader: Control
var _overlays: Array[Control] = []  # full-screen panels that pause the player
var _thoughts: Control
var _dialogue: DialogueBox
var _wrist: Control

@onready var prompt_label: Label = %PromptLabel
@onready var message_label: Label = %MessageLabel
@onready var held_label: Label = %HeldLabel
@onready var fade: ColorRect = %Fade
@onready var screen: Control = %Screen
@onready var screen_title: Label = %ScreenTitle
@onready var entry_list: ItemList = %EntryList
@onready var entry_body: RichTextLabel = %EntryBody


func _enter_tree() -> void:
	add_to_group("hud")


func _ready() -> void:
	# The music dips and muffles under dialogue, terminals and the like.
	add_to_group("music_duckers")
	screen.hide()
	set_prompt("")
	set_held("")
	message_label.modulate.a = 0.0
	fade.color.a = 0.0
	entry_list.item_selected.connect(_on_entry_selected)
	%CloseButton.pressed.connect(close_screen)
	# (Gana's and Meki's lines all go through the green dialogue box now,
	# dialogue(): the old bottom-left thought box, ui/thought_box.gd, is
	# no longer used, the user's call, December 2026.)
	# Navigation compass at the top (ui/nav_compass), under the fade.
	var compass: Control = (load("res://ui/nav_compass/nav_compass.gd") as GDScript).new()
	add_child(compass)
	move_child(compass, fade.get_index())
	# Vitals in the top-left corner (ui/vitals), under the fade.
	var vitals: Control = (load("res://ui/vitals/vitals_panel.gd") as GDScript).new()
	add_child(vitals)
	move_child(vitals, fade.get_index())
	# Its numbers are Gana's vitals (game_state.gd), which food changes.
	_vitals = vitals
	Game.state().vitals_changed.connect(_show_vitals)
	_show_vitals()
	# Gana's wrist computer (Tab), ui/wrist_ui; its Discoveries section is
	# ui/discoveries.
	_wrist = (load("res://ui/wrist_ui/wrist_terminal_view.gd") as GDScript).new()
	add_overlay(_wrist)
	# Objective notifications and the badge (top right), ui/discoveries.
	# Above the wrist terminal, so the badge stays with Discoveries.
	var objective: Control = (load("res://ui/discoveries/objective_hud.gd") as GDScript).new()
	add_child(objective)
	move_child(objective, _wrist.get_index() + 1)
	# The minimap (M), upper right under the objective badge, ui/minimap;
	# under the fade, like the compass.
	var minimap: Control = (load("res://ui/minimap/minimap.gd") as GDScript).new()
	add_child(minimap)
	move_child(minimap, fade.get_index())


## The vitals panel (ui/vitals), showing Gana's vitals (a method, not a
## lambda: the connection to the game state goes when the HUD does).
var _vitals: Control


func _show_vitals() -> void:
	if not is_instance_valid(_vitals):
		return
	for id in ["health", "hunger", "hydration", "temp"]:
		_vitals.call("set_value", id, float(Game.state().vitals.get(id, 0.0)))


func _input(event: InputEvent) -> void:
	# F11, or Alt/Option+Enter, toggles fullscreen.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			get_viewport().set_input_as_handled()
			return
	if screen.visible and event.is_action_pressed("ui_cancel"):
		close_screen()
		get_viewport().set_input_as_handled()


## True while a menu, a book or the sleep fade is up, so the player can't move.
## For AudioManager: duck the music while the player is busy in a screen.
func wants_music_ducked() -> bool:
	return is_busy()


func is_busy() -> bool:
	for o in _overlays:
		if is_instance_valid(o) and (o.visible or (o.has_method("is_raising") and o.is_raising())):
			return true
	if _dialogue and _dialogue.is_open():
		return true
	return screen.visible or _sleeping or (_reader != null and _reader.visible)


## True when the gameplay HUD (vitals, compass, objective badge) should be
## out of the way: whenever the player is busy, except in Discoveries,
## which sits under the HUD like the approved mockup.
func hides_chrome() -> bool:
	if not is_busy():
		return false
	return not (_wrist and _wrist.visible and _wrist.discoveries_open())


## The game's dialogue box (ui/dialogue): lines the player reads and
## advances. The player can't move while it's open.
func dialogue() -> DialogueBox:
	if _dialogue == null:
		_dialogue = (load("res://ui/dialogue/dialogue_box.tscn") as PackedScene).instantiate()
		add_child(_dialogue)
		move_child(_dialogue, fade.get_index())
	return _dialogue


## Add a full-screen panel; the player is frozen while it's visible.
func add_overlay(panel: Control) -> void:
	_overlays.append(panel)
	add_child(panel)


## Gana (or Meki) thinking out loud. Lines are Strings (Gana) or
## [who, text]. With a `once` key the lines only ever play the first time.
## Await the result to wait until they've all been shown.
func think(lines: Array, once := "", interrupt := false, keep := false) -> void:
	# Only the opening in Gana's quarters speaks for now (the user's call):
	# every other thought or line is held back unless it's marked `keep`.
	# Set THOUGHTS true to bring them all back.
	if not THOUGHTS and not keep:
		return
	if once != "":
		if Game.state().has_flag(once):
			return
		Game.state().set_flag(once)
	# Shown in the green dialogue box (dialogue()), one after another;
	# `interrupt` drops whatever was still to come.
	if interrupt:
		_think_gen += 1
		if _thinking and _dialogue and _dialogue.is_open():
			_dialogue.close()
			# Let the line being waited on go (its think() then stops).
			_dialogue.dismissed.emit()
	var gen := _think_gen
	while _thinking or (_dialogue and _dialogue.is_open()):
		await get_tree().process_frame
		if gen != _think_gen:
			return
	_thinking = true
	for line in lines:
		if gen != _think_gen:
			break
		var who := "ganna"
		var text := str(line)
		if line is Array:
			who = SPEAKER_IDS.get(String(line[0]).to_upper(), String(line[0]).to_lower())
			text = str(line[1])
		await dialogue().show_line(who, text, {"hold": 0.5})
	_thinking = false


## think()'s speakers, as the dialogue box knows them (dialogue_speakers.gd).
const SPEAKER_IDS := {"GANA": "ganna", "MEKI": "meki", "KESTREL": "ship_computer"}
var _thinking := false
var _think_gen := 0


## Gana's and Meki's lines outside the quarters' opening (see think).
const THOUGHTS := false


func is_thinking() -> bool:
	return _thinking


## Show the lounge bookshelf; `on_take` gets the id of the book picked.
func open_shelf(on_take: Callable) -> void:
	var reader := _book_reader()
	for c in reader.book_taken.get_connections():
		reader.book_taken.disconnect(c.callable)
	reader.book_taken.connect(on_take, CONNECT_ONE_SHOT)
	reader.open_shelf()


func open_book(id: String) -> void:
	_book_reader().open_book(id)


func _book_reader() -> Control:
	if not _reader:
		_reader = (load("res://ui/book_reader.gd") as GDScript).new()
		add_child(_reader)
	return _reader


## The prompt text is kept (tests read it) but not shown: the targeted
## object shows a glowing outline and a small [E] instead (interactable.gd).
func set_prompt(text: String) -> void:
	prompt_label.text = text
	prompt_label.visible = false


func set_held(text: String) -> void:
	held_label.text = text


func show_message(text: String, duration := 3.0) -> void:
	message_label.text = text
	if _message_tween:
		_message_tween.kill()
	message_label.modulate.a = 1.0
	_message_tween = create_tween()
	_message_tween.tween_interval(duration)
	_message_tween.tween_property(message_label, "modulate:a", 0.0, 0.6)


## entries: Array of {"title": String, "body": String (BBCode)}
func open_screen(title: String, entries: Array) -> void:
	_entries = entries
	screen_title.text = title
	entry_list.clear()
	for entry in entries:
		entry_list.add_item(entry.title)
	screen.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not entries.is_empty():
		entry_list.select(0)
		_on_entry_selected(0)
	entry_list.grab_focus()


func close_screen() -> void:
	screen.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func fade_through_black(message: String) -> void:
	_sleeping = true
	var tween := create_tween()
	tween.tween_property(fade, "color:a", 1.0, 1.0)
	tween.tween_callback(show_message.bind(message, 3.0))
	tween.tween_interval(3.0)
	tween.tween_property(fade, "color:a", 0.0, 1.5)
	await tween.finished
	_sleeping = false


func _on_entry_selected(index: int) -> void:
	entry_body.text = _entries[index].body
