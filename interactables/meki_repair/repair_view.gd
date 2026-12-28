extends Control

## What's on screen during Meki's repair (meki_repair.gd): the scan's result
## on the right, a short line when a tool or part is missing, and the controls
## along the bottom, in the wrist terminal's amber. Nothing takes the mouse.

const AMBER := Color(1.0, 0.72, 0.28)
const PALE := Color(0.96, 0.92, 0.84)
const ALARM := Color(1.0, 0.36, 0.22)
const FONT := preload("res://ui/fonts/JetBrainsMono-Regular.ttf")
const BOLD := preload("res://ui/fonts/JetBrainsMono-Bold.ttf")

var _result: PanelContainer
var _notice: Label
var _hint: Label
var _tweens := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_result = PanelContainer.new()
	_result.name = "ScanResult"
	var box := ChamferStyle.new(Color(0.035, 0.024, 0.014, 0.84), Color(AMBER, 0.85), 1.5, Vector4(12, 4, 12, 4), 5.0)
	box.set_content_margin_all(22)
	_result.add_theme_stylebox_override("panel", box)
	_result.set_anchors_preset(PRESET_CENTER_RIGHT)
	_result.grow_horizontal = GROW_DIRECTION_BEGIN
	_result.grow_vertical = GROW_DIRECTION_BOTH
	_result.offset_right = -56
	_result.offset_left = -56
	_result.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_result)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 7)
	rows.mouse_filter = MOUSE_FILTER_IGNORE
	_result.add_child(rows)
	_row(rows, "SCAN RESULT", BOLD, 21, AMBER)
	var line := ColorRect.new()
	line.color = Color(AMBER, 0.5)
	line.custom_minimum_size = Vector2(300, 1)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	rows.add_child(line)
	_row(rows, "Power circuit interrupted.", FONT, 17, PALE)
	_row(rows, "Blown fuse detected.", BOLD, 17, ALARM)
	var said := _row(rows, "\u201cShould be easy enough to open the panel and replace it.\u201d", FONT, 15, Color(PALE, 0.8))
	said.autowrap_mode = TextServer.AUTOWRAP_WORD
	said.custom_minimum_size = Vector2(300, 0)
	_result.modulate.a = 0.0
	_notice = _line(-170, 19, AMBER)
	_notice.modulate.a = 0.0
	_hint = _line(-62, 15, Color(0.95, 0.92, 0.85, 0.8))


func _row(parent: Node, text: String, font: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _line(y: float, px: int, color: Color) -> Label:
	var l := _row(self, "", FONT, px, color)
	l.set_anchors_preset(PRESET_BOTTOM_WIDE)
	l.offset_top = y
	l.offset_bottom = y + 30
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


func _fade(what: Control, to: float, seconds: float, after := 0.0) -> void:
	if _tweens.has(what) and _tweens[what]:
		(_tweens[what] as Tween).kill()
	var tw := create_tween()
	_tweens[what] = tw
	if after > 0.0:
		tw.tween_interval(after)
	tw.tween_property(what, "modulate:a", to, seconds)


func show_result(on: bool, seconds := 0.4) -> void:
	_fade(_result, 1.0 if on else 0.0, seconds)


func result_shown() -> bool:
	return _result.modulate.a > 0.5


func notice(text: String, seconds := 2.0) -> void:
	_notice.text = text
	_fade(_notice, 1.0, 0.12)
	(_tweens[_notice] as Tween).tween_interval(seconds)
	(_tweens[_notice] as Tween).tween_property(_notice, "modulate:a", 0.0, 0.3)


func notice_text() -> String:
	return _notice.text if _notice.modulate.a > 0.05 else ""


func hint(text: String) -> void:
	_hint.text = text
