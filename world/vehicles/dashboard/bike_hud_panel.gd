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


## The pane's face: the amber acrylic (45% opaque, chamfered top corners)
## and the user's marks on it (art/hud_panel_marks.svg: power, two bars,
## W / A / D and their arrows), with a soft light behind each key while
## it's held, and behind the power symbol while the engine runs.
class _Face extends Control:
	const MARKS := "res://world/vehicles/dashboard/art/hud_panel_marks.svg"
	## Where things are on the SVG (its 175 x 48 units).
	const SVG_SIZE := Vector2(175, 48)
	const SPOTS := [Vector2(32, 16), Vector2(137, 14), Vector2(119, 36), Vector2(153, 37)]   # power, W, A, D
	var font: Font
	var state := [false, false, false, false]   # running, W, A, D
	var _marks: Texture2D

	func _ready() -> void:
		size = Vector2(BikeHudPanel.PIXELS)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := FileAccess.open(MARKS, FileAccess.READ)
		if f:
			var img := Image.new()
			if img.load_svg_from_string(f.get_as_text(), 5.0) == OK:
				_marks = ImageTexture.create_from_image(img)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := h * 0.32   # the chamfer
		var a := BikeHudPanel.AMBER
		var pane := PackedVector2Array([Vector2(c, 0), Vector2(w - c, 0), Vector2(w, c), Vector2(w, h), Vector2(0, h), Vector2(0, c)])
		draw_colored_polygon(pane, Color(a, 0.45))
		# The marks, centred with a margin.
		var box_w := w * 0.8
		var sc := box_w / SVG_SIZE.x
		var box := Rect2(Vector2((w - box_w) * 0.5, (h - SVG_SIZE.y * sc) * 0.5), SVG_SIZE * sc)
		for i in 4:
			if state[i]:
				var at: Vector2 = box.position + SPOTS[i] * sc
				for r in [60.0, 42.0, 26.0]:
					draw_circle(at, r, Color(1.0, 0.95, 0.8, 0.12))
		if _marks:
			draw_texture_rect(_marks, box, false)
