class_name TitleArtMenu
extends Control

## The title screen as the user's painting (title_art.webp): Gana on the
## cliff by the Great Ring, beside a terminal whose screen shows the menu.
## The picture is shown as it is, filling the screen (cropped at the edges
## to keep its shape), and the five buttons drawn on the terminal's screen
## are live: hovering or moving to one lights it (an amber glow traced
## round its drawn outline), clicking or Enter picks it. A button that
## can't be used is dimmed.
##
## Same use as TitleMenu (ui/title_menu/title_menu.gd):
##   items = [[id, text, icon, enabled], ...] in the picture's order
##   (continue, new, load, settings, quit); chosen(id); light(id); locked.

signal chosen(id: String)

const ART := "res://ui/title_menu/title_art.webp"
## The picture's own size, which BUTTONS are measured in.
const ART_SIZE := Vector2(1670, 941)
## Each drawn button's corners on the terminal's screen (top-left,
## top-right, bottom-right, bottom-left, in the picture's pixels): the
## screen is turned a little, so they're not rectangles.
const BUTTONS := {
	"continue": [Vector2(251, 317.5), Vector2(657.5, 356), Vector2(657.5, 402.5), Vector2(251, 380)],
	"new": [Vector2(252.5, 392.5), Vector2(659, 420), Vector2(659, 462.5), Vector2(252.5, 447.5)],
	"load": [Vector2(254, 462.5), Vector2(661, 477.5), Vector2(661, 520), Vector2(254, 520)],
	"settings": [Vector2(255, 532.5), Vector2(664, 535), Vector2(664, 590), Vector2(255, 592.5)],
	"quit": [Vector2(257.5, 602.5), Vector2(670, 592.5), Vector2(670, 650), Vector2(257.5, 662.5)],
}
const GLOW := Color(1.0, 0.66, 0.2)

var items: Array = []
var locked := false

var _art: TextureRect
var _glow: Control
var _dim: Control
var _ids: Array[String] = []
var _enabled := {}
var _hot := -1
var _scale := 1.0
var _offset := Vector2.ZERO
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_art = TextureRect.new()
	_art.texture = load(ART)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	# Dimming the buttons that can't be used, over the picture.
	_dim = Control.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.draw.connect(_draw_dim)
	add_child(_dim)
	# The glow, added on top of the picture (light, not paint).
	_glow = Control.new()
	_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	for it in items:
		if BUTTONS.has(it[0]):
			_ids.append(it[0])
			_enabled[it[0]] = bool(it[3])
	_hot = _first_enabled()
	resized.connect(_fit)
	_fit()


## Light the button with this id.
func light(id: String) -> void:
	var i := _ids.find(id)
	if i >= 0:
		_hot = i
		queue_redraw()
		_glow.queue_redraw()


## Kept for menu.gd (TitleMenu has a link at the foot of its panel): here
## the preview is a small link in the bottom corner.
func add_link(text: String, on_press: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", load("res://ui/fonts/0xProto-Regular.ttf"))
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", Color(1.0, 0.88, 0.66, 0.4))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.8, 0.36))
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.grow_vertical = Control.GROW_DIRECTION_BEGIN
	b.pressed.connect(func() -> void:
		if not locked:
			on_press.call())
	add_child(b)


func _first_enabled() -> int:
	for i in _ids.size():
		if _enabled[_ids[i]]:
			return i
	return -1


## Where the picture lands on screen (covering it, centred).
func _fit() -> void:
	_scale = maxf(size.x / ART_SIZE.x, size.y / ART_SIZE.y)
	_offset = (size - ART_SIZE * _scale) * 0.5
	if _dim:
		_dim.queue_redraw()
	if _glow:
		_glow.queue_redraw()


func _to_screen(p: Vector2) -> Vector2:
	return _offset + p * _scale


## A button's outline on screen: its corner quad, with the ends cut the way
## the drawn buttons' are.
func _outline(id: String) -> PackedVector2Array:
	var q: Array = BUTTONS[id]
	var tl: Vector2 = q[0]
	var tr: Vector2 = q[1]
	var br: Vector2 = q[2]
	var bl: Vector2 = q[3]
	var pts := PackedVector2Array()
	var cut := 0.028
	var ends := 0.3
	for p in [tl.lerp(tr, cut), tr.lerp(tl, cut), tr.lerp(br, ends), br.lerp(tr, ends), br.lerp(bl, cut),
			bl.lerp(br, cut), bl.lerp(tl, ends), tl.lerp(bl, ends)]:
		pts.append(_to_screen(p))
	return pts


func _hit(pos: Vector2) -> int:
	for i in _ids.size():
		if Geometry2D.is_point_in_polygon(pos, _outline(_ids[i])):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if locked:
		return
	var mm := event as InputEventMouseMotion
	if mm:
		var i := _hit(mm.position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if i >= 0 and _enabled[_ids[i]] else Control.CURSOR_ARROW
		if i >= 0 and _enabled[_ids[i]] and i != _hot:
			_hot = i
			queue_redraw()
			_glow.queue_redraw()
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var i := _hit(mb.position)
		if i >= 0 and _enabled[_ids[i]]:
			_hot = i
			chosen.emit(_ids[i])
			accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if locked or not is_visible_in_tree():
		return
	var step := 0
	if event.is_action_pressed("ui_down"):
		step = 1
	elif event.is_action_pressed("ui_up"):
		step = -1
	elif event.is_action_pressed("ui_accept"):
		if _hot >= 0 and _enabled[_ids[_hot]]:
			chosen.emit(_ids[_hot])
		get_viewport().set_input_as_handled()
		return
	if step == 0 or _ids.is_empty():
		return
	var i := _hot
	for n in _ids.size():
		i = posmod(i + step, _ids.size())
		if _enabled[_ids[i]]:
			_hot = i
			break
	queue_redraw()
	_glow.queue_redraw()
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta
	# A slow breathing glow on the lit button.
	if _hot >= 0:
		_glow.queue_redraw()


## Dimming the buttons that can't be used (over the picture, under the glow).
func _draw_dim() -> void:
	for id in _ids:
		if not _enabled[id]:
			_dim.draw_colored_polygon(_outline(id), Color(0.05, 0.03, 0.02, 0.62))


func _draw_glow() -> void:
	if _hot < 0 or locked:
		return
	var pts := _outline(_ids[_hot])
	var loop := pts.duplicate()
	loop.append(pts[0])
	var pulse := 0.85 + 0.15 * sin(_t * 2.6)
	var k := _scale
	_glow.draw_colored_polygon(pts, Color(GLOW * 0.22 * pulse, 1.0))
	for g in [[14.0, 0.06], [8.0, 0.12], [4.0, 0.25]]:
		_glow.draw_polyline(loop, Color(GLOW * float(g[1]) * pulse, 1.0), float(g[0]) * k, true)
	_glow.draw_polyline(loop, Color(GLOW * 0.75 * pulse, 1.0), 2.0 * k, true)
