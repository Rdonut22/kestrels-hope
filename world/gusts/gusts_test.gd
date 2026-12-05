extends Node3D

## A stand-alone look at The Gusts (world/gusts/gusts.gd) under the crash
## site's day sky and sun, for tools/gusts_shots.gd and for trying it in
## the editor (open gusts_test.tscn and press F6). The camera can fly:
## right mouse drag to look, WASD to move, Shift to go fast.

@export var sun_angles := Vector2(-38.0, -60.0)

var _look := false


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://world/day_sky.gdshader")
	sky_mat.set_shader_parameter("mountains", 0.0)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.65, 0.55)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.76, 0.8)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(sun_angles.x, sun_angles.y, 0.0)
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	add_child(sun)
	var d := -sun.global_transform.basis.z
	sky_mat.set_shader_parameter("sun_dir", -d)


func _unhandled_input(e: InputEvent) -> void:
	var cam := get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_look = (e as InputEventMouseButton).pressed
	elif e is InputEventMouseMotion and _look:
		var m := e as InputEventMouseMotion
		cam.rotation.y -= m.relative.x * 0.004
		cam.rotation.x = clampf(cam.rotation.x - m.relative.y * 0.004, -1.5, 1.5)


func _process(delta: float) -> void:
	var cam := get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		v.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		v.z += 1.0
	if Input.is_key_pressed(KEY_A):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		v.x += 1.0
	var fast := 40.0 if Input.is_key_pressed(KEY_SHIFT) else 10.0
	cam.position += cam.basis * v * fast * delta
