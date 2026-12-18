class_name LeverHint
extends Control

## The "MOVE LEVER" panel (the user's mockup, December 2026): shown at the
## bottom of the screen while Gana looks at or holds the cockpit throttle
## (interactables/pilot_seat.gd). Everything is drawn here, no image files:
##
##   /// MOVE LEVER
##   [E]  +  [W]   |   lever icon
##   HOLD    TAP (REPEATED)
##
## It reacts to what you do: E lights up while it's held, W flashes on each
## tap, the chevrons over W climb, and the lever in the icon stands where the
## real one is (a dashed ghost at rest, a dashed arrow up to the stop). On a
## controller the keys read RT and L-stick up.
##
## Sizes are in design units (the panel is 585 x 190), scaled with the
## window's height.

const SIZE := Vector2(585, 190)
const FILL := Color(0.16, 0.18, 0.2, 0.93)
const KEY_FILL := Color(0.12, 0.135, 0.15, 0.96)
const LINE := Color(0.84, 0.88, 0.92)
const TEXT := Color(0.86, 0.89, 0.92)
const DIM := Color(0.62, 0.66, 0.7)
## The icon lever's angle from upright (radians, + leans right): at rest and
## at the top stop.
const ICON_REST := -0.62
const ICON_FULL := 0.42

var _font: Font
var _alpha := 0.0
var _shown := false
var _holding := false
var _throttle := 0.0
var _tap := 0.0      # 1 just tapped, fading to 0
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Avenir Next", "Montserrat", "Helvetica Neue", "Arial"])
	f.font_weight = 600
	_font = f
	modulate.a = 0.0
	get_viewport().size_changed.connect(_place)
	_place()


## Show or hide it (it fades).
func show_hint(on: bool) -> void:
	_shown = on


## What the player is doing: holding the lever, and where it stands (0..1).
func set_state(holding: bool, throttle: float) -> void:
	_holding = holding
	_throttle = throttle


## A tap of W landed.
func tap() -> void:
	_tap = 1.0


func _place() -> void:
	var vs := get_viewport_rect().size
	var k := _k()
	size = SIZE * k
	position = Vector2((vs.x - size.x) * 0.5, vs.y - size.y - 70.0 * k)


func _k() -> float:
	return get_viewport_rect().size.y / 1080.0 * 0.95


func _process(delta: float) -> void:
	_t += delta
	_alpha = move_toward(_alpha, 1.0 if _shown else 0.0, delta / 0.18)
	modulate.a = _alpha
	visible = _alpha > 0.0
	_tap = maxf(_tap - delta * 5.0, 0.0)
	if visible:
		queue_redraw()


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var k := _k()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	_frame()
	_title()
	var pad := Gamepad.using_pad
	var e_lit := 1.0 if _holding else 0.0
	_key(Vector2(118, 102), "RT" if pad else "E", e_lit)
	_caption(Vector2(118, 162), "HOLD")
	_text_centered(Vector2(200, 112), "+", 30, TEXT)
	_key(Vector2(282, 102), "L↑" if pad else "W", _tap)
	_caption(Vector2(282, 162), "FLICK UP (REPEATED)" if pad else "TAP (REPEATED)")
	_chevrons(Vector2(282, 52))
	draw_line(Vector2(372, 60), Vector2(372, 172), Color(LINE, 0.45), 1.5, true)
	_lever_icon(Vector2(478, 150))


## The panel: cut corners, a raised title tab top-left, an inner frame and
## small brackets on the sides.
func _frame() -> void:
	var outer := PackedVector2Array([Vector2(12, 0), Vector2(232, 0), Vector2(254, 22), Vector2(566, 22),
		Vector2(585, 41), Vector2(585, 168), Vector2(563, 190), Vector2(22, 190), Vector2(0, 168), Vector2(0, 12)])
	draw_colored_polygon(outer, FILL)
	var loop := outer.duplicate()
	loop.append(outer[0])
	# A soft glow, then the line itself.
	draw_polyline(loop, Color(LINE, 0.12), 6.0, true)
	draw_polyline(loop, Color(LINE, 0.85), 1.6, true)
	var inner := PackedVector2Array([Vector2(22, 40), Vector2(556, 40), Vector2(570, 54), Vector2(570, 162),
		Vector2(556, 176), Vector2(30, 176), Vector2(14, 160), Vector2(14, 48), Vector2(22, 40)])
	draw_polyline(inner, Color(LINE, 0.22), 1.0, true)
	# Brackets on the side edges and an accent on the tab's slope.
	for x: float in [5.0, 580.0]:
		draw_line(Vector2(x, 72), Vector2(x, 140), Color(LINE, 0.55), 2.0, true)
	draw_line(Vector2(258, 30), Vector2(300, 30), Color(LINE, 0.35), 1.0, true)
	draw_line(Vector2(520, 30), Vector2(560, 30), Color(LINE, 0.6), 2.0, true)


## /// MOVE LEVER
func _title() -> void:
	for i in 3:
		var x := 18.0 + i * 9.0
		draw_colored_polygon(PackedVector2Array([Vector2(x + 6, 7), Vector2(x + 10, 7), Vector2(x + 4, 25), Vector2(x, 25)]),
			Color(TEXT, 0.9))
	draw_string(_font, Vector2(52, 25), "MOVE LEVER", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, TEXT)


## A keycap: rounded, outlined, glowing brighter when `lit` (0..1).
func _key(c: Vector2, label: String, lit: float) -> void:
	var r := Rect2(c - Vector2(37, 30), Vector2(74, 60))
	var glow := 0.18 + 0.5 * lit
	_round_rect(r.grow(4), Color(LINE, glow * 0.35), true)
	_round_rect(r, KEY_FILL.lerp(Color(0.3, 0.33, 0.36, 0.96), lit * 0.6), true)
	_round_rect(r, Color(LINE, 0.75 + 0.25 * lit), false, 2.0)
	_text_centered(c + Vector2(0, 12), label, 32 if label.length() <= 1 else 24, TEXT.lerp(Color.WHITE, lit))


func _caption(c: Vector2, text: String) -> void:
	_text_centered(c, text, 15, Color(TEXT, 0.92))


## Three chevrons over W, the brightest on top, climbing in a loop (faster
## while the lever's held).
func _chevrons(c: Vector2) -> void:
	var speed := 2.4 if _holding else 1.2
	for i in 3:
		var y := c.y - i * 9.0
		var phase := fposmod(_t * speed - i * 0.33, 1.0)
		var a := 0.25 + 0.65 * (1.0 - phase) * (0.5 + 0.5 * float(i) / 2.0)
		var pts := PackedVector2Array([Vector2(c.x - 16, y + 7), Vector2(c.x, y - 5), Vector2(c.x + 16, y + 7)])
		draw_polyline(pts, Color(LINE, a), 4.0, true)


## The lever on its mount: a dashed ghost pulled back, a dashed arrow up to
## the stop, and the lever where the real one stands.
func _lever_icon(base: Vector2) -> void:
	var pivot := base + Vector2(0, -16)
	# The mount: a hump on a base line.
	draw_line(base + Vector2(-70, 12), base + Vector2(70, 12), LINE, 2.0, true)
	var hump := PackedVector2Array([base + Vector2(-48, 12), base + Vector2(-38, 0)])
	for i in 13:
		var a := PI + PI * i / 12.0
		hump.append(pivot + Vector2(cos(a), sin(a)) * 26.0)
	hump.append(base + Vector2(38, 0))
	hump.append(base + Vector2(48, 12))
	draw_colored_polygon(hump, FILL)
	draw_polyline(hump, LINE, 2.0, true)
	# The ghost at rest.
	_lever_shape(pivot, ICON_REST, Color(LINE, 0.45), true)
	# The dashed arrow from the ghost's grip toward the stop.
	var r := 82.0
	var pts := PackedVector2Array()
	for i in 13:
		var a := lerpf(ICON_REST + 0.12, ICON_FULL - 0.08, i / 12.0) - PI * 0.5
		pts.append(pivot + Vector2(cos(a), sin(a)) * r)
	for i in range(0, pts.size() - 1, 2):
		draw_line(pts[i], pts[i + 1], Color(LINE, 0.85), 2.0, true)
	var tip := pts[pts.size() - 1]
	var dir := (tip - pts[pts.size() - 3]).normalized()
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([tip + dir * 8.0, tip - dir * 4.0 + side * 6.0, tip - dir * 4.0 - side * 6.0]), LINE)
	# The lever itself, where the real throttle stands.
	_lever_shape(pivot, lerpf(ICON_REST, ICON_FULL, _throttle), LINE, false)
	draw_circle(pivot, 5.0, LINE)


## A lever: a shaft from the pivot and a rounded grip at its end, at `angle`
## from upright. Dashed = an outline only, broken into dashes.
func _lever_shape(pivot: Vector2, angle: float, col: Color, dashed: bool) -> void:
	var up := Vector2(sin(angle), -cos(angle))
	var side := Vector2(-up.y, up.x)
	var shaft := PackedVector2Array([pivot + side * 4.5, pivot + side * 4.5 + up * 58.0,
		pivot - side * 4.5 + up * 58.0, pivot - side * 4.5])
	var g0 := pivot + up * 56.0
	var grip := PackedVector2Array([g0 + side * 9.0, g0 + side * 9.0 + up * 30.0, g0 + up * 34.0 + side * 6.0,
		g0 + up * 34.0 - side * 6.0, g0 - side * 9.0 + up * 30.0, g0 - side * 9.0])
	for shape in [shaft, grip]:
		var loop: PackedVector2Array = shape.duplicate()
		loop.append(shape[0])
		if dashed:
			_dashed(loop, col)
		else:
			draw_colored_polygon(shape, FILL)
			draw_polyline(loop, col, 2.0, true)


func _dashed(loop: PackedVector2Array, col: Color) -> void:
	for i in loop.size() - 1:
		var a := loop[i]
		var b := loop[i + 1]
		var n := maxi(int(a.distance_to(b) / 5.0), 1)
		for j in range(0, n, 2):
			draw_line(a.lerp(b, float(j) / n), a.lerp(b, minf(float(j + 1) / n, 1.0)), col, 1.6, true)


func _round_rect(r: Rect2, col: Color, filled: bool, width := 1.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(10)
	sb.anti_aliasing = true
	if filled:
		sb.bg_color = col
	else:
		sb.draw_center = false
		sb.border_color = col
		sb.set_border_width_all(int(ceil(width)))
	draw_style_box(sb, r)


func _text_centered(c: Vector2, text: String, font_size: int, col: Color) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(_font, Vector2(c.x - w * 0.5, c.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
