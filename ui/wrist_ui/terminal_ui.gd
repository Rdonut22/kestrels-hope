class_name TerminalUI
extends Control

## The G-07 wrist terminal's screen: a 1280 x 800 UI drawn into its own
## viewport and shown on the terminal model's display
## (ui/wrist_ui/wrist_terminal_view.gd). One amber screen: the header, a row
## of six tabs, and the chosen tab's page under them. INVENTORY lists what
## Gana carries (Game.state().items); DISCOVERIES opens its own panel
## (ui/discoveries); the others report standby until they're filled in.
##
## Two levels: on the tabs (section == -1) left/right change tab and the
## page shows at once; opening a tab (section >= 0) goes into its page.
##
## Built from the approved design's own art (ui/wrist_ui/g07, made from its
## asset pack by tools/make_g07_kit.gd): the screen, tabs, selection,
## buttons, logo and gauges, with live text over them. Positions are the
## design's pixels (1536 x 1024), turned into UI pixels by ui(), ui_rect().

signal section_opened(index: int)
signal home_shown
## A locked section was chosen (see SECTION_UNLOCKS).
signal section_locked(index: int)

const SIZE := Vector2(1280, 800)
## id, tab title, subtitle on its page (icons: ui/wrist_ui/art/icon_<id>.png).
const SECTIONS := [
	["map", "MAP", "NAVIGATION & TERRAIN"],
	["discoveries", "DISCOVERIES", "OBJECTIVES & LEADS"],
	["comms", "COMMS", "FREQUENCY SCANNING"],
	["inventory", "INVENTORY", "OWNED ITEMS"],
	["arm", "ARM SYSTEMS", "MODULES & UPGRADES"],
	["scan", "SCANNER", "LOGGED DISCOVERIES"],
]

## Sections that stay locked until an objective (Discoveries) is done:
## section id -> objective id. The terminal itself is available from the
## start; e.g. {"map": "some_mission_id"}. None are locked yet.
const SECTION_UNLOCKS := {}

const ART := "res://ui/wrist_ui/art/"
const KIT := "res://ui/wrist_ui/g07/"

# ---- The design's layout (reference px).
const REF_ORIGIN := Vector2(88, 45)
const K := 0.9
const LEFT := 28.0
## Each tab's left and right edge.
const TAB_X := [[163, 328], [333, 575], [579, 749], [753, 960], [965, 1197], [1201, 1380]]
const TAB_TOP := 180.0
const TAB_BASE := 248.0
const LIST := Rect2(171, 387, 435, 478)
const ROW_H := 59.5
const ROWS := 8
const DETAIL := Rect2(638, 308, 742, 577)
const ITEM_BOX := Rect2(678, 354, 316, 318)
const INFO_X := 1045.0
const INFO_W := 325.0
const EQUIP := Rect2(706, 773, 307, 75)
const DROP := Rect2(1013, 773, 335, 75)
## The button on the DISCOVERIES tab.
const OPEN := Rect2(625.5, 742, 300, 75)

const AMBER := Color("#ffaa45")
const AMBER_HI := Color("#ffc25d")
const AMBER_LINE := Color("#c17532")
const INK := Color("#763c0e")

## The chosen tab.
var selected := 0
## The page we're in, or -1 while on the tabs.
var section := -1
## The chosen row on the INVENTORY page.
var item_index := 0

var _font: Font = preload("res://ui/fonts/JetBrainsMono-Regular.ttf")
var _logo: Texture2D = preload(KIT + "logo.png")
var _battery: Texture2D = preload(KIT + "battery.png")
var _signal: Texture2D = preload(KIT + "signal.png")
var _corner: Texture2D = preload(KIT + "preview_corner.png")
var _tab_on: Texture2D = preload(KIT + "active_tab.png")
var _tab_off: Texture2D = preload(KIT + "inactive_tab.png")
var _selection: Texture2D = preload(KIT + "selection.png")
var _equip_tex: Texture2D = preload(KIT + "equip.png")
var _drop_tex: Texture2D = preload(KIT + "drop.png")
var _screen: Texture2D = preload(KIT + "crt_background.png")
var _scan: Texture2D = preload(KIT + "scanlines.png")
var _icons: Array[Texture2D] = []
var _vignette: GradientTexture2D
## Item pictures from the kit (item_<id>.png and item_<id>_icon.png), or null.
var _pictures := {}
var _unread := {}
var _blink := 0.0
var _scroll := 0
var _notice := ""
var _notice_left := 0.0


func _ready() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in SECTIONS:
		_icons.append(load(ART + "icon_" + s[0] + ".png") as Texture2D)
	_vignette = GradientTexture2D.new()
	_vignette.width = 320
	_vignette.height = 200
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.5)
	_vignette.fill_to = Vector2(1.08, 1.08)
	_vignette.gradient = Gradient.new()
	_vignette.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	_vignette.gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.1), Color(0, 0, 0, 0.6)])


func _process(delta: float) -> void:
	_blink = fmod(_blink + delta, 1.2)
	_notice_left = maxf(_notice_left - delta, 0.0)
	queue_redraw()


# ------------------------------------------------------------- navigation

## Arrow keys: left/right change tab (from a page too); down goes into the
## page, and up/down move through the inventory, up from the top row going
## back to the tabs. False when nothing changed.
func move(dir: Vector2i) -> bool:
	if dir.x != 0:
		var n := clampi(selected + dir.x, 0, SECTIONS.size() - 1)
		if n == selected:
			return false
		if section >= 0:
			home()
		_select_tab(n)
		return true
	if section < 0:
		# DISCOVERIES is a panel of its own: only E or a click opens it.
		if dir.y > 0 and _id(selected) == "inventory" and not is_locked(selected):
			open_section(selected)
			return true
		return false
	if dir.y < 0 and (_id(section) != "inventory" or item_index == 0):
		home()
		return true
	return _id(section) == "inventory" and _select_item(item_index + dir.y)


func _select_tab(i: int) -> void:
	selected = i
	_notice_left = 0.0
	# Its page is on the screen now, so it's been seen (DISCOVERIES only
	# once its panel opens).
	if _id(i) != "discoveries":
		_unread.erase(_id(i))


func _select_item(i: int) -> bool:
	var n := clampi(i, 0, maxi(carried().size() - 1, 0))
	if n == item_index:
		return false
	item_index = n
	_notice_left = 0.0
	return true


## E / Enter: opens the tab, or equips on the inventory page.
func activate() -> void:
	if section < 0:
		open_section(selected)
	elif _id(section) == "inventory":
		equip()


func open_section(i: int) -> void:
	i = clampi(i, 0, SECTIONS.size() - 1)
	if is_locked(i):
		selected = i
		section_locked.emit(i)
		return
	section = i
	selected = section
	_unread.erase(_id(section))
	section_opened.emit(section)


## Back one level; false when already on the tabs.
func back() -> bool:
	if section < 0:
		return false
	home()
	return true


## Back to the tabs.
func home() -> void:
	section = -1
	home_shown.emit()


## True while a section waits on its objective (SECTION_UNLOCKS).
func is_locked(i: int) -> bool:
	var o: String = SECTION_UNLOCKS.get(SECTIONS[i][0], "")
	return o != "" and not Game.state().objective_done(o)


func _id(i: int) -> String:
	return SECTIONS[i][0]


func section_index(id: String) -> int:
	for i in SECTIONS.size():
		if SECTIONS[i][0] == id:
			return i
	return -1


## Small marker on a section's tab until it's opened.
func set_unread(id: String, on := true) -> void:
	if on:
		_unread[id] = true
	else:
		_unread.erase(id)


func is_unread(id: String) -> bool:
	return _unread.has(id)


# -------------------------------------------------------------- inventory

## What Gana carries, one entry per kind in the order he found them:
## [item id, count].
func carried() -> Array:
	var out := []
	var at := {}
	for id: String in Game.state().items:
		if at.has(id):
			out[at[id]][1] += 1
		else:
			at[id] = out.size()
			out.append([id, 1])
	return out


## Nothing in the game can be equipped or dropped yet (every item is used
## where it's needed, and a dropped repair part would be lost for good), so
## both only say so. This is where they'd be hooked up.
func equip() -> void:
	_say("CAN'T EQUIP YET")


func drop() -> void:
	if section >= 0 and _id(section) == "inventory":
		_say("CAN'T DROP YET")


func _say(t: String) -> void:
	if not carried().is_empty():
		_notice = t
		_notice_left = 1.6


# ------------------------------------------------------------------ mouse

## Tab under a point (screen pixels), or -1.
func tile_at(p: Vector2) -> int:
	for i in SECTIONS.size():
		if _tile_rect(i).has_point(p):
			return i
	return -1


## Inventory row under a point, or -1.
func item_at(p: Vector2) -> int:
	if _id(selected) != "inventory":
		return -1
	for r in mini(ROWS, carried().size() - _scroll):
		if _row_rect(r).has_point(p):
			return r + _scroll
	return -1


## Mouse over the screen: hovering an item selects it. True if it changed.
func hover(p: Vector2) -> bool:
	var i := item_at(p)
	return i >= 0 and _select_item(i)


## Click on the screen: a tab opens; so does the page showing, by its rows
## or buttons.
func click(p: Vector2) -> void:
	var t := tile_at(p)
	if t >= 0:
		if section >= 0:
			home()
		open_section(t)
		return
	if is_locked(selected):
		return
	if _id(selected) == "discoveries" and ui_rect(OPEN).has_point(p):
		open_section(selected)
	if _id(selected) != "inventory":
		return
	var i := item_at(p)
	var on_equip := ui_rect(EQUIP).has_point(p)
	var on_drop := ui_rect(DROP).has_point(p)
	if i < 0 and not on_equip and not on_drop:
		return
	if section < 0:
		open_section(selected)
	if i >= 0:
		_select_item(i)
	elif on_equip:
		equip()
	else:
		drop()


# ---------------------------------------------------------------- drawing

## Reference px -> UI px.
static func ui(p: Vector2) -> Vector2:
	return (p - REF_ORIGIN) * K + Vector2(LEFT, 0)


static func ui_rect(r: Rect2) -> Rect2:
	return Rect2(ui(r.position), r.size * K)


## A tab in UI px.
func _tile_rect(i: int) -> Rect2:
	var x: Array = TAB_X[i]
	return ui_rect(Rect2(x[0], TAB_TOP, x[1] - x[0], TAB_BASE - TAB_TOP))


## A visible inventory row in UI px.
func _row_rect(r: int) -> Rect2:
	return ui_rect(Rect2(LIST.position.x, LIST.position.y + ROW_H * r, LIST.size.x, 57))


## Terminal text: `adv` is one letter's width in the design (reference px),
## `p` where its baseline starts. `glow` 0..1.
func _t(t: String, p: Vector2, adv: float, c := AMBER, glow := 0.5) -> void:
	var px := roundi(adv * K / 0.6)
	var at := ui(p)
	if glow > 0.0:
		draw_string_outline(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 12, Color(AMBER, 0.09 * glow))
		draw_string_outline(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(AMBER, 0.2 * glow))
	draw_string(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)


## Text centred on p.x.
func _tc(t: String, p: Vector2, adv: float, c := AMBER, glow := 0.5) -> void:
	_t(t, p - Vector2(t.length() * adv * 0.5, 0), adv, c, glow)


## A line through reference points, with a soft glow.
func _line(pts: PackedVector2Array, c := AMBER_LINE, w := 2.0, glow := 0.5) -> void:
	var u := PackedVector2Array()
	for p in pts:
		u.append(ui(p))
	if glow > 0.0:
		draw_polyline(u, Color(AMBER, 0.07 * glow), w * K + 14.0, true)
		draw_polyline(u, Color(AMBER, 0.17 * glow), w * K + 6.0, true)
	draw_polyline(u, c, w * K, true)


func _poly(pts: PackedVector2Array, c: Color) -> void:
	var u := PackedVector2Array()
	for p in pts:
		u.append(ui(p))
	draw_colored_polygon(u, c)


## A rounded rectangle's outline points (reference px), clockwise from the
## bottom left.
static func _rounded(r: Rect2, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for corner in [[r.position + Vector2(rad, rad), PI], [Vector2(r.end.x - rad, r.position.y + rad), PI * 1.5],
			[r.end - Vector2(rad, rad), 0.0], [Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5]]:
		var a0: float = corner[1]
		for k in 7:
			pts.append((corner[0] as Vector2) + Vector2.from_angle(a0 + PI * 0.5 * k / 6.0) * rad)
	return pts


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	pts.append(pts[0])
	return pts


## A part of the kit at its place in the design (reference px).
func _part(tex: Texture2D, at: Vector2, c := Color.WHITE) -> void:
	draw_texture_rect(tex, ui_rect(Rect2(at, tex.get_size())), false, c)


## A control of the kit stretched to `r` by its middle: `cap` px at each end
## keep their shape.
func _stretched(tex: Texture2D, r: Rect2, cap: float, c := Color.WHITE) -> void:
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var u := ui_rect(r)
	# Whole pixels, so the three pieces meet without a seam.
	var xs := [roundf(u.position.x), roundf(u.position.x + cap * K), roundf(u.end.x - cap * K), roundf(u.end.x)]
	var from := [0.0, cap, w - cap, w]
	for k in 3:
		draw_texture_rect_region(tex, Rect2(xs[k], u.position.y, xs[k + 1] - xs[k], u.size.y),
			Rect2(from[k], 0, from[k + 1] - from[k], h), c)


func _draw() -> void:
	var all := Rect2(Vector2.ZERO, SIZE)
	draw_texture_rect(_screen, all, false, Color(1.15, 1.15, 1.1))
	draw_texture_rect(_vignette, all, false)
	_draw_header()
	_draw_tabs()
	_t(SECTIONS[selected][1], Vector2(176, 320), 29.2, AMBER, 1.0)
	if _blink < 0.8:
		var x: float = 176 + 29.2 * (SECTIONS[selected][1] as String).length() + 10
		_poly(PackedVector2Array([Vector2(x, 287), Vector2(x + 20, 287), Vector2(x + 20, 321), Vector2(x, 321)]), AMBER)
	_t(SECTIONS[selected][2], Vector2(185, 363), 17.8, Color(AMBER, 0.85))
	if _id(selected) == "inventory" and not is_locked(selected):
		_draw_inventory()
	else:
		_draw_plain_page()
	# One to one, so its lines stay even.
	draw_texture_rect_region(_scan, all, all)


func _draw_header() -> void:
	_part(_logo, Vector2(180, 82))
	_t("USHIDA", Vector2(278, 116), 18.7)
	_t("INDUSTRIES", Vector2(278, 145), 14.1, Color(AMBER, 0.9))
	_line(PackedVector2Array([Vector2(484, 91), Vector2(484, 147)]), AMBER, 2.5)
	_t("FIELD TERMINAL", Vector2(535, 132), 21.2, AMBER, 0.8)
	_t("G-07", Vector2(873, 132), 21.2, AMBER, 0.8)
	for k in 3:
		var x := 986.0 + 22.0 * k
		_poly(PackedVector2Array([Vector2(x, 135), Vector2(x + 16, 101), Vector2(x + 27, 101), Vector2(x + 11, 135)]), AMBER)
	_t("PWR 82%", Vector2(1137, 109), 14.1)
	_t("LOCAL MODE", Vector2(1137, 145), 13.2)
	_part(_battery, Vector2(1268, 87))
	_part(_signal, Vector2(1310, 123))


static func _box(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


func _draw_tabs() -> void:
	for i in SECTIONS.size():
		var x: Array = TAB_X[i]
		var on := i == selected
		var fade := 0.45 if is_locked(i) else 1.0
		var r := Rect2(x[0] - 2, 177, x[1] - x[0] + 4, 74)
		_stretched(_tab_on if on else _tab_off, r, 26.0, Color(1, 1, 1, fade))
		var title: String = SECTIONS[i][1]
		_tc(title, Vector2((x[0] + x[1]) * 0.5, 223), 16.0, INK if on else Color(AMBER, fade), 0.0 if on else 0.5)
		if _unread.has(_id(i)):
			# Unread: a small diamond in the tab's top-right corner.
			var d := Vector2(x[1] - 17, TAB_TOP + 17)
			var c := INK if on else AMBER_HI
			_poly(PackedVector2Array([d + Vector2(0, -7), d + Vector2(7, 0), d + Vector2(0, 7), d + Vector2(-7, 0)]),
				c if _blink < 0.9 else Color(c, 0.35))
	_line(PackedVector2Array([Vector2(130, TAB_BASE), Vector2(1400, TAB_BASE)]), AMBER, 2.5, 0.8)


## The panel right of the list: a line up its left side and along its top.
func _draw_detail_frame() -> void:
	var a := DETAIL.position
	var pts := PackedVector2Array([Vector2(a.x, DETAIL.end.y)])
	for k in 7:
		pts.append(a + Vector2(17, 17) + Vector2.from_angle(PI + PI * 0.5 * k / 6.0) * 17.0)
	pts.append(Vector2(DETAIL.end.x, a.y))
	_line(pts)


func _draw_brackets(r: Rect2) -> void:
	for c in [[r.position, 1, 1], [Vector2(r.end.x, r.position.y), -1, 1], [r.end, -1, -1], [Vector2(r.position.x, r.end.y), 1, -1]]:
		# The kit's top left corner, mirrored for the others.
		draw_set_transform(ui(c[0]), 0.0, Vector2(int(c[1]), int(c[2])) * K)
		draw_texture_rect(_corner, Rect2(Vector2(-2, -3), _corner.get_size()), false)
	draw_set_transform(Vector2.ZERO)


func _dashes(y: float) -> void:
	for k in 17:
		var x := INFO_X + 19.0 * k
		_line(PackedVector2Array([Vector2(x, y), Vector2(x + 14, y)]), AMBER, 2.2, 0.0)


# ------------------------------------------------------------------ pages

func _draw_inventory() -> void:
	var have := carried()
	item_index = clampi(item_index, 0, maxi(have.size() - 1, 0))
	_scroll = clampi(_scroll, maxi(item_index - ROWS + 1, 0), item_index)
	_scroll = clampi(_scroll, 0, maxi(have.size() - ROWS, 0))
	_draw_detail_frame()
	_line(_closed(_rounded(LIST, 14.0)))
	for r in ROWS:
		var y := LIST.position.y + ROW_H * r
		if r > 0:
			_line(PackedVector2Array([Vector2(186, y - 2), Vector2(595, y - 2)]), Color(AMBER_LINE, 0.85), 1.6, 0.3)
	for r in mini(ROWS, have.size() - _scroll):
		var i := r + _scroll
		var y := LIST.position.y + ROW_H * r
		var it: Dictionary = Game.state().item(have[i][0])
		if i == item_index:
			_stretched(_selection, Rect2(168, y - 3, 442, 62), 30.0, Color(1, 1, 1, 1.0 if section >= 0 else 0.6))
			_draw_picture(have[i][0], it, Vector2(235, y + 28.5), true)
		_t(it.get("name", have[i][0]), Vector2(305, y + 36.5), 14.2)
		_t("x%d" % have[i][1], Vector2(549, y + 36.5), 14.2)
	_draw_brackets(ITEM_BOX)
	_line(PackedVector2Array([Vector2(677, 722), Vector2(1380, 722)]))
	if have.is_empty():
		_tc("EMPTY", ITEM_BOX.get_center() + Vector2(0, 12), 26.0, Color(AMBER, 0.6))
		_t("NO ITEMS", Vector2(INFO_X, 423), 25.8, AMBER, 1.0)
		_dashes(455)
		_t("Nothing carried yet.", Vector2(INFO_X, 501), 15.2)
	else:
		_draw_item_info(Game.state().item(have[item_index][0]), have[item_index][0])
	_draw_buttons(not have.is_empty())


func _draw_item_info(it: Dictionary, id: String) -> void:
	_draw_picture(id, it, ITEM_BOX.get_center() + Vector2(-3, 4), false)
	var title := (it.get("name", id) as String).to_upper()
	_t(title, Vector2(INFO_X - 2, 423), minf(25.8, INFO_W / title.length()), AMBER, 1.0)
	_dashes(455)
	var y := 501.0
	for l in _wrap(it.get("desc", ""), 21):
		_t(l, Vector2(INFO_X + 1, y), 15.2)
		y += 36.5
	y = maxf(y - 36.5 + 32.0, 570.0)
	_dashes(y)
	_t(_notice if _notice_left > 0.0 else "STATE: Owned", Vector2(INFO_X + 11, y + 50), 15.2, AMBER_HI if _notice_left > 0.0 else AMBER)


static func _wrap(text: String, chars: int) -> PackedStringArray:
	var out := PackedStringArray()
	var l := ""
	for w in text.split(" ", false):
		if l != "" and l.length() + 1 + w.length() > chars:
			out.append(l)
			l = w
		else:
			l = w if l == "" else l + " " + w
	if l != "":
		out.append(l)
	return out


func _draw_buttons(on: bool) -> void:
	var fade := 1.0 if on else 0.4
	_part(_drop_tex, Vector2(1015, 770), Color(1, 1, 1, fade))
	_part(_equip_tex, Vector2(703, 770), Color(1, 1, 1, (1.0 if section >= 0 else 0.6) * fade))
	_tc("[E] EQUIP", Vector2(EQUIP.get_center().x, 822), 21.0, Color(AMBER_HI, fade), fade)
	_tc("[X] DROP", Vector2(DROP.get_center().x + 5, 822), 21.0, Color(AMBER, fade), fade * 0.6)


## Every other tab: its icon and what it has to say.
func _draw_plain_page() -> void:
	var r := Rect2(171, 387, 1209, 478)
	_line(_closed(_rounded(r, 14.0)))
	var mid := r.get_center()
	var box := Rect2(mid.x - 105, 432, 210, 190)
	_draw_brackets(box)
	var icon := _icons[selected]
	var s := icon.get_size() * (120.0 / maxf(icon.get_width(), icon.get_height()))
	var a := ui(box.get_center())
	draw_texture_rect(icon, Rect2(a - s * K * 0.5, s * K), false, Color.WHITE if _id(selected) == "discoveries" else Color(1.0, 0.76, 0.42))
	if is_locked(selected):
		_tc("[ LOCKED ]", Vector2(mid.x, 706), 25.8, AMBER, 1.0)
	elif _id(selected) == "discoveries":
		var gs := Game.state()
		_tc("MISSIONS: %d   TASKS: %d" % [gs.objective_ids("mission").size(), gs.objective_ids("task").size()], Vector2(mid.x, 690), 19.0)
		_stretched(_equip_tex, OPEN.grow_individual(3, 3, 3, 5), 30.0)
		_tc("[E] OPEN", Vector2(mid.x, 791), 21.0, AMBER_HI, 1.0)
	else:
		_tc("[ MODULE STANDBY ]", Vector2(mid.x, 706), 25.8, AMBER, 1.0)
		_tc("NO DATA LINKED", Vector2(mid.x, 756), 17.8, Color(AMBER, 0.8))


# ------------------------------------------------------------ item pictures

## An item's picture: the kit's own (item_<id>.png, item_<id>_icon.png) when
## it has one, else drawn from its shape.
func _draw_picture(id: String, it: Dictionary, at: Vector2, icon: bool) -> void:
	var path := KIT + "item_" + id + ("_icon.png" if icon else ".png")
	if not _pictures.has(path):
		_pictures[path] = load(path) if ResourceLoader.exists(path) else null
	var tex: Texture2D = _pictures[path]
	if tex:
		_part(tex, at - tex.get_size() * 0.5)
	else:
		_draw_item(it.get("shape", ""), at, 0.2 if icon else 1.0)


## An item in amber, from its "shape" (game_state.gd ITEMS), centred on `at`
## (reference px). At scale 1 it fills the inventory's picture frame.
func _draw_item(shape: String, at: Vector2, s: float) -> void:
	var small := s < 0.5
	var dark := Color("#8a5218")
	var mid := Color("#d98d33")
	var tilt := deg_to_rad(-38.0)
	match shape:
		"round":
			var x := Transform2D(tilt + PI * 0.5, Vector2(s, s), 0.0, at)
			for k in [-1, 1]:
				_seg(x, Vector2(22 * k, 70), Vector2(22 * k, 128), 7, AMBER_HI, s)
			_barrel(x, Rect2(-52, -100, 104, 170), 18, s)
			_piece(x, _box(-50, -78, 20, 140), dark)
			_seg(x, Vector2(-52, -76), Vector2(52, -76), 4, dark, s)
		"square":
			var x := Transform2D(deg_to_rad(-10.0), Vector2(s, s), 0.0, at)
			for k in [-1, 0, 1]:
				_seg(x, Vector2(50 * k, 60), Vector2(50 * k, 115), 8, AMBER_HI, s)
			_piece(x, PackedVector2Array([Vector2(-95, -70), Vector2(-65, -100), Vector2(115, -100), Vector2(90, -70)]), AMBER_HI)
			_piece(x, PackedVector2Array([Vector2(90, -70), Vector2(115, -100), Vector2(115, 38), Vector2(90, 66)]), dark)
			_piece(x, _box(-95, -70, 185, 136), mid)
			_outline(x, _box(-95, -70, 185, 136), s)
			if not small:
				_outline(x, _box(-70, -44, 135, 84), s)
		"fuse":
			var x := Transform2D(tilt, Vector2(s, s), 0.0, at)
			_piece(x, _box(-85, -30, 170, 60), Color(AMBER, 0.22))
			_outline(x, _box(-85, -30, 170, 60), s)
			_seg(x, Vector2(-85, 0), Vector2(85, 0), 4, AMBER_HI, s)
			_seg(x, Vector2(-80, -19), Vector2(80, -19), 4, Color(AMBER_HI, 0.5), s)
			_barrel(x, Rect2(-130, -36, 50, 72), 6, s)
			_barrel(x, Rect2(80, -36, 50, 72), 6, s)
		"coil":
			var x := Transform2D(tilt, Vector2(s, s), 0.0, at)
			_seg(x, Vector2(-135, 0), Vector2(135, 0), 12, dark, s)
			for k in 9:
				var c := Vector2(-88 + 22 * k, 0)
				_ring(x, c, Vector2(20, 66), 11, mid if k % 2 else AMBER, s)
			_barrel(x, Rect2(-118, -80, 18, 160), 6, s)
			_barrel(x, Rect2(100, -80, 18, 160), 6, s)
		"tape":
			var x := Transform2D(0.0, Vector2(s, s), 0.0, at)
			_ring(x, Vector2(12, 12), Vector2(86, 86), 52, dark, s)
			_ring(x, Vector2.ZERO, Vector2(86, 86), 52, mid, s)
			for rr in [112, 99, 86, 73]:
				_ring(x, Vector2.ZERO, Vector2(rr, rr), 2.5, AMBER_HI, s)
			_ring(x, Vector2.ZERO, Vector2(57, 57), 7, AMBER_HI, s)
			_piece(x, PackedVector2Array([Vector2(70, 84), Vector2(100, 50), Vector2(140, 84), Vector2(118, 116)]), AMBER)
		"wrench":
			var x := Transform2D(tilt, Vector2(s, s), 0.0, at)
			_barrel(x, Rect2(-122, -17, 205, 34), 14, s)
			_ring(x, Vector2(-122, 0), Vector2(24, 24), 18, mid, s)
			# The open jaw, facing out along the handle.
			_arc(x, Vector2(112, 0), 36, deg_to_rad(48), deg_to_rad(312), 30, AMBER, s)
			_arc(x, Vector2(112, 0), 51, deg_to_rad(48), deg_to_rad(312), 3, AMBER_HI, s)
		"torch":
			var x := Transform2D(tilt, Vector2(s, s), 0.0, at)
			_barrel(x, Rect2(-140, -30, 150, 60), 16, s)
			if not small:
				for k in 5:
					_seg(x, Vector2(-118 + 20 * k, -26), Vector2(-118 + 20 * k, 26), 4, dark, s)
			_barrel(x, Rect2(10, -38, 26, 76), 6, s)
			_piece(x, PackedVector2Array([Vector2(36, -22), Vector2(98, -10), Vector2(98, 10), Vector2(36, 22)]), mid)
			_seg(x, Vector2(98, 0), Vector2(118, 0), 9, AMBER_HI, s)
			for a in [-0.7, 0.0, 0.7]:
				var d := Vector2.from_angle(a)
				_seg(x, Vector2(122, 0) + d * 8, Vector2(122, 0) + d * 26, 4, AMBER_HI, s)
		_:
			var x := Transform2D(0.0, Vector2(s, s), 0.0, at)
			_piece(x, _box(-70, -70, 140, 140), mid)
			_outline(x, _box(-70, -70, 140, 140), s)


static func _at(x: Transform2D, pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(x * p)
	return out


func _piece(x: Transform2D, pts: PackedVector2Array, c: Color) -> void:
	_poly(_at(x, pts), c)


func _outline(x: Transform2D, pts: PackedVector2Array, s: float) -> void:
	_line(_closed(_at(x, pts)), AMBER_HI, maxf(3.0 * s, 1.0), s)


func _seg(x: Transform2D, a: Vector2, b: Vector2, w: float, c: Color, s: float) -> void:
	_line(PackedVector2Array([x * a, x * b]), c, maxf(w * s, 1.2), 0.0)


## A turned part seen from the side: shaded along its length, outlined.
func _barrel(x: Transform2D, r: Rect2, rad: float, s: float) -> void:
	_piece(x, _rounded(r, rad), Color("#d98d33"))
	var flat := r.size.x > r.size.y
	var i := r.grow_individual(-rad * 0.6, -r.size.y * 0.16, -rad * 0.6, -r.size.y * 0.58) if flat \
		else r.grow_individual(-r.size.x * 0.58, -rad * 0.6, -r.size.x * 0.16, -rad * 0.6)
	_piece(x, _box(i.position.x, i.position.y, i.size.x, i.size.y), Color("#f7bd68"))
	_outline(x, _rounded(r, rad), s)


func _ring(x: Transform2D, c: Vector2, r: Vector2, w: float, col: Color, s: float) -> void:
	var pts := PackedVector2Array()
	for k in 41:
		pts.append(x * (c + Vector2.from_angle(TAU * k / 40.0) * r))
	_line(pts, col, maxf(w * s, 1.0), 0.0)


func _arc(x: Transform2D, c: Vector2, r: float, a0: float, a1: float, w: float, col: Color, s: float) -> void:
	var pts := PackedVector2Array()
	for k in 25:
		pts.append(x * (c + Vector2.from_angle(lerpf(a0, a1, k / 24.0)) * r))
	_line(pts, col, maxf(w * s, 1.0), 0.0)
