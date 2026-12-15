class_name SaveCard
extends Control

## One save on the save/load screen (ui/save_menu/save_screen.gd): the
## place's picture on the left, cropped to fill a strip with cut corners;
## on the right its icon, the save's name, the day, when it was saved and
## how long had been played. Glows when selected. Sizes scale with `k`.

signal chosen(card: SaveCard)

const AMBER := Color(1.0, 0.6, 0.13)
const AMBER_HI := Color(1.0, 0.78, 0.38)
const TEXT := Color(1.0, 0.82, 0.55)
const TEXT_HI := Color(1.0, 0.9, 0.7)
const CARD_BG := Color(0.16, 0.07, 0.015, 0.96)
const HEIGHT := 106.0

## From GameState.list_saves(), or for an empty slot: empty = true.
var info: Dictionary
var k := 1.0
## The name is hidden while it's being renamed (a text box sits over it).
var hide_name := false
var _font: Font
var _bold: Font
var _tex: Texture2D


func setup(save_info: Dictionary, scale: float, font: Font, bold: Font) -> void:
	info = save_info
	k = scale
	_font = font
	_bold = bold
	var img := String((info["place"] as Dictionary).get("image", ""))
	_tex = load(img) if not img.is_empty() and ResourceLoader.exists(img) else null
	custom_minimum_size = Vector2(0, HEIGHT * k)
	focus_mode = Control.FOCUS_ALL
	# Wheel scrolling passes up to the list.
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	if is_empty():
		# Only selectable when there's something to do with it (saving).
		focus_mode = Control.FOCUS_ALL if info.get("selectable", false) else Control.FOCUS_NONE


## An empty slot: a translucent outline to save into.
func is_empty() -> bool:
	return info.get("empty", false)


func is_current() -> bool:
	return info.get("current", false)


func image_width() -> float:
	return size.x * 0.6


## Where the name is drawn (and the rename box goes).
func name_rect() -> Rect2:
	var x0 := image_width() + 14 * k
	return Rect2(x0 + 34 * k, 8 * k, size.x - x0 - 48 * k, 28 * k)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		grab_focus()
		accept_event()
		if mb.double_click:
			chosen.emit(self)


func _draw() -> void:
	var on := has_focus()
	var cut := 12 * k
	var outer := ChamferStyle.points(Rect2(Vector2.ZERO, size).grow(-2 * k), Vector4(cut, cut * 0.6, cut, cut * 0.6))
	if is_empty():
		_draw_empty(outer, on)
		return
	draw_colored_polygon(outer, CARD_BG)
	_draw_picture(on)
	_draw_info()
	var loop := ChamferStyle.closed(outer)
	if on:
		draw_polyline(loop, Color(AMBER_HI, 0.12), 8 * k, true)
		draw_polyline(loop, Color(AMBER_HI, 0.3), 4 * k, true)
		draw_polyline(loop, AMBER_HI, 2.0 * k, true)
	else:
		draw_polyline(loop, Color(AMBER, 0.6), 1.3 * k, true)


## An empty slot: see-through, a faint outline and "Empty Slot"; when it's
## selected for saving, brighter, with "Save here".
func _draw_empty(outer: PackedVector2Array, on: bool) -> void:
	draw_colored_polygon(outer, Color(AMBER, 0.07 if on else 0.035))
	var m := 5 * k
	var ir := Rect2(m, m, image_width() - m, size.y - 2 * m)
	var pts := ChamferStyle.points(ir, Vector4(10 * k, 0, 18 * k, 0))
	draw_colored_polygon(pts, Color(AMBER, 0.05 if on else 0.025))
	draw_polyline(ChamferStyle.closed(pts), Color(AMBER, 0.3 if on else 0.14), 1.0 * k, true)
	var fs := int(round(17 * k))
	var label := "+  SAVE HERE" if on else "EMPTY SLOT"
	var tw := _bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var c := ir.get_center()
	draw_string(_bold, Vector2(c.x - tw * 0.5, c.y + fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(AMBER_HI, 0.85 if on else 0.3))
	var x0 := image_width() + 14 * k
	_text(_font, "Empty Slot", Vector2(x0 + 6 * k, 36 * k), 20, Color(TEXT, 0.6 if on else 0.28), size.x - x0 - 20 * k)
	draw_line(Vector2(x0, 59 * k), Vector2(size.x - 16 * k, 59 * k), Color(AMBER, 0.2), maxf(1.0, k))
	_text(_font, "—", Vector2(x0 + 6 * k, 86 * k), 16, Color(TEXT, 0.25), 40 * k)
	var loop := ChamferStyle.closed(outer)
	if on:
		draw_polyline(loop, Color(AMBER_HI, 0.15), 6 * k, true)
		draw_polyline(loop, Color(AMBER_HI, 0.8), 1.6 * k, true)
	else:
		draw_polyline(loop, Color(AMBER, 0.25), 1.1 * k, true)


func _draw_picture(on: bool) -> void:
	var m := 5 * k
	var ir := Rect2(m, m, image_width() - m, size.y - 2 * m)
	var pts := ChamferStyle.points(ir, Vector4(10 * k, 0, 18 * k, 0))
	if _tex:
		var shade := Color.WHITE if on else Color(0.8, 0.76, 0.72)
		draw_polygon(pts, PackedColorArray([shade]), _cover_uvs(pts, ir, _tex.get_size()), _tex)
	else:
		draw_colored_polygon(pts, Color(0.25, 0.11, 0.02))
		var s := 40 * k
		SaveIcons.draw(self, "compass", Rect2(ir.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), Color(AMBER, 0.45), 2 * k)
	draw_polyline(ChamferStyle.closed(pts), Color(AMBER, 0.5 if on else 0.28), 1.2 * k, true)
	var tab := "CURRENT" if is_current() else ""
	if tab.is_empty():
		return
	var fs := int(13 * k)
	var tw := _bold.get_string_size(tab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 30 * k
	var th := 21 * k
	var x1 := ir.end.x
	var tp := PackedVector2Array([Vector2(x1 - tw, m), Vector2(x1, m), Vector2(x1, m + th), Vector2(x1 - tw + 14 * k, m + th)])
	draw_colored_polygon(tp, Color(0.3, 0.13, 0.02, 0.95))
	draw_polyline(ChamferStyle.closed(tp), AMBER_HI, 1.2 * k, true)
	draw_string(_bold, Vector2(x1 - tw + 18 * k, m + th - 5 * k), tab, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, AMBER_HI)


func _draw_info() -> void:
	var x0 := image_width() + 14 * k
	var place: Dictionary = info["place"]
	SaveIcons.draw(self, String(place.get("icon", "compass")), Rect2(x0 - 2 * k, 12 * k, 32 * k, 22 * k), AMBER_HI, 2 * k)
	var nr := name_rect()
	if not hide_name:
		_text(_bold, String(info["name"]), Vector2(nr.position.x, 30 * k), 22, TEXT_HI, nr.size.x)
	var sub := "Day %d" % int(info["day"])
	_text(_font, sub, Vector2(nr.position.x, 50 * k), 16, AMBER, nr.size.x)
	draw_line(Vector2(x0, 59 * k), Vector2(size.x - 16 * k, 59 * k), Color(AMBER, 0.5), maxf(1.0, k))
	var when := SaveIcons.nice_when(String(info["saved_at"]))
	var w := size.x - x0 - 46 * k
	SaveIcons.draw(self, "calendar", Rect2(x0 + 4 * k, 67 * k, 15 * k, 15 * k), AMBER_HI, 1.3 * k)
	_text(_font, "%s    %s" % [when[0], when[1]], Vector2(x0 + 30 * k, 80 * k), 15, TEXT, w)
	SaveIcons.draw(self, "clock", Rect2(x0 + 4 * k, 86 * k, 15 * k, 15 * k), AMBER_HI, 1.3 * k)
	_text(_font, SaveIcons.nice_play(float(info["play_time"])), Vector2(x0 + 30 * k, 99 * k), 15, TEXT, w)


## Draws one line of text, shortened with "…" to fit `max_w`.
func _text(font: Font, s: String, pos: Vector2, size_px: float, col: Color, max_w: float) -> void:
	var fs := int(round(size_px * k))
	while s.length() > 1 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		s = s.left(s.length() - 2) + "…"
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## UVs that crop a texture to fill `r` (like "cover"), keeping its middle.
static func _cover_uvs(pts: PackedVector2Array, r: Rect2, tex_size: Vector2) -> PackedVector2Array:
	var ta := tex_size.x / tex_size.y
	var ra := r.size.x / r.size.y
	var uw := 1.0
	var vh := 1.0
	if ta > ra:
		uw = ra / ta
	else:
		vh = ta / ra
	var uvs := PackedVector2Array()
	for p in pts:
		var q := (p - r.position) / r.size
		uvs.append(Vector2((1.0 - uw) * 0.5 + q.x * uw, (1.0 - vh) * 0.5 + q.y * vh))
	return uvs
