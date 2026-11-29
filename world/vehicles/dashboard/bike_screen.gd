class_name BikeScreen
extends Node3D

## The hoverbike console's screen: the dashboard (bike_dashboard.gd) drawn
## in a SubViewport and shown on a quad laid over the console model's glass
## through an amber CRT shader (crt_screen.gdshader). Added by hoverbike.gd
## as a child of the console part, so its frame is the console model's
## (screen facing +Z). Reads the bike's telemetry() each frame it's on, and
## follows its power_changed signal: the tube opens out on power-on and
## collapses when it's switched off.

const SHADER := preload("res://world/vehicles/dashboard/crt_screen.gdshader")
## The glass, in the console model's units (measured from the model).
## It fills the glass and the dark lip around it, out to the metal frame.
const GLASS_CENTRE := Vector3(0.002, 0.186, 0.084)
const GLASS_SIZE := Vector2(1.27, 0.732)
const PIXELS := Vector2i(1110, 640)

@export var vehicle: Node3D
## Seconds for the tube to open out, and to collapse.
@export var power_on_time := 0.9
@export var power_off_time := 0.45
## How often the picture is redrawn (frames a second), while on.
@export var refresh_rate := 30.0
## Beyond this distance from the camera it isn't drawn or updated.
@export var draw_distance := 8.0

var dashboard: BikeDashboard
var _vp: SubViewport
var _quad: MeshInstance3D
var _mat: ShaderMaterial
var _power := 0.0
var _on := false
var _redraw := 0.0
var _telemetry := BikeTelemetry.new()


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.name = "Display"
	_vp.size = PIXELS
	_vp.size_2d_override = Vector2i(BikeDashboard.DESIGN)
	_vp.size_2d_override_stretch = true
	_vp.transparent_bg = false
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	dashboard = BikeDashboard.new()
	_vp.add_child(dashboard)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("picture", _vp.get_texture())
	_mat.set_shader_parameter("aspect", GLASS_SIZE.x / GLASS_SIZE.y)
	var q := QuadMesh.new()
	q.size = GLASS_SIZE
	_quad = MeshInstance3D.new()
	_quad.name = "Glass"
	_quad.mesh = q
	_quad.material_override = _mat
	_quad.position = GLASS_CENTRE
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.visibility_range_end = draw_distance
	add_child(_quad)
	if vehicle and vehicle.has_signal("power_changed"):
		vehicle.connect("power_changed", _on_power_changed)
	# Already running (a loaded game): straight on, no start-up.
	_on = vehicle != null and bool(vehicle.get("running"))
	_power = 1.0 if _on else 0.0
	_mat.set_shader_parameter("power", _power)


## On or off at once, with no animation (a loaded game).
func set_power_now(on: bool) -> void:
	_on = on
	_power = 1.0 if on else 0.0
	if _mat:
		_mat.set_shader_parameter("power", _power)


func _on_power_changed(on: bool) -> void:
	if on == _on:
		return
	_on = on
	if on:
		dashboard.boot()


func _process(delta: float) -> void:
	var target := 1.0 if _on else 0.0
	var rate := 1.0 / maxf(power_on_time if _on else power_off_time, 0.01)
	_power = move_toward(_power, target, delta * rate)
	_mat.set_shader_parameter("power", _power)
	if _power <= 0.0:
		dashboard.process_mode = Node.PROCESS_MODE_DISABLED
		return
	dashboard.process_mode = Node.PROCESS_MODE_INHERIT
	if vehicle and vehicle.has_method("telemetry"):
		vehicle.call("telemetry", _telemetry)
	dashboard.show_telemetry(_telemetry)
	# Redraw the picture now and then, and only when it can be seen.
	_redraw -= delta
	if _redraw <= 0.0 and _near_camera():
		_redraw = 1.0 / maxf(refresh_rate, 1.0)
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _near_camera() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(_quad.global_position) < draw_distance
