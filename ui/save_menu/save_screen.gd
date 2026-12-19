class_name SaveScreen
extends CanvasLayer

## The save/load screen: an amber terminal panel with a scrolling column of
## save cards (ui/save_menu/save_card.gd), each showing the place it was saved
## in (SavePlaces), the day, the date and time, and the time played.
##
##   SaveScreen.open(parent, SaveScreen.Mode.LOAD)  # or Mode.SAVE
##
## Both ways it lists the game in progress (the autosave, CURRENT) first,
## then the named saves, newest first, then empty translucent slots to make
## SLOTS in all (always at least one empty slot when saving). Save: pick an
## empty slot to make a new save, or a save to save over. Load: pick a save;
## the empty slots can't be picked. Emits load_chosen(path) for the opener to load
## (the opener knows how to leave its own screen), and closed when it shuts.
##
## Keys: arrows to move, E or Enter to load / save, R rename, X delete, Esc
## back; a controller: d-pad or left stick, south, north, west, east. Mouse:
## click to select, double-click or the hints along the bottom.

signal closed
signal load_chosen(path: String)

enum Mode { LOAD, SAVE }

const FONT_TEXT := "res://ui/fonts/barlow-condensed-latin-500-normal.woff2"
const FONT_BOLD := "res://ui/fonts/barlow-condensed-latin-600-normal.woff2"
const FONT_THIN := "res://ui/fonts/barlow-condensed-latin-400-normal.woff2"
const PANEL_BG := Color(0.09, 0.04, 0.008, 0.94)
const AMBER := SaveCard.AMBER
const AMBER_HI := SaveCard.AMBER_HI
const TEXT_HI := SaveCard.TEXT_HI
## How many slots the list shows (more when there are more saves).
const SLOTS := 6

var mode := Mode.LOAD
## Ask before loading (from the pause menu, where the game in progress
## would be left).
var confirm_load := false
## Docked beside another panel (the title menu, ui/title_menu/title_menu.gd):
## returns the rect to fill, and the screen is drawn without its dimming or
## its own heading. Empty: centred, as everywhere else.
var dock := Callable()

## Scale: 1 for a 600-pixel-tall panel.
var k := 1.0
var _font: Font
var _bold: Font
var _wide: FontVariation
var _root: Control
var _scroll: ScrollContainer
var _list: VBoxContainer
var _rail: ScrollRail
var _status: Label
var _hints := {}
var _cards: Array[SaveCard] = []
var _dialog: Control
var _dialog_yes := Callable()
var _rename: LineEdit
var _renaming: SaveCard
var _pad := false


static func open(parent: Node, screen_mode: Mode, ask_before_loading := false) -> SaveScreen:
	var s := SaveScreen.new()
	s.mode = screen_mode
	s.confirm_load = ask_before_loading
	parent.add_child(s)
	return s


func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = load(FONT_TEXT)
	_bold = load(FONT_BOLD)
	_wide = FontVariation.new()
	_wide.base_font = load(FONT_THIN)
	_wide.set_spacing(TextServer.SPACING_GLYPH, 5)
	_pad = Gamepad.using_pad
	_build()
	_refresh()
	get_viewport().size_changed.connect(_rebuild)


func close() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()


## The selected card (null if none).
func selected() -> SaveCard:
	var c := get_viewport().gui_get_focus_owner() as SaveCard
	return c if c != null and _cards.has(c) else null


## The cards, top to bottom.
func cards() -> Array[SaveCard]:
	return _cards


# ---------------------------------------------------------------- actions

## Load, save, or save over the selected card.
func choose(card: SaveCard = null) -> void:
	card = card if card else selected()
	if card == null:
		return
	var path := String(card.info.get("path", ""))
	var nm := String(card.info["name"])
	if card.is_empty():
		if mode == Mode.SAVE:
			_save_new()
		return
	if mode == Mode.SAVE:
		if card.is_current():
			_ask("Save the game in progress?", "Save", func() -> void:
				if Game.state().save_game():
					_refresh(path)
					_flash("Saved")
				else:
					_flash("Can't save right now"))
		else:
			_ask("Save over \"%s\"?" % nm, "Save over", func() -> void: _save_over(path))
	elif confirm_load:
		_ask("Load \"%s\"?\nAnything since your last save will be lost." % nm, "Load", func() -> void: load_chosen.emit(path))
	else:
		load_chosen.emit(path)


func rename_selected() -> void:
	var card := selected()
	if card == null or not _is_named(card):
		return
	_renaming = card
	card.hide_name = true
	card.queue_redraw()
	_rename = LineEdit.new()
	var r := card.name_rect()
	_rename.position = r.position - Vector2(4, 2) * k
	_rename.size = r.size + Vector2(8, 4) * k
	_rename.text = String(card.info["name"])
	_rename.max_length = 32
	_rename.add_theme_font_override("font", _bold)
	_rename.add_theme_font_size_override("font_size", int(20 * k))
	_rename.add_theme_color_override("font_color", TEXT_HI)
	_rename.add_theme_color_override("caret_color", AMBER_HI)
	_rename.add_theme_color_override("selection_color", Color(AMBER, 0.4))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.08, 0.035, 0.005)
	box.border_color = AMBER_HI
	box.set_border_width_all(maxi(1, int(1.5 * k)))
	box.content_margin_left = 4 * k
	_rename.add_theme_stylebox_override("normal", box)
	_rename.add_theme_stylebox_override("focus", box)
	card.add_child(_rename)
	_rename.text_submitted.connect(func(_t: String) -> void: _end_rename(true))
	_rename.focus_exited.connect(func() -> void: _end_rename(false))
	_rename.grab_focus()
	_rename.select_all()
	_update_hints()


func delete_selected() -> void:
	var card := selected()
	if card == null or not _is_named(card):
		return
	var path := String(card.info["path"])
	var i := _cards.find(card)
	_ask("Delete \"%s\"?\nThis can't be undone." % card.info["name"], "Delete", func() -> void:
		Game.state().delete_save(path)
		_refresh("", i))


func _save_new() -> void:
	var path: String = Game.state().save_new()
	if path.is_empty():
		_flash("Can't save right now")
		return
	# The game in progress (Continue) keeps up with it too.
	Game.state().save_game()
	_refresh(path)
	_flash("Saved")


func _save_over(path: String) -> void:
	if Game.state().save_over(path):
		Game.state().save_game()
		_refresh(path)
		_flash("Saved")
	else:
		_flash("Can't save right now")


func _end_rename(keep: bool) -> void:
	if _renaming == null:
		return
	var card := _renaming
	var path := String(card.info["path"])
	var text := _rename.text
	_renaming = null
	_rename.queue_free()
	_rename = null
	card.hide_name = false
	if keep:
		Game.state().rename_save(path, text)
		_refresh(path)
	else:
		card.queue_redraw()
		card.grab_focus()
	_update_hints()


func _is_named(card: SaveCard) -> bool:
	return not card.is_empty() and not card.is_current()


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	Gamepad.note(event)
	if Gamepad.using_pad != _pad:
		_pad = Gamepad.using_pad
		_update_hints()
	if _renaming:
		# The text box takes the typing; Esc puts the old name back.
		if _back(event):
			_end_rename(false)
			_eat()
		return
	if _dialog:
		if _yes(event):
			var then := _dialog_yes
			_close_dialog()
			then.call()
		elif _back(event):
			_close_dialog()
		_eat()
		return
	if _back(event):
		close()
	elif _yes(event):
		choose()
	elif _pressed(event, [KEY_R], JOY_BUTTON_Y):
		rename_selected()
	elif _pressed(event, [KEY_X, KEY_DELETE], JOY_BUTTON_X):
		delete_selected()
	elif event.is_action("ui_up") or event.is_action("ui_down"):
		return  # moves the selection (focus)
	_eat()


func _eat() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _yes(event: InputEvent) -> bool:
	return _pressed(event, [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE], JOY_BUTTON_A)


func _back(event: InputEvent) -> bool:
	return _pressed(event, [KEY_ESCAPE], JOY_BUTTON_B)


func _pressed(event: InputEvent, keys: Array, button: int) -> bool:
	var key := event as InputEventKey
	if key:
		return key.pressed and not key.echo and key.keycode in keys
	var b := event as InputEventJoypadButton
	return b != null and b.pressed and b.button_index == button


# ---------------------------------------------------------------- list

## Remakes the cards and selects the one for `select_path` (or the card at
## `index`, or the first).
func _refresh(select_path := "", index := 0) -> void:
	for c in _list.get_children():
		c.queue_free()
		_list.remove_child(c)
	_cards.clear()
	var saves: Array[Dictionary] = Game.state().list_saves(true)
	var used := saves.size()
	var slots := maxi(SLOTS, used + (1 if mode == Mode.SAVE else 0))
	for i in slots - used:
		saves.append({"empty": true, "selectable": mode == Mode.SAVE, "name": "Empty Slot",
				"place": SavePlaces.ELSEWHERE, "day": 0, "saved_at": "", "play_time": 0.0})
	for s in saves:
		var card := SaveCard.new()
		card.setup(s, k, _font, _bold)
		card.chosen.connect(choose)
		card.focus_entered.connect(_update_hints)
		_list.add_child(card)
		_cards.append(card)
	# The cards that can be selected; the selection stays among them (up
	# from the top or down from the bottom stays put; Tab goes round).
	var nav: Array[SaveCard] = _cards.filter(func(c: SaveCard) -> bool: return c.focus_mode != Control.FOCUS_NONE)
	for i in nav.size():
		var c := nav[i]
		var me := c.get_path()
		c.focus_neighbor_left = me
		c.focus_neighbor_right = me
		c.focus_neighbor_top = me if i == 0 else nav[i - 1].get_path()
		c.focus_neighbor_bottom = me if i == nav.size() - 1 else nav[i + 1].get_path()
		c.focus_previous = nav[(i - 1 + nav.size()) % nav.size()].get_path()
		c.focus_next = nav[(i + 1) % nav.size()].get_path()
	var pick: SaveCard = null
	for c in nav:
		if not select_path.is_empty() and c.info.get("path", "") == select_path:
			pick = c
	if pick == null and not nav.is_empty():
		pick = nav[clampi(index, 0, nav.size() - 1)]
	if pick:
		pick.grab_focus()
		(func() -> void:
			if is_instance_valid(pick):
				_scroll.ensure_control_visible(pick)).call_deferred()
	_update_hints()
	_rail.queue_redraw()


func _update_hints() -> void:
	if _hints.is_empty():
		return
	var card := selected()
	var named := card != null and _is_named(card)
	var primary := "Load Save"
	if mode == Mode.SAVE:
		primary = "Save" if card == null or card.is_empty() or card.is_current() else "Save Over"
	var can: bool = card != null and (mode == Mode.LOAD or Game.state().can_save())
	_set_hint("choose", "E", JOY_BUTTON_A, primary, can)
	_set_hint("rename", "R", JOY_BUTTON_Y, "Rename", named)
	_set_hint("delete", "X", JOY_BUTTON_X, "Delete", named)
	_set_hint("back", "Esc", JOY_BUTTON_B, "Back", true)


func _set_hint(id: String, key: String, button: int, text: String, enabled: bool) -> void:
	var h: Hint = _hints[id]
	h.key_label.text = Gamepad.button_name(button) if _pad else key
	h.text_label.text = text
	h.set_enabled(enabled)


func _flash(text: String) -> void:
	_status.text = text
	_status.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(_status, "modulate:a", 0.0, 0.6)


# ---------------------------------------------------------------- dialog

func _ask(question: String, yes_text: String, yes: Callable) -> void:
	_close_dialog()
	_dialog_yes = yes
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.01, 0.0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(shade)
	_dialog = shade
	var box := PanelContainer.new()
	var style := ChamferStyle.new(PANEL_BG, AMBER_HI, 2 * k, Vector4(14, 0, 14, 0) * k, 5 * k)
	style.content_margin_left = 30 * k
	style.content_margin_right = 30 * k
	style.content_margin_top = 22 * k
	style.content_margin_bottom = 20 * k
	box.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(18 * k))
	box.add_child(col)
	var q := _label(question, _bold, 22, TEXT_HI)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(q)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(34 * k))
	col.add_child(row)
	var y := _hint(func() -> void:
		var then := _dialog_yes
		_close_dialog()
		then.call())
	y.key_label.text = Gamepad.button_name(JOY_BUTTON_A) if _pad else "E"
	y.text_label.text = yes_text
	row.add_child(y)
	var n := _hint(_close_dialog)
	n.key_label.text = Gamepad.button_name(JOY_BUTTON_B) if _pad else "Esc"
	n.text_label.text = "Cancel"
	row.add_child(n)
	shade.add_child(box)
	box.reset_size()
	box.position = (_root.size - box.size) * 0.5
	box.resized.connect(func() -> void: box.position = (_root.size - box.size) * 0.5)


func _close_dialog() -> void:
	if _dialog:
		_dialog.queue_free()
		_dialog = null
	var card := selected()
	if card == null and not _cards.is_empty():
		_cards[0].grab_focus()


# ---------------------------------------------------------------- building

func _rebuild() -> void:
	if _root == null:
		return
	var path := ""
	var card := selected()
	if card:
		path = String(card.info.get("path", ""))
	_end_rename(false)
	_close_dialog()
	_root.queue_free()
	remove_child(_root)
	_hints.clear()
	_build()
	_refresh(path)


func _build() -> void:
	var vs := get_viewport().get_visible_rect().size
	var h := minf(vs.y * 0.94, 1000.0)
	var w := minf(h * 0.98, vs.x * 0.94)
	var docked := dock.is_valid()
	var area := Rect2((vs - Vector2(w, h)) * 0.5, Vector2(w, h))
	if docked:
		area = dock.call()
		w = area.size.x
		h = area.size.y
	k = minf(h / 600.0, vs.y / 720.0) if docked else h / 600.0
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.012, 0.0, 0.0 if docked else 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var panel := PanelContainer.new()
	var frame := ChamferStyle.new(PANEL_BG, AMBER, 2 * k, Vector4(26, 20, 26, 20) * k, 6 * k)
	frame.content_margin_left = 26 * k
	frame.content_margin_right = 22 * k
	frame.content_margin_top = 14 * k
	frame.content_margin_bottom = 16 * k
	panel.add_theme_stylebox_override("panel", frame)
	panel.custom_minimum_size = Vector2(w, h)
	panel.size = Vector2(w, h)
	panel.position = area.position
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(10 * k))
	panel.add_child(col)
	if not docked:
		col.add_child(_header())
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", int(6 * k))
	col.add_child(row)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.follow_focus = true
	row.add_child(_scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, int(6 * k))
	_scroll.add_child(pad)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", int(12 * k))
	pad.add_child(_list)
	_rail = ScrollRail.new()
	_rail.k = k
	_rail.scroll = _scroll
	_rail.custom_minimum_size.x = 18 * k
	row.add_child(_rail)
	col.add_child(_footer())
	_status = _label("", _bold, 18, AMBER_HI)
	_status.modulate.a = 0.0
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.position = panel.position + Vector2(0, h - 96 * k)
	_status.size = Vector2(w, 24 * k)
	_root.add_child(_status)


func _header() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(6 * k))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(14 * k))
	hb.custom_minimum_size.y = 40 * k
	v.add_child(hb)
	hb.add_child(_icon("bird", Vector2(40, 30) * k))
	var name_label := _label("KESTREL'S HOPE", _wide, 17, TEXT_HI)
	hb.add_child(name_label)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(gap)
	hb.add_child(_label("SAVE GAME" if mode == Mode.SAVE else "LOAD GAME", _wide, 20, TEXT_HI))
	hb.add_child(_icon("floppy", Vector2(26, 26) * k))
	var rule := Rule.new()
	rule.k = k
	rule.custom_minimum_size.y = 4 * k
	v.add_child(rule)
	return v


func _footer() -> Control:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size.y = 46 * k
	var left := PanelContainer.new()
	var ls := ChamferStyle.new(Color(0.14, 0.06, 0.01, 0.8), Color(AMBER, 0.8), 1.5 * k, Vector4(10, 0, 30, 0) * k)
	ls.content_margin_left = 18 * k
	ls.content_margin_right = 38 * k
	ls.content_margin_top = 6 * k
	ls.content_margin_bottom = 6 * k
	left.add_theme_stylebox_override("panel", ls)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", int(16 * k))
	left.add_child(lrow)
	hb.add_child(left)
	_hints["choose"] = _hint(choose)
	_hints["rename"] = _hint(rename_selected)
	_hints["delete"] = _hint(delete_selected)
	for id in ["choose", "rename", "delete"]:
		lrow.add_child(_hints[id])
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(gap)
	var right := PanelContainer.new()
	var rs := ChamferStyle.new(Color(0.14, 0.06, 0.01, 0.8), Color(AMBER, 0.8), 1.5 * k, Vector4(0, 10, 0, 30) * k)
	rs.content_margin_left = 38 * k
	rs.content_margin_right = 18 * k
	rs.content_margin_top = 6 * k
	rs.content_margin_bottom = 6 * k
	right.add_theme_stylebox_override("panel", rs)
	_hints["back"] = _hint(close)
	right.add_child(_hints["back"])
	hb.add_child(right)
	return hb


func _hint(action: Callable) -> Hint:
	var h := Hint.new()
	h.on_press = action
	h.add_theme_constant_override("separation", int(10 * k))
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	var key := PanelContainer.new()
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ks := ChamferStyle.new(Color(0.2, 0.09, 0.015), AMBER_HI, 1.5 * k, Vector4(5, 5, 5, 5) * k)
	ks.content_margin_left = 8 * k
	ks.content_margin_right = 8 * k
	ks.content_margin_top = 1 * k
	ks.content_margin_bottom = 1 * k
	key.add_theme_stylebox_override("panel", ks)
	key.custom_minimum_size = Vector2(30, 30) * k
	h.key_label = _label("", _bold, 18, AMBER_HI)
	h.key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key.add_child(h.key_label)
	h.add_child(key)
	h.text_label = _label("", _font, 18, TEXT_HI)
	h.add_child(h.text_label)
	return h


func _label(text: String, font: Font, size_px: float, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", int(round(size_px * k)))
	l.add_theme_color_override("font_color", col)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _icon(kind: String, sz: Vector2) -> Icon:
	var i := Icon.new()
	i.kind = kind
	i.k = k
	i.custom_minimum_size = sz
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return i


# ---------------------------------------------------------------- parts

## A small drawn icon (SaveIcons).
class Icon extends Control:
	var kind := ""
	var k := 1.0

	func _draw() -> void:
		SaveIcons.draw(self, kind, Rect2(Vector2.ZERO, size), SaveCard.AMBER_HI, 2 * k)


## The rule under the header: a long line from the left, a shorter one
## from the right, a gap between.
class Rule extends Control:
	var k := 1.0

	func _draw() -> void:
		var y := size.y * 0.5
		var c := Color(SaveCard.AMBER, 0.7)
		draw_line(Vector2(0, y), Vector2(size.x * 0.56, y), c, maxf(1.0, 1.2 * k), true)
		draw_line(Vector2(size.x * 0.6, y), Vector2(size.x, y), c, maxf(1.0, 1.2 * k), true)


## A key and what it does, along the bottom; clickable.
class Hint extends HBoxContainer:
	var on_press := Callable()
	var key_label: Label
	var text_label: Label
	var enabled := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func set_enabled(on: bool) -> void:
		enabled = on
		modulate.a = 1.0 if on else 0.35

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if enabled and mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			on_press.call()


## The scroll bar beside the list: chevrons top and bottom (click to
## scroll), a rounded track with the grabber (click to jump).
class ScrollRail extends Control:
	var k := 1.0
	var scroll: ScrollContainer

	func _ready() -> void:
		var bar := scroll.get_v_scroll_bar()
		bar.changed.connect(queue_redraw)
		bar.value_changed.connect(func(_v: float) -> void: queue_redraw())

	func _track() -> Rect2:
		var w := 9 * k
		return Rect2((size.x - w) * 0.5, 22 * k, w, size.y - 44 * k)

	func _draw() -> void:
		var c := SaveCard.AMBER_HI
		var cx := size.x * 0.5
		var s := 6 * k
		draw_polyline(PackedVector2Array([Vector2(cx - s, 12 * k), Vector2(cx, 12 * k - s), Vector2(cx + s, 12 * k)]), c, 2 * k, true)
		var by := size.y - 12 * k
		draw_polyline(PackedVector2Array([Vector2(cx - s, by), Vector2(cx, by + s), Vector2(cx + s, by)]), c, 2 * k, true)
		var t := _track()
		draw_rect(t, Color(SaveCard.AMBER, 0.45), false, maxf(1.0, k))
		var bar := scroll.get_v_scroll_bar()
		var total := maxf(bar.max_value - bar.min_value, 1.0)
		var frac := clampf(bar.page / total, 0.08, 1.0)
		var gh := t.size.y * frac
		var span := maxf(total - bar.page, 1.0)
		var gy := t.position.y + (t.size.y - gh) * clampf(bar.value / span, 0.0, 1.0)
		draw_rect(Rect2(t.position.x + 1.5 * k, gy + 1.5 * k, t.size.x - 3 * k, gh - 3 * k), c)

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		accept_event()
		var bar := scroll.get_v_scroll_bar()
		var t := _track()
		if mb.position.y < t.position.y:
			scroll.scroll_vertical -= int(120 * k)
		elif mb.position.y > t.end.y:
			scroll.scroll_vertical += int(120 * k)
		else:
			var f := (mb.position.y - t.position.y) / t.size.y
			scroll.scroll_vertical = int(f * (bar.max_value - bar.page))
