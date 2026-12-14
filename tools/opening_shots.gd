extends SceneTree

## Stills of the December 2026 opening in the ship (main.tscn), from the
## cinematic's own camera spots. Run without --headless under xvfb-run:
##   godot --path . -s tools/opening_shots.gd -- <out_dir>

const OC := preload("res://ship/opening_cinematic.gd")

var out := "user://opening_shots/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	Game.state().reset()
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(12)
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	await _frames(30)
	var scene := current_scene
	var ship: Node3D = scene.get_node("ShipInterior")
	var player: Node3D = scene.get_node("Player")
	var hud: CanvasLayer = scene.get_node("HUD")
	hud.visible = false
	var meki: Node3D = get_first_node_in_group("meki")
	Game.state().meki_online = true
	meki.call("wake_quiet")
	var cam := Camera3D.new()
	cam.fov = 55
	cam.near = 0.05
	cam.far = 20000
	ship.add_child(cam)
	cam.make_current()
	player.process_mode = Node.PROCESS_MODE_DISABLED
	(player.get("mesh") as Node3D).visible = false
	# 1. From Gana's pillow, Meki floating over him.
	meki.call("hold_at", ship.to_global(OC.MEKI_WAKE), ship.to_global(OC.POD_EYE))
	meki.global_position = ship.to_global(OC.MEKI_WAKE)
	cam.position = OC.POD_EYE
	cam.look_at(ship.to_global(OC.MEKI_WAKE))
	await _frames(40)
	await _shot("1_pod_wake")
	# 2. The window.
	cam.position = OC.WINDOW_EYE
	cam.look_at(ship.to_global(OC.WINDOW_LOOK))
	await _shot("2_window")
	# 3. The beacon on the desk display.
	var desk: Node3D = ship.get_node("Interactables/DeskDisplay")
	cam.position = desk.position + Vector3(-1.1, 0.9, 0.2)
	cam.look_at(desk.global_position + Vector3(0.2, 0.6, 0))
	await _shot("3_beacon_desk")
	# 4. In the pilot seat, looking at the throttle (highlighted).
	meki.call("release")
	cam.queue_free()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	Game.state().set_flag("cockpit_briefed")
	var seat: Node3D = get_first_node_in_group("pilot_seat")
	player.call("sit", seat)
	await _frames(10)
	var sit_cam: Camera3D = player.get("_sit_cam")
	var panel: Node = seat.call("_panel")
	var lever: Vector3 = panel.call("lever_point", 0)
	sit_cam.look_at(lever)
	seat.set("_looking", "")
	await _frames(5)
	await _shot("4_throttle_look")
	# 5. The normal seated view.
	player.call("reaim")
	await _shot("5_seat_view")
	quit()
