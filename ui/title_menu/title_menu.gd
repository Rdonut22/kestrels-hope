class_name TitleMenu
extends Control

## The title screen's menu (menu.gd): an amber HUD panel down the left of
## the screen, from the user's mockup. Corner brackets and a rail with a
## sight mark frame it; the title sits in a thin ring; under it a column of
## buttons, each with its icon, the chosen one lit gold; the version at the
## bottom.
##
## In the LOAD look (the save list open beside it, ui/save_menu/
## save_screen.gd docked to load_area()), the panel narrows to a sidebar
## under a "LOAD GAME // SELECT SAVE" heading, with Load Game lit.
##
##   var m := TitleMenu.new()
##   m.items = [["continue", "Continue", "play", true], ...]  # id, text, icon, enabled
##   m.chosen.connect(func(id): ...)
##
## Mouse: hover lights a button, click picks it. Keys / controller: up and
## down (ui_up / ui_down), Enter or the south button (ui_accept).

signal chosen(id: String)

enum Look { FULL, LOAD }

const AMBER := Color(1.0, 0.64, 0.16)
const AMBER_HI := Color(1.0, 0.8, 0.36)
const GOLD_TOP := Color(1.0, 0.72, 0.22)
const GOLD_LOW := Color(0.78, 0.42, 0.06)
const CREAM := Color(1.0, 0.93, 0.8)
const PANEL := Color(0.075, 0.05, 0.03, 0.78)
const BUTTON_BG := Color(0.12, 0.075, 0.03, 0.72)
const FONT_TITLE := "res://ui/fonts/0xProto-Bold.ttf"
## The title is drawn this many times smaller and scaled up sharp: pixel
## lettering, as in the mockup.
const TITLE_PIXEL := 4
const FONT_BUTTON := "res://ui/fonts/0xProto-Bold.ttf"
const FONT_SMALL := "res://ui/fonts/0xProto-Regular.ttf"

var items: Array = []
var look := Look.FULL:
	set(v):
		look = v
		_layout()
## No input while something else is in front (the save list takes it).
var locked := false

var k := 1.0
var _buttons: Array[TitleButton] = []
var _hot := 0
var _title_font: FontVariation
var _font: FontVariation
var _small: FontVariation
var _panel := Rect2()
var _title_box: SubViewportContainer
var _title: Label
var _link: Button


## A small text link at the foot of the panel (the crash-site preview).
func add_link(text: String, on_press: Callable) -> void:
	_link = Button.new()
	_link.text = text
	_link.flat = true
	_link.focus_mode = Control.FOCUS_NONE
	_link.add_theme_font_override("font", _small)
	_link.add_theme_color_override("font_color", Color(CREAM, 0.45))
	_link.add_theme_color_override("font_hover_color", AMBER_HI)
	_link.add_theme_color_override("font_pressed_color", AMBER_HI)
	_link.pressed.connect(func() -> void:
		if not locked:
			on_press.call())
	add_child(_link)
	_layout()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_font = _spaced(FONT_TITLE, 4)
	_font = _spaced(FONT_BUTTON, 3)
	_small = _spaced(FONT_SMALL, 1)
	_build_title()
	for it in items:
		var b := TitleButton.new()
		b.id = it[0]
		b.text = String(it[1]).to_upper()
		b.icon = it[2]
		b.enabled = it[3]
		b.font = _font
		b.mouse_entered.connect(func() -> void:
			if b.enabled and not locked:
				_light(_buttons.find(b)))
		b.pressed.connect(func() -> void:
			if b.enabled and not locked:
				_light(_buttons.find(b))
				chosen.emit(b.id))
		add_child(b)
		_buttons.append(b)
	_hot = maxi(0, _first_enabled())
	get_viewport().size_changed.connect(_layout)
	_layout()


## Light the button with this id (the save list lights Load Game).
func light(id: String) -> void:
	for i in _buttons.size():
		if _buttons[i].id == id:
			_light(i)


## Where the save list goes in the LOAD look: right of the sidebar.
func load_area() -> Rect2:
	var vs := get_viewport_rect().size
	var x := _panel.end.x + 20 * k
	return Rect2(x, _panel.position.y + 64 * k, vs.x - x - 56 * k, _panel.size.y - 64 * k)


func _spaced(path: String, spacing: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load(path)
	f.set_spacing(TextServer.SPACING_GLYPH, spacing)
	return f


func _build_title() -> void:
	_title_box = SubViewportContainer.new()
	_title_box.stretch = true
	_title_box.stretch_shrink = TITLE_PIXEL
	_title_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_box)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_title_box.add_child(vp)
	_title = Label.new()
	_title.text = "KESTREL'S\nHOPE"
	var f := FontVariation.new()
	f.base_font = load(FONT_TITLE)
	f.set_spacing(TextServer.SPACING_GLYPH, 1)
	_title.add_theme_font_override("font", f)
	_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.66))
	_title.add_theme_color_override("font_shadow_color", Color(0.3, 0.12, 0.0, 0.85))
	_title.add_theme_constant_override("shadow_offset_x", 1)
	_title.add_theme_constant_override("shadow_offset_y", 1)
	_title.add_theme_constant_override("line_spacing", -3)
	vp.add_child(_title)


func _first_enabled() -> int:
	for i in _buttons.size():
		if _buttons[i].enabled:
			return i
	return -1


func _light(i: int) -> void:
	if i < 0:
		return
	_hot = i
	for j in _buttons.size():
		_buttons[j].hot = j == _hot
		_buttons[j].queue_redraw()


func _layout() -> void:
	if not is_inside_tree():
		return
	var vs := get_viewport_rect().size
	k = vs.y / 1080.0
	var full := look == Look.FULL
	_panel = Rect2(Vector2(46, 36) * k, Vector2((560 if full else 400) * k, vs.y - 72 * k))
	var y := _panel.position.y + (300 if full else 120) * k
	var bh := (66 if full else 58) * k
	var gap := (16 if full else 10) * k
	for b in _buttons:
		b.k = k
		b.compact = not full
		b.position = Vector2(_panel.position.x + (64 if full else 36) * k, y)
		b.size = Vector2(_panel.size.x - (110 if full else 66) * k, bh)
		y += bh + gap
	if _title_box:
		_title_box.visible = full
		_title_box.position = _panel.position + Vector2(92, 74) * k
		_title_box.size = Vector2(440, 160) * k
		_title.add_theme_font_size_override("font_size", maxi(8, int(round(58.0 * k / TITLE_PIXEL))))
		_title.position = Vector2.ZERO
	if _link:
		_link.visible = full
		_link.add_theme_font_size_override("font_size", int(15 * k))
		_link.position = Vector2(_panel.position.x + 120 * k, _panel.end.y - 42 * k)
		_link.size = Vector2(260, 30) * k
	_light(_hot)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if locked or not is_visible_in_tree():
		return
	var step := 0
	if event.is_action_pressed("ui_down"):
		step = 1
	elif event.is_action_pressed("ui_up"):
		step = -1
	elif event.is_action_pressed("ui_accept"):
		if _hot >= 0 and _hot < _buttons.size() and _buttons[_hot].enabled:
			chosen.emit(_buttons[_hot].id)
		get_viewport().set_input_as_handled()
		return
	if step == 0:
		return
	var i := _hot
	for n in _buttons.size():
		i = posmod(i + step, _buttons.size())
		if _buttons[i].enabled:
			_light(i)
			break
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var r := _panel
	var full := look == Look.FULL
	# The panel: dark glass, a little lighter at the top.
	var fill := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var top := Color(PANEL, PANEL.a * 0.9)
	var low := Color(PANEL.r * 0.7, PANEL.g * 0.7, PANEL.b * 0.7, PANEL.a * 0.62)
	draw_polygon(fill, PackedColorArray([top, top, low, low]))
	# Corner brackets, the rail down the left with its sight, and the bottom rule.
	var w := 2.0 * k
	var a := Color(AMBER, 0.85)
	var c := 26.0 * k
	_poly([r.position + Vector2(0, 46 * k), r.position + Vector2(0, c), r.position + Vector2(c, 0), r.position + Vector2(64 * k, 0)], a, w)
	_poly([Vector2(r.position.x, r.end.y - 46 * k), Vector2(r.position.x, r.end.y - c), Vector2(r.position.x + c, r.end.y), Vector2(r.position.x + 64 * k, r.end.y)], a, w)
	_poly([Vector2(r.position.x + 64 * k, r.end.y), Vector2(r.end.x - 30 * k, r.end.y)], Color(AMBER, 0.35), 1.2 * k)
	_poly([Vector2(r.end.x - 70 * k, r.position.y), Vector2(r.end.x - 14 * k, r.position.y), Vector2(r.end.x, r.position.y + 14 * k)], Color(AMBER, 0.5), 1.2 * k)
	var rail_x := r.position.x - 10 * k
	_poly([Vector2(rail_x, r.position.y + 80 * k), Vector2(rail_x, r.end.y - 80 * k)], Color(AMBER, 0.28), 1.2 * k)
	var sight := Vector2(rail_x, r.position.y + r.size.y * (0.42 if full else 0.5))
	draw_arc(sight, 8 * k, 0, TAU, 20, AMBER, 1.6 * k, true)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		draw_line(sight + d * 4 * k, sight + d * 13 * k, AMBER, 1.6 * k, true)
	# Inner rail beside the buttons, with a notch at the lit one.
	if not _buttons.is_empty():
		var bx := _buttons[0].position.x - 22 * k
		var b0 := _buttons[0].position.y - 18 * k
		var b1 := _buttons[-1].position.y + _buttons[-1].size.y + 4 * k
		_poly([Vector2(bx, b0), Vector2(bx, b1)], Color(AMBER, 0.4), 1.5 * k)
		if _hot >= 0 and _hot < _buttons.size():
			var hb := _buttons[_hot]
			draw_rect(Rect2(bx - 2 * k, hb.position.y + 6 * k, 4 * k, hb.size.y - 12 * k), AMBER_HI)
	if full:
		_draw_title(Vector2(r.position.x + 70 * k, r.position.y + 50 * k))
		var ver := String(ProjectSettings.get_setting("application/config/version", ""))
		_text(_small, "v" + (ver if not ver.is_empty() else "1.0.0"),
			Vector2(r.position.x + 30 * k, r.end.y - 22 * k), 17 * k, Color(CREAM, 0.6))
	else:
		_draw_load_heading(Vector2(r.position.x + 40 * k, r.position.y + 62 * k))


func _draw_title(at: Vector2) -> void:
	# The ring the title sits in, open at the sides where the words run
	# through it (the lettering itself is _title, drawn as pixels).
	var ts := _title.get_minimum_size() * TITLE_PIXEL
	var ctr := _title_box.position + ts * 0.5
	var rad := ts.y * 0.66
	var col := Color(AMBER_HI, 0.9)
	draw_arc(ctr, rad, deg_to_rad(-158), deg_to_rad(-22), 44, col, 2.4 * k, true)
	draw_arc(ctr, rad, deg_to_rad(38), deg_to_rad(142), 36, col, 2.4 * k, true)


func _draw_load_heading(at: Vector2) -> void:
	TitleButton.draw_icon(self, "folder", Rect2(at + Vector2(0, -34) * k, Vector2(42, 34) * k), CREAM, 2.6 * k)
	_text(_title_font, "LOAD GAME", at + Vector2(58, -2) * k, 38 * k, Color(1.0, 0.86, 0.62))
	_text(_small, "//  SELECT SAVE", Vector2(_panel.end.x + 24 * k, at.y - 6 * k), 22 * k, Color(CREAM, 0.85))


func _text(f: Font, s: String, p: Vector2, px: float, col: Color) -> void:
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), col)


func _poly(pts: Array, col: Color, w: float) -> void:
	draw_polyline(PackedVector2Array(pts), col, w, true)


## One button: a dark plate with an amber outline and a cut right end; the
## lit one is filled gold and glows. Its icon is drawn, not a texture.
class TitleButton extends Control:
	signal pressed
	var id := ""
	var text := ""
	var icon := ""
	var enabled := true
	var hot := false
	var compact := false
	var k := 1.0
	var font: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pressed.emit()
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var cut := size.y * 0.32
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(r.end.x - cut, 0), Vector2(r.end.x, cut),
			Vector2(r.end.x, r.end.y - cut), Vector2(r.end.x - cut, r.end.y), Vector2(0, r.end.y)])
		var loop := pts.duplicate()
		loop.append(pts[0])
		var lit := hot and enabled
		var show_plate := not compact or lit
		if lit:
			# Glow, then the gold plate (lighter at the top).
			for g in [[10.0, 0.08], [5.0, 0.18]]:
				draw_polyline(loop, Color(TitleMenu.AMBER_HI, g[1]), g[0] * k, true)
			var top := TitleMenu.GOLD_TOP
			var low := TitleMenu.GOLD_LOW
			draw_polygon(pts, PackedColorArray([top, top, top.lerp(low, 0.4), low, low, low]))
			draw_polyline(loop, Color(1.0, 0.9, 0.55), 2.2 * k, true)
		elif show_plate:
			draw_polygon(pts, PackedColorArray([TitleMenu.BUTTON_BG]))
			draw_polyline(loop, Color(TitleMenu.AMBER, 0.55 if enabled else 0.25), 1.6 * k, true)
		elif compact:
			# The sidebar's rows: just a rule under each.
			draw_line(Vector2(0, r.end.y + 4 * k), Vector2(r.end.x - cut, r.end.y + 4 * k), Color(TitleMenu.AMBER, 0.22), 1.2 * k)
		var ink := Color(1.0, 0.96, 0.88) if lit else (TitleMenu.CREAM if enabled else Color(TitleMenu.CREAM, 0.3))
		var isz := size.y * 0.5
		var ir := Rect2(Vector2(size.y * 0.42, (size.y - isz) * 0.5), Vector2(isz, isz))
		if lit:
			draw_icon(self, icon, ir.grow(0.5 * k), Color(0.35, 0.15, 0.0, 0.5), 4.2 * k)
		draw_icon(self, icon, ir, ink, 2.6 * k)
		var px := int(size.y * (0.42 if not compact else 0.4))
		var tp := Vector2(size.y * 1.5, size.y * 0.5 + px * 0.36)
		if lit:
			draw_string(font, tp + Vector2(2, 2) * k, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.35, 0.14, 0.0, 0.55))
		draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

	## The menu's line icons: play, plus, folder, gear, power.
	static func draw_icon(ci: CanvasItem, kind: String, r: Rect2, col: Color, w: float) -> void:
		var c := r.get_center()
		var s := minf(r.size.x, r.size.y) * 0.5
		match kind:
			"play":
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.62, -0.78) * s, c + Vector2(0.86, 0) * s, c + Vector2(-0.62, 0.78) * s]), col)
			"plus":
				ci.draw_line(c + Vector2(-0.8, 0) * s, c + Vector2(0.8, 0) * s, col, w * 1.1, true)
				ci.draw_line(c + Vector2(0, -0.8) * s, c + Vector2(0, 0.8) * s, col, w * 1.1, true)
			"folder":
				var o := r.position
				var e := r.end
				ci.draw_polyline(PackedVector2Array([Vector2(o.x, e.y - 0.08 * r.size.y), Vector2(o.x, o.y + 0.12 * r.size.y),
					Vector2(o.x + 0.36 * r.size.x, o.y + 0.12 * r.size.y), Vector2(o.x + 0.46 * r.size.x, o.y + 0.26 * r.size.y),
					Vector2(e.x, o.y + 0.26 * r.size.y), Vector2(e.x, e.y - 0.08 * r.size.y), Vector2(o.x, e.y - 0.08 * r.size.y)]), col, w, true)
				ci.draw_line(Vector2(o.x, o.y + 0.42 * r.size.y), Vector2(e.x, o.y + 0.42 * r.size.y), col, w * 0.8, true)
			"gear":
				ci.draw_arc(c, s * 0.62, 0, TAU, 28, col, w, true)
				ci.draw_arc(c, s * 0.24, 0, TAU, 16, col, w * 0.9, true)
				for i in 8:
					var d := Vector2.from_angle(TAU * i / 8.0)
					ci.draw_line(c + d * s * 0.62, c + d * s * 0.95, col, w * 1.6, false)
			"power":
				ci.draw_arc(c, s * 0.78, deg_to_rad(-55), deg_to_rad(235), 30, col, w * 1.1, true)
				ci.draw_line(c + Vector2(0, -0.95) * s, c + Vector2(0, -0.1) * s, col, w * 1.1, true)
