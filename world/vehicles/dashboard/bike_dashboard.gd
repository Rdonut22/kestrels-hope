class_name BikeDashboard
extends Control

## The hoverbike's onboard display: an amber phosphor dashboard, drawn in a
## SubViewport by bike_screen.gd onto the console's screen. Presentation
## only: the vehicle fills in a BikeTelemetry each frame (show_telemetry()), and
## the dashboard works out its state from it.
##
## Layout (in DESIGN pixels, the user's 1600x900 frame, art/
## dashboard_frame.png, its message box shortened to the right side in
## dashboard_frame_short_bar.png): a header (system name, status), speed on the left,
## charge / range / condition on the right, and a message bar along the
## bottom. Readouts the vehicle has no data for show dashes.
##
## States, most important first (the message bar shows the top one; the
## rest of the layout never moves): BATTERY DEPLETED, CRITICAL POWER,
## SYSTEM OVERHEATING, REPAIR REQUIRED, LOW BATTERY, any alert pushed with
## push_alert() (weather and such, later), BATTERY CHARGING, CHARGE
## COMPLETE, STARTING UP; in normal running the bar is left empty.

signal state_changed(state: StringName)

const DESIGN := Vector2(1600, 900)
const ART := "res://world/vehicles/dashboard/art/"
const FONT := "res://ui/fonts/0xProto-Regular.ttf"
const FONT_BOLD := "res://ui/fonts/0xProto-Bold.ttf"

@export_group("Thresholds")
## Charge (0..1) at or below which LOW BATTERY shows.
@export var low_battery := 0.25
## ... and CRITICAL POWER.
@export var critical_battery := 0.1
## Charge at or above which charging reads CHARGE COMPLETE.
@export var full_charge := 0.995
## Condition (0..1) at or below which REPAIR REQUIRED shows.
@export var repair_below := 0.35
@export_group("Colours")
@export var amber := Color(1.0, 0.65, 0.13)
@export var amber_dim := Color(1.0, 0.65, 0.13, 0.4)
@export var critical := Color(1.0, 0.24, 0.14)
@export_group("Animation")
## How quickly the speed readout follows the real speed (per second).
@export var speed_follow := 9.0
## Seconds for a new message to type itself out.
@export var message_type_time := 0.35
## Seconds a changed readout or message glows brighter, once.
@export var change_pulse := 0.6
## Seconds for one sweep of the charging animation.
@export var charge_sweep := 1.6

const BATTERY_SEGMENTS := 9
const CONDITION_SEGMENTS := 7
const RING_SHADER := preload("res://world/vehicles/dashboard/speed_ring.gdshader")
const RING_SIZE := Vector2(713, 656)     # the ring art (440 x 405), scaled

## Message kinds: the icon and colour of the bar.
enum Kind { OK, INFO, WARNING, CRITICAL, HEAT }

var state: StringName = &""          # set from the first readings

var _font: FontFile
var _bold: FontFile
var _speed_shown := 0.0
var _t := 0.0
var _pulse := 0.0                 # 1 just changed .. 0
var _typed := 1.0                 # 0..1 of the message shown
var _alerts := {}                 # id -> [text, priority, kind]
var _boot := 1.0                  # 0 just powered on .. 1 booted

var _status: Label
var _status_block: ColorRect
var _speed_digits: Label
var _ring: TextureRect
var _charge_value: Label
var _charge_icon: TextureRect
var _battery_segs: Array[TextureRect] = []
var _range_value: Label
var _cond_value: Label
var _cond_segs: Array[TextureRect] = []
var _cond_icon: TextureRect
var _battery_box: Panel           # outlines a meter that needs attention
var _cond_box: Panel
var _msg: Label
var _msg_icon: TextureRect
var _msg_stripes: TextureRect
var _msg_div: ColorRect
var _msg_text := ""
var _msg_kind: int = Kind.OK
var _tex := {}


func _ready() -> void:
	size = DESIGN
	custom_minimum_size = DESIGN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = load(FONT) if ResourceLoader.exists(FONT) else null
	_bold = load(FONT_BOLD) if ResourceLoader.exists(FONT_BOLD) else _font
	for n in ["dashboard_frame_short_bar", "battery_segment_active", "battery_segment_inactive", "condition_segment_active",
			"condition_segment_inactive", "speed_ring", "hazard_stripes",
			"icon_charge", "icon_condition", "icon_range", "icon_system", "icon_ok", "icon_warning", "icon_critical",
			"icon_temperature"]:
		_tex[n] = load(ART + n + ".png")
	_build()
	show_telemetry(BikeTelemetry.new())


# ------------------------------------------------------------ public

## The vehicle's readings, every frame it's on.
func show_telemetry(t: BikeTelemetry) -> void:
	_speed_target = absf(t.speed_kmh)
	_top = maxf(t.top_kmh, 1.0)
	_last = t
	_apply_state(_resolve(t))
	_status.text = "ONLINE" if t.powered and not t.starting else ("BOOTING" if t.powered else "OFFLINE")
	# Charge.
	if t.has_charge():
		_charge_value.text = "%d%%" % roundi(t.charge * 100.0)
	else:
		_charge_value.text = "--%"
	_range_value.text = ("%05.1f KM" % t.range_km) if t.has_range() else "---.- KM"
	_cond_value.text = ("%d%%" % roundi(t.condition * 100.0)) if t.has_condition() else "--%"


## A message from outside the vehicle (weather, terrain, later): shown
## when nothing more important is. Higher priority wins; the built-in
## states sit at 100 (critical) .. 10 (nominal).
func push_alert(id: StringName, text: String, priority := 50, kind: int = Kind.WARNING) -> void:
	_alerts[id] = [text.to_upper(), priority, kind]


func clear_alert(id: StringName) -> void:
	_alerts.erase(id)


## The vehicle has just powered on: the readouts count in.
func boot() -> void:
	_boot = 0.0
	_typed = 0.0


# ------------------------------------------------------------ state

var _speed_target := 0.0
var _top := 72.0
var _last: BikeTelemetry


## The most important thing to say: [state, text, priority, kind].
func _resolve(t: BikeTelemetry) -> Array:
	var c: Array = [&"nominal", "", 10, Kind.OK]
	var options: Array = []
	if t.has_charge():
		if t.charge <= 0.0:
			options.append([&"depleted", "BATTERY DEPLETED", 100, Kind.CRITICAL])
		elif t.charge <= critical_battery:
			options.append([&"critical_power", "CRITICAL POWER", 90, Kind.CRITICAL])
		elif t.charge <= low_battery and not t.charging:
			options.append([&"low_battery", "LOW BATTERY", 60, Kind.WARNING])
		if t.charging:
			if t.charge >= full_charge:
				options.append([&"charged", "CHARGE COMPLETE", 30, Kind.OK])
			else:
				options.append([&"charging", "BATTERY CHARGING", 35, Kind.INFO])
	if t.overheating:
		options.append([&"overheating", "SYSTEM OVERHEATING", 80, Kind.HEAT])
	if t.has_condition() and t.condition <= repair_below:
		options.append([&"damaged", "REPAIR REQUIRED", 70, Kind.WARNING])
	if t.powered and t.starting:
		options.append([&"starting", "STARTING UP", 20, Kind.INFO])
	for id in _alerts:
		var a: Array = _alerts[id]
		options.append([StringName(id), a[0], a[1], a[2]])
	for o: Array in options:
		if int(o[2]) > int(c[2]):
			c = o
	return c


func _apply_state(c: Array) -> void:
	if c[0] == state and _msg_text == c[1]:
		return
	state = c[0]
	_msg_text = c[1]
	_msg_kind = c[3]
	_typed = 0.0
	_pulse = 1.0
	var icon := "icon_ok"
	match _msg_kind:
		Kind.WARNING:
			icon = "icon_warning"
		Kind.CRITICAL:
			icon = "icon_critical"
		Kind.HEAT:
			icon = "icon_temperature"
		Kind.INFO:
			icon = "icon_system"
	_msg_icon.texture = _tex[icon]
	_msg_icon.visible = _msg_text != ""
	_msg_div.visible = _msg_text != ""
	_msg_stripes.visible = _msg_kind in [Kind.WARNING, Kind.CRITICAL, Kind.HEAT]
	state_changed.emit(state)


# ------------------------------------------------------------ frame

func _process(delta: float) -> void:
	_t += delta
	_boot = minf(_boot + delta / 1.2, 1.0)
	_pulse = maxf(_pulse - delta / maxf(change_pulse, 0.01), 0.0)
	_typed = minf(_typed + delta / maxf(message_type_time, 0.01), 1.0)
	# Speed: follows smoothly; the digits count up from zero on boot.
	_speed_shown = lerpf(_speed_shown, _speed_target, clampf(delta * speed_follow, 0.0, 1.0))
	var shown := _speed_shown * smoothstep(0.3, 1.0, _boot)
	_speed_digits.text = "%03d" % clampi(roundi(shown), 0, 999)
	(_ring.material as ShaderMaterial).set_shader_parameter("fill", clampf(shown / _top, 0.0, 1.0))
	_draw_battery()
	_draw_condition()
	# The message bar: types out, glows once when it changes.
	var n := ceili(_msg_text.length() * _typed)
	_msg.text = _msg_text.substr(0, n)
	var col := critical if _msg_kind == Kind.CRITICAL else amber
	_msg.add_theme_color_override("font_color", col.lightened(0.35 * _pulse))
	_msg.add_theme_color_override("font_outline_color", col.lightened(0.35 * _pulse))
	_msg_icon.modulate = Color(1, 1, 1, 0.75 + 0.25 * _pulse) if _msg_kind != Kind.CRITICAL else Color.WHITE
	_msg_stripes.modulate = _tint(col) * Color(1, 1, 1, 0.55 + 0.3 * _pulse)


func _draw_battery() -> void:
	var t := _last
	var red := t != null and t.has_charge() and t.charge <= critical_battery
	var warn := t != null and t.has_charge() and t.charge <= low_battery
	var lit := 0
	if t != null and t.has_charge():
		lit = ceili(clampf(t.charge, 0.0, 1.0) * BATTERY_SEGMENTS - 0.05)
		if t.charging and t.charge < full_charge:
			# Charging: a sweep runs up from the charge level to full.
			var sweep := fmod(_t / maxf(charge_sweep, 0.1), 1.0)
			lit = lit + int(sweep * (BATTERY_SEGMENTS - lit + 1))
	lit = mini(lit, BATTERY_SEGMENTS) if _boot >= 1.0 else int(lit * _boot)
	var tint := _tint(critical) if red else Color.WHITE
	for i in BATTERY_SEGMENTS:
		_battery_segs[i].texture = _tex["battery_segment_active" if i < lit else "battery_segment_inactive"]
		_battery_segs[i].modulate = tint
	_charge_value.add_theme_color_override("font_color", critical if red else (amber if t != null and t.has_charge() else amber_dim))
	_charge_value.add_theme_color_override("font_outline_color", critical if red else (amber if t != null and t.has_charge() else amber_dim))
	_charge_icon.modulate = _tint(critical) if red else (Color(1, 1, 1, 1.0 if warn else 0.85))
	_battery_box.visible = warn
	_box_colour(_battery_box, critical if red else amber)


func _draw_condition() -> void:
	var t := _last
	var lit := 0
	var bad := false
	if t != null and t.has_condition():
		lit = ceili(clampf(t.condition, 0.0, 1.0) * CONDITION_SEGMENTS - 0.05)
		bad = t.condition <= repair_below
	lit = lit if _boot >= 1.0 else int(lit * _boot)
	for i in CONDITION_SEGMENTS:
		_cond_segs[i].texture = _tex["condition_segment_active" if i < lit else "condition_segment_inactive"]
	var on := t != null and t.has_condition()
	_cond_value.add_theme_color_override("font_color", amber if on else amber_dim)
	_cond_value.add_theme_color_override("font_outline_color", amber if on else amber_dim)
	_cond_icon.modulate = Color(1, 1, 1, 1.0 if bad else 0.85)
	_cond_box.visible = bad


## The art is amber: a modulate that turns it `c`.
func _tint(c: Color) -> Color:
	var base := Color(1.0, 165.0 / 255.0, 32.0 / 255.0)
	return Color(c.r / base.r, c.g / base.g, c.b / base.b, c.a)


# ------------------------------------------------------------ building

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 1)
	bg.size = DESIGN
	add_child(bg)
	_image("dashboard_frame_short_bar", Vector2.ZERO, DESIGN)
	# Header.
	_image("icon_system", Vector2(92, 70), Vector2(48, 46))
	_label("HVR-BIKE // SYS v3.7", Vector2(160, 56), 60, amber)
	_status = _label("ONLINE", Vector2(1110, 56), 60, amber, 300, HORIZONTAL_ALIGNMENT_RIGHT)
	_status_block = ColorRect.new()
	_status_block.color = amber
	_status_block.position = Vector2(1432, 80)
	_status_block.size = Vector2(34, 34)
	add_child(_status_block)
	# Speed.
	# The speedometer: the ring's ticks light round with the speed, the
	# digits in its middle.
	_ring = _image("speed_ring", Vector2(62, 170), RING_SIZE)
	var rm := ShaderMaterial.new()
	rm.shader = RING_SHADER
	rm.set_shader_parameter("aspect", RING_SIZE.x / RING_SIZE.y)
	_ring.material = rm
	_speed_digits = _label("000", Vector2(62, 356), 204, amber, RING_SIZE.x, HORIZONTAL_ALIGNMENT_CENTER, 0, 0, true)
	_label("KM/H", Vector2(62, 610), 62, amber, RING_SIZE.x, HORIZONTAL_ALIGNMENT_CENTER)
	# Charge.
	_charge_icon = _image("icon_charge", Vector2(1128, 176), Vector2(44, 60))
	_label("CHARGE", Vector2(838, 168), 66, amber)
	for i in BATTERY_SEGMENTS:
		_battery_segs.append(_image("battery_segment_inactive", Vector2(840 + i * 48, 276), Vector2(44, 38)))
	_battery_box = _outline(Rect2(826, 263, BATTERY_SEGMENTS * 48 + 22, 58), amber)
	_charge_value = _label("--%", Vector2(1296, 234), 84, amber, 240, HORIZONTAL_ALIGNMENT_RIGHT, 0, 0, true)
	# Range.
	_image("icon_range", Vector2(838, 406), Vector2(41, 39))
	_label("RANGE", Vector2(894, 372), 66, amber)
	_range_value = _label("---.- KM", Vector2(1110, 368), 72, amber, 420, HORIZONTAL_ALIGNMENT_RIGHT, 0, 0, true)
	# Condition.
	_cond_icon = _image("icon_condition", Vector2(838, 518), Vector2(50, 48))
	_label("CONDITION", Vector2(900, 486), 66, amber)
	_cond_value = _label("--%", Vector2(1270, 482), 72, amber, 260, HORIZONTAL_ALIGNMENT_RIGHT, 0, 0, true)
	for i in CONDITION_SEGMENTS:
		_cond_segs.append(_image("condition_segment_inactive", Vector2(838 + i * 97, 585), Vector2(104, 33)))
	_cond_box = _outline(Rect2(826, 575, CONDITION_SEGMENTS * 97 + 30, 53), amber)
	# The message bar.
	_msg_stripes = _image("hazard_stripes", Vector2(822, 680), Vector2(32, 130))
	_msg_icon = _image("icon_ok", Vector2(866, 710), Vector2(72, 72))
	_msg_div = ColorRect.new()
	_msg_div.color = Color(amber, 0.6)
	_msg_div.position = Vector2(950, 690)
	_msg_div.size = Vector2(3, 116)
	add_child(_msg_div)
	_msg = _label("", Vector2(968, 720), 46, amber, 556, HORIZONTAL_ALIGNMENT_LEFT, 0, 2, true)


## A thin box drawn around a meter (hidden until it needs attention).
func _outline(r: Rect2, col: Color) -> Panel:
	var p := Panel.new()
	p.position = r.position
	p.size = r.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	add_child(p)
	_box_colour(p, col)
	return p


func _box_colour(p: Panel, col: Color) -> void:
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	if sb == null or not p.has_theme_stylebox_override("panel"):
		sb = StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(0)
		p.add_theme_stylebox_override("panel", sb)
	sb.border_color = col


func _image(n: String, at: Vector2, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = _tex[n]
	r.position = at
	r.size = sz
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _label(text: String, at: Vector2, px: int, col: Color, width := 0.0,
		align := HORIZONTAL_ALIGNMENT_LEFT, weight := 0, spacing := 1, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.position = at
	if width > 0.0:
		l.size = Vector2(width, px * 1.1)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := _bold if bold else _font
	if face:
		var fv := FontVariation.new()
		fv.base_font = face
		fv.spacing_glyph = spacing
		l.add_theme_font_override("font", fv)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	# An optional outline in the same colour, to make a face heavier.
	l.add_theme_constant_override("outline_size", weight)
	l.add_theme_color_override("font_outline_color", col)
	add_child(l)
	return l
