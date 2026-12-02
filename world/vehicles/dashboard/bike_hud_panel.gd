class_name BikeHudPanel
extends Node3D

## The hover bike's acrylic head-up panel, just above the console's screen
## (after the user's mockup): a pane of amber acrylic (#FFB617) with
## chamfered top corners, a power symbol and two light bars on the left, and
## the controls on the right (W with an arrow up, A and D with arrows to the
## sides). The keys light up while they're held; the power symbol lights up
## while the engine runs. Drawn in a SubViewport onto a see-through quad.
## Added by hoverbike.gd as a child of the console part (its frame: screen
## facing +Z, model units).

const AMBER := Color("#FFB617")
const FONT := "res://ui/fonts/0xProto-Bold.ttf"
## Its place on the console (model units): middle and size.
const CENTRE := Vector3(0.0, 1.0, 0.3)
const SIZE := Vector2(1.3, 0.394)
const PIXELS := Vector2i(890, 270)

@export var vehicle: Node3D
@export var draw_distance := 8.0

var _vp: SubViewport
var _face: _Face
var _quad: MeshInstance3D


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.name = "Pane"
	_vp.size = PIXELS
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	_face = _Face.new()
	_face.font = load(FONT) if ResourceLoader.exists(FONT) else null
	_vp.add_child(_face)
	var q := QuadMesh.new()
	q.size = SIZE
	var m := StandardMaterial3D.new()
	m.albedo_texture = _vp.get_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_quad = MeshInstance3D.new()
	_quad.name = "Acrylic"
	_quad.mesh = q
	_quad.material_override = m
	_quad.position = CENTRE
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.visibility_range_end = draw_distance
	add_child(_quad)


func _process(_delta: float) -> void:
	var riding: bool = vehicle != null and vehicle.get("rider") != null
	var state := [
		bool(vehicle.get("running")) if vehicle else false,
		riding and Input.is_action_pressed("move_forward"),
		riding and Input.is_action_pressed("move_left"),
		riding and Input.is_action_pressed("move_right"),
	]
	if state != _face.state:
		_face.state = state
		_face.queue_redraw()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


## The pane's face.
class _Face extends Control:
	var font: Font
	var state := [false, false, false, false]   # running, W, A, D

	func _ready() -> void:
		size = Vector2(BikeHudPanel.PIXELS)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := 70.0   # the chamfer
		var a := BikeHudPanel.AMBER
		# The acrylic: amber, see-through, a brighter edge.
		var pane := PackedVector2Array([Vector2(c, 0), Vector2(w - c, 0), Vector2(w, c), Vector2(w, h), Vector2(0, h), Vector2(0, c)])
		draw_colored_polygon(pane, Color(a, 0.78))
		var edge := pane.duplicate()
		edge.append(pane[0])
		draw_polyline(edge, Color(a.lightened(0.35), 0.9), 4.0, true)
		var lit := Color(1.0, 0.95, 0.82, 0.95)
		var dim := Color(1.0, 0.93, 0.78, 0.55)
		# Power symbol and the two bars.
		var pc := Vector2(240, 80)
		var pcol := lit if state[0] else dim
		draw_arc(pc, 30, deg_to_rad(-60), deg_to_rad(240), 32, pcol, 7.0, true)
		draw_line(pc + Vector2(0, -42), pc + Vector2(0, -6), pcol, 7.0, true)
		for i in 2:
			var r := Rect2(110, 150 + i * 52, 260, 26)
			draw_style_box(_bar(dim), r)
		# The controls.
		_key("W", Vector2(645, 105), state[1], 0)
		_key("A", Vector2(560, 205), state[2], -1)
		_key("D", Vector2(745, 205), state[3], 1)

	func _bar(col: Color) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(13)
		return sb

	## A key's letter, and its arrow (up for W, out to the side for A / D).
	func _key(t: String, at: Vector2, on: bool, side: int) -> void:
		var col := Color(1, 1, 1, 1.0) if on else Color(1.0, 0.93, 0.78, 0.6)
		var arrow := Color(1, 1, 1, 0.95) if on else Color(0.55, 0.55, 0.6, 0.75)
		if font:
			var px := 68
			var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			draw_string(font, at + Vector2(-tw * 0.5, px * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		var s := 15.0
		if side == 0:
			var tip := at + Vector2(0, -62)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-s, s * 1.1), tip + Vector2(s, s * 1.1)]), arrow)
		else:
			var tip := at + Vector2(side * 72, 0)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-side * s * 1.1, -s), tip + Vector2(-side * s * 1.1, s)]), arrow)
