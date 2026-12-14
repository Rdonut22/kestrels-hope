extends SceneTree

## The landing and the wake-up as they run (world/wake_up.gd), plus stills
## of the crashed ship (world/crash_story.gd): red backup light, wires,
## leaks, Meki on the floor, the tipped bookcase and Hale's note. Run
## without --headless under xvfb-run:
##   godot --path . -s tools/crash_opening_shots.gd -- <out_dir> [interval]

var out := "user://crash_opening_shots/"
var interval := 1.5


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		interval = float(args[1])
	DirAccess.make_dir_recursive_absolute(out)
	var gs := Game.state()
	gs.reset()
	for f in ["opening_started", "beacon_checked", "cockpit_briefed", "landing_started", "meki_down", "crash_cinematic", "wake_after_crash"]:
		gs.set_flag(f)
	gs.power_restored = true
	change_scene_to_file("res://crash_site.tscn")
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	# The fall and the wake-up, on their own clock.
	var t := 0.0
	var i := 0
	var next := 0.5
	while t < 40.0:
		await process_frame
		t += current_scene.get_process_delta_time() if current_scene else 0.016
		if t >= next:
			await _shot("seq_%02d" % i)
			i += 1
			next += interval
		var player := current_scene.get_node_or_null("Player") if current_scene else null
		if player and player.process_mode != Node.PROCESS_MODE_DISABLED and t > 20.0:
			break
	await _shot("seq_end")
	# Stills around the ship.
	var scene := current_scene
	var ship: Node3D = scene.get_node("Ship/ShipInterior")
	scene.get_node("Player").process_mode = Node.PROCESS_MODE_DISABLED
	scene.get_node("HUD").visible = false
	var cam := Camera3D.new()
	cam.fov = 70
	cam.near = 0.05
	ship.add_child(cam)
	cam.make_current()
	var views := [
		["s1_cockpit_meki", Vector3(3.6, 1.6, -9.6), Vector3(2.85, 0.2, -11.3)],
		["s2_cockpit_wires", Vector3(2.9, 1.6, -7.6), Vector3(4.4, 1.5, -9.6)],
		["s3_corridor", Vector3(0.6, 1.6, 1.5), Vector3(0.4, 1.0, -3.5)],
		["s4_lounge_bookcase", Vector3(4.3, 1.7, 4.2), Vector3(2.8, 0.3, 4.2)],
		["s5_letter_close", Vector3(3.6, 1.3, 2.6), Vector3(2.62, 0.0, 3.15)],
		["s6_engineering", Vector3(-1.8, 1.6, 0.8), Vector3(-4.5, 0.8, 0.6)],
	]
	for v in views:
		cam.position = v[1]
		cam.look_at(ship.to_global(v[2]))
		for k in 12:
			await process_frame
		await _shot(v[0])
	quit()
