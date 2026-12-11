extends SceneTree

## Renders one junk pile (world/junk/junk_pile.gd) on a plain ground, from a
## few sides, for checking its shape. Run without --headless under xvfb-run:
##   godot --path . -s tools/junk_pile_preview.gd -- <out_dir> [seed] [property=value ...]

var out := "user://junk_pile_preview/"
var pile_seed := 1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:
		pile_seed = int(args[1])
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _run() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.74, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.7, 0.72)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	sun.transform = Transform3D(Basis.looking_at(Vector3(-0.65, -0.62, -0.25).normalized(), Vector3.UP), Vector3.ZERO)
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.36, 0.27, 0.18)
	ground.material_override = gmat
	root.add_child(ground)
	var pile: Node3D = (load("res://world/junk/junk_pile.gd") as GDScript).new()
	pile.set("seed", pile_seed)
	for kv in OS.get_cmdline_user_args().slice(2):
		var kvs: PackedStringArray = kv.split("=")
		pile.set(kvs[0], float(kvs[1]) if "." in kvs[1] else int(kvs[1]))
	root.add_child(pile)
	# A 1.8 m figure (about Gana's height) for scale, beside the heap.
	var man := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.25
	cap.height = 1.8
	man.mesh = cap
	man.position = Vector3(3.6, 0.9, 1.2)
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(0.85, 0.3, 0.2)
	man.material_override = mmat
	root.add_child(man)
	var cam := Camera3D.new()
	cam.fov = 55
	root.add_child(cam)
	cam.current = true
	var views := [["front", Vector3(0, 0.9, 10.0)], ["side", Vector3(9.0, 1.8, -1.5)],
		["high", Vector3(-4.5, 8.0, 6.0)], ["gana", Vector3(2.0, 1.7, 4.5)]]
	for v in views:
		cam.global_position = v[1]
		cam.look_at(Vector3(0, 0.9 if v[0] == "front" else 0.5, 0), Vector3.UP)
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		get_root().get_texture().get_image().save_png(out.path_join("%s.png" % v[0]))
	var tris := 0
	for mi: MeshInstance3D in pile.find_children("*", "MeshInstance3D", true, false):
		tris += mi.mesh.get_faces().size() / 3
	var top := 0.0
	var wide := 0.0
	for mi: MeshInstance3D in pile.get_node("Parts").get_children():
		var bb: AABB = mi.transform * mi.mesh.get_aabb()
		top = maxf(top, bb.end.y)
		if bb.end.y > 0.3:
			wide = maxf(wide, maxf(maxf(absf(bb.position.x), absf(bb.end.x)), maxf(absf(bb.position.z), absf(bb.end.z))))
	print("parts ", pile.get_node("Parts").get_child_count(), " tris ", tris, " height ", snappedf(top, 0.01), " m, radius ", snappedf(wide, 0.1), " m")
	quit()
