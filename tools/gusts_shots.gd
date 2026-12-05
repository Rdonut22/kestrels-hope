extends SceneTree

## Renders The Gusts (world/gusts/gusts_test.tscn) from a few viewpoints.
## Run without --headless under xvfb-run:
##   godot --path . -s tools/gusts_shots.gd -- <out_dir> [shots] [seconds]
## shots: comma list of names below (default: all). seconds: how long the
## fog drifts before the first shot (default 2), to check it moves.
##
## Each view: [name, eye (x, y, z), look-at (x, y, z)] in the crash site's
## coordinates (+x north, +z east; the coast is to the south, -x). Heights
## are above the ground at that spot (on land; out at sea, as given).

const VIEWS := [
	["overview", Vector3(80.0, 120.0, 60.0), Vector3(-120.0, 10.0, 300.0)],
	["hills", Vector3(-20.0, 12.0, 170.0), Vector3(-80.0, 6.0, 330.0)],
	["downhill", Vector3(60.0, 14.0, 400.0), Vector3(-170.0, -20.0, 300.0)],
	["coast", Vector3(-150.0, 10.0, 220.0), Vector3(-230.0, -40.0, 320.0)],
	["sea", Vector3(-330.0, -60.0, 250.0), Vector3(-200.0, -20.0, 300.0)],
	["ground", Vector3(-60.0, 0.0, 250.0), Vector3(-120.0, 0.0, 330.0)],
]

var out := "user://gusts_shots/"
var only: Array = []
var wait := 2.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1 and args[1] != "all":
		only = Array(args[1].split(","))
	if args.size() > 2:
		wait = float(args[2])
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://world/gusts/gusts_test.tscn")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _frames(3)
	var scene := current_scene
	var cam: Camera3D = scene.get_node("Camera3D")
	const Land := preload("res://world/gusts/gusts_terrain.gd")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(wait * 1000.0):
		await process_frame
	for v in VIEWS:
		if not only.is_empty() and not only.has(v[0]):
			continue
		var eye: Vector3 = v[1]
		var at: Vector3 = v[2]
		# Heights are above the ground there (for "ground", eye height).
		if v[0] == "ground":
			eye.y = Land.height(eye.x, eye.z) + 1.7
			at.y = Land.height(at.x, at.z) + 6.0
		elif Land.on_land(eye.x, eye.z):
			eye.y += Land.height(eye.x, eye.z)
			if Land.on_land(at.x, at.z):
				at.y += Land.height(at.x, at.z)
		cam.global_position = eye
		cam.look_at(at, Vector3.UP)
		await _frames(30)
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % v[0]))
		print("shot ", v[0])
	quit()
