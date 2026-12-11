extends Control

## The minimap: a rounded-rectangle window onto the survey map in the HUD's upper right,
## under the objective badge (ui/discoveries/objective_hud.gd). North is up;
## the arrow in the middle is you, turned the way you're looking. M shows or
## hides it. It hides with the rest of the HUD chrome (menus, the wrist
## computer) and wherever there's no map (in space).
##
## The map texture (minimap_map.png, 0.5 m per pixel) is drawn from the world map export
## (World_Map_Export/tools/topo_holo_map.py, "game" mode) and covers exactly
## MAP_X / MAP_Z: image up = north (+X), image right = east (+Z).

const MAP := preload("res://ui/minimap/minimap_map.png")
const SHADER := preload("res://ui/minimap/minimap.gdshader")
const NavCompass := preload("res://ui/nav_compass/nav_compass.gd")

## World bounds of the texture (metres): x from MAP_X.x (bottom) to MAP_X.y
## (top), z from MAP_Z.x (left) to MAP_Z.y (right).
const MAP_X := Vector2(-300.0, 1170.0)
const MAP_Z := Vector2(-340.0, 480.0)

## Layout, in units of a 978-px-high screen (as the objective badge).
const REF_H := 978.0
const TOP := 156.0
const RIGHT := 30.0
const PANEL := Vector2(250.0, 210.0)

## How far the map reaches from the centre to the side edges (metres);
## the top and bottom follow the panel's shape.
@export var reach_m := 90.0
@export var shown := true

# The survey map's palette: a near-black warm ground, one glowing amber.
const AMBER := Color(0.96, 0.62, 0.22)
const HOT := Color(1.0, 0.8, 0.46)
const DARK := Color(0.075, 0.04, 0.016)

var _disc: ColorRect
var _mat: ShaderMaterial
var _overlay: Control
var _font: Font
var _alpha := 1.0
var _heading := 0.0
var _scale := 1.0


func _ready() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("map_tex", MAP)
	_disc = ColorRect.new()
	_disc.name = "Disc"
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.material = _mat
	add_child(_disc)
	# The player arrow and the N mark, drawn over the disc.
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_font = ThemeDB.fallback_font
	get_viewport().size_changed.connect(_fit)
	_fit()
	_alpha = 1.0 if shown else 0.0


func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	_scale = vp.y / REF_H
	var d := PANEL * _scale
	size = Vector2(d.x, d.y + 22.0 * _scale)
	position = Vector2(vp.x - (RIGHT + PANEL.x) * _scale, TOP * _scale)
	_disc.size = d
	_overlay.size = size
	_mat.set_shader_parameter("size_px", d)
	_mat.set_shader_parameter("corner_px", 7.0 * _scale)
	_mat.set_shader_parameter("border_px", maxf(1.5, 2.0 * _scale))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		var hud := get_parent()
		if hud != null and hud.has_method("is_busy") and hud.is_busy():
			return
		shown = not shown
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var hud := get_parent()
	var chrome_hidden: bool = hud != null and hud.has_method("hides_chrome") and hud.hides_chrome()
	var scene := get_tree().current_scene
	var on_map := scene != null and scene.get_node_or_null("CrashSite") != null
	var want := shown and cam != null and not chrome_hidden and on_map
	_alpha = move_toward(_alpha, 1.0 if want else 0.0, delta * 6.0)
	visible = _alpha > 0.001
	if not visible or cam == null:
		return
	var p := cam.global_position
	var fwd := -cam.global_basis.z
	_heading = NavCompass.heading_of(fwd)
	var span := Vector2(MAP_Z.y - MAP_Z.x, MAP_X.y - MAP_X.x)
	var uv := Vector2((p.z - MAP_Z.x) / span.x, (MAP_X.y - p.x) / span.y)
	_mat.set_shader_parameter("centre_uv", uv)
	var reach_z := reach_m * PANEL.y / PANEL.x
	_mat.set_shader_parameter("reach_uv", Vector2(reach_m / span.x, reach_z / span.y))
	_mat.set_shader_parameter("opacity", _alpha)
	_overlay.queue_redraw()


func _draw_overlay() -> void:
	var d := PANEL * _scale
	var c := d * 0.5
	var a := _alpha
	# The player: an arrow pointing the way the camera looks (north up, east right).
	var h := deg_to_rad(_heading)
	var dir := Vector2(sin(h), -cos(h))
	var side := Vector2(-dir.y, dir.x)
	var k := 9.0 * _scale
	var pts := PackedVector2Array([c + dir * k * 1.35, c - dir * k * 0.9 + side * k * 0.85, c - dir * k * 0.35, c - dir * k * 0.9 - side * k * 0.85])
	_overlay.draw_colored_polygon(pts, Color(DARK, a))
	var inner := PackedVector2Array([c + dir * k * 1.05, c - dir * k * 0.65 + side * k * 0.62, c - dir * k * 0.2, c - dir * k * 0.65 - side * k * 0.62])
	_overlay.draw_colored_polygon(inner, Color(HOT, a))
	# N inside the top edge, with a small tick.
	var fs := int(round(14.0 * _scale))
	_overlay.draw_line(Vector2(c.x, 2.0 * _scale), Vector2(c.x, 8.0 * _scale), Color(HOT, a), maxf(1.5, 2.0 * _scale))
	_overlay.draw_string(_font, Vector2(c.x - 4.5 * _scale, 22.0 * _scale), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(HOT, a))
	# The key hint under the disc.
	var hint := "[M] MAP"
	var hs := int(round(12.0 * _scale))
	var w := _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x
	_overlay.draw_string(_font, Vector2(c.x - w * 0.5, d.y + 16.0 * _scale), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hs, Color(AMBER, a * 0.75))
