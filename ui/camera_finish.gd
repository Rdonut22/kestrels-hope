extends CanvasLayer

## The camera finish (autoload "CameraFinish"): a soft vignette and faint
## film grain over the 3D world, under the HUD and menus, for a filmed
## rather than rendered look (ui/camera_finish.gdshader). Cheap: one
## full-screen multiply, no screen read-back. Off where there's no 3D camera
## to finish.

const VIGNETTE := 0.16
const GRAIN := 0.035

var _rect: ColorRect


func _ready() -> void:
	# Above the 3D world, below the HUD (layer 1) and the menus.
	layer = -1
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://ui/camera_finish.gdshader")
	mat.set_shader_parameter("vignette", VIGNETTE)
	mat.set_shader_parameter("grain", GRAIN)
	_rect.material = mat
	add_child(_rect)


func _process(_delta: float) -> void:
	_rect.visible = get_viewport().get_camera_3d() != null
