extends SceneTree

## Renders the crash site (crash_site.tscn) round the junk piles beside the
## wreck, for before / after comparisons. Run without --headless under xvfb-run:
##   godot --path . -s tools/junk_shots.gd -- <out_dir> [hour] [settle_frames]
##
## Each view: [name, eye, look-at], crash-site coordinates (+x north, +z
## east). The breach opens north at about (9, 0, 4.6).

const VIEWS := [
	["from_breach", Vector3(9.5, 1.7, 3.5), Vector3(11.5, 0.3, -6.0)],
	["close", Vector3(14.8, 1.6, -2.2), Vector3(11.5, 0.3, -6.8)],
	["wide", Vector3(25.0, 5.0, -16.0), Vector3(6.0, 0.0, -3.0)],
	["aerial", Vector3(21.0, 13.0, 4.0), Vector3(9.0, 0.0, -7.0)],
]

var out := "user://junk_shots/"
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
