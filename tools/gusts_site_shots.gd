extends SceneTree

## Renders the crash site (crash_site.tscn) around The Gusts, for before /
## after comparisons when placing it. Run without --headless under xvfb-run:
##   godot --path . -s tools/gusts_site_shots.gd -- <out_dir> [hour] [settle_frames]
##
## Each view: [name, eye, look-at], crash-site coordinates (+x north, +z
## east, the Gusts' coast to the south, -x).

const VIEWS := [
	["into_gusts", Vector3(0.0, 4.0, 70.0), Vector3(-40.0, 12.0, 260.0)],
	["aerial", Vector3(170.0, 170.0, -20.0), Vector3(-110.0, 0.0, 230.0)],
	["coast_west", Vector3(-150.0, 30.0, 330.0), Vector3(-230.0, -30.0, 40.0)],
	["south_side", Vector3(-70.0, 8.0, -40.0), Vector3(-280.0, -25.0, -40.0)],
	["from_gusts", Vector3(-120.0, 40.0, 300.0), Vector3(0.0, 5.0, 0.0)],
]

var out := "user://gusts_site_shots/"
var hour := 11.0
var settle := 90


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
	cam.fov = 70
	cam.far = 4000.0
	scene.add_child(cam)
	cam.current = true
	await _frames(settle)
	for v in VIEWS:
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		await _frames(20)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % v[0]))
		print("shot ", v[0])
	quit()
