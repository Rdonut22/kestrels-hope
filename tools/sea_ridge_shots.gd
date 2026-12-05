extends SceneTree

## Renders the ridges standing in the sea (crash_site.tscn's FarMountains)
## with a long lens, to see where they meet the water. Run without
## --headless under xvfb-run:
##   godot --path . -s tools/sea_ridge_shots.gd -- <out_dir> [hour] [settle_frames]
##
## Each view: [name, eye, look-at, fov], crash-site coordinates (+x north,
## +z east).

const VIEWS := [
	["west_sea", Vector3(150.0, 8.0, -236.0), Vector3(-693.0, -40.0, -1266.0), 14.0],
	["west_sea_wide", Vector3(150.0, 8.0, -236.0), Vector3(-500.0, -60.0, -1300.0), 40.0],
	["south_sea", Vector3(-205.0, 12.0, 250.0), Vector3(-1588.0, -40.0, 999.0), 12.0],
	["north_sea", Vector3(700.0, 15.0, -250.0), Vector3(1328.0, -60.0, -952.0), 16.0],
]

var out := "user://sea_ridge_shots/"
var hour := 11.0
var settle := 60


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		hour = float(args[1])
	if args.size() > 2:
		settle = int(args[2])
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://crash_site.tscn")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _frames(5)
	var scene := current_scene
	var clock: Node = scene.get_node("DayNight")
	clock.skip_to(hour)
	clock.set_process(false)
	var player: CharacterBody3D = scene.get_node("Player")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	scene.get_node("HUD").visible = false
	var cam := Camera3D.new()
	cam.far = 6000.0
	scene.add_child(cam)
	cam.current = true
	await _frames(settle)
	for v in VIEWS:
		cam.fov = v[3]
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		await _frames(20)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % v[0]))
		print("shot ", v[0])
	quit()
