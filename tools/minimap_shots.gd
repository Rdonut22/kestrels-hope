extends SceneTree

## Screenshots of the minimap (ui/minimap) in the HUD, in the crash site.
## Run without --headless under xvfb-run:
##   godot --path . --resolution 1600x900 -s tools/minimap_shots.gd -- <out_dir>

const SPOTS := [
	["meadow", Vector3(10.0, 0.0, 20.0), 30.0],
	["gusts", Vector3(-60.0, 0.0, 250.0), 200.0],
	["forest", Vector3(400.0, 0.0, -20.0), 300.0],
]

var out := "user://minimap_shots/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://crash_site.tscn")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _frames(10)
	var scene := current_scene
	var clock: Node = scene.get_node("DayNight")
	clock.skip_to(11.0)
	clock.set_process(false)
	var player: CharacterBody3D = scene.get_node("Player")
	var space: PhysicsDirectSpaceState3D = (scene as Node3D).get_world_3d().direct_space_state
	for s in SPOTS:
		var p: Vector3 = s[1]
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400.0, p.z), Vector3(p.x, -200.0, p.z))
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			p.y = (hit.position as Vector3).y + 1.0
		player.global_position = p
		player.rotation.y = deg_to_rad(float(s[2]))
		await _frames(40)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % s[0]))
		print("shot ", s[0])
	# Hidden with M.
	var ev := InputEventKey.new()
	ev.keycode = KEY_M
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(30)
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out.path_join("hidden.png"))
	print("shot hidden")
	quit()
