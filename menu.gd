extends Node3D

## Start menu: the pilot sits on top of the Great Ring at dusk, looking out
## over the forest toward his crashed ship. Title and buttons are drawn at
## low resolution and scaled up with nearest filtering for a pixel look.
##
## Opening fast: the title and buttons show straight away over a dark
## backdrop (the buttons work from the start), while the backdrop scene (the
## crash site, WORLD) loads in a background thread. Once it's in and its
## shaders are warmed up (ShaderWarmup.warm_behind), it fades in behind the
## title.

# Front edge of the lookout deck on top of the ring (ring-local space).
const RING_TOP_LOCAL := Vector3(0, 46.62, 6.15)
const WORLD := "res://crash_site.tscn"
## The title screen is the user's painting with its terminal's buttons live
## (ui/title_menu/title_art_menu.gd). false: the 3D view from the ring with
## the HUD panel (ui/title_menu/title_menu.gd), as before.
const PAINTED := true
## Seconds for the title to come up, and for the world to fade in behind it.
const TITLE_IN := 0.3
const WORLD_IN := 1.4

## The backdrop scene, once loaded ("World").
var world: Node3D
var _backdrop: ColorRect
var _world_loading := false

var _cam: Camera3D
var _cam_base: Transform3D
var _fade: ColorRect
var _t := 0.0
var _starting := false
## The save Load Game picked ("": the game in progress, for Continue).
var _load_path := ""
var _saves: SaveScreen
var _menu: TitleMenu
var _art_menu: TitleArtMenu


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_start_music()
	# The 3D backdrop, in the background (the painted title needs none).
	if not PAINTED:
		_world_loading = ResourceLoader.load_threaded_request(WORLD, "", true) == OK
		if not _world_loading:
			_add_world(load(WORLD))
	# Load where the buttons lead in the background while the title shows:
	# the saved game's scene, or the ship for a new game.
	var saved: String = Game.state().saved_scene() if Game.state().has_save() else ""
	var next := saved if not saved.is_empty() else "res://main.tscn"
	if next != WORLD:
		Game.state().prefetch(next)


func _add_world(ps: PackedScene) -> void:
	if ps == null or _starting:
		return
	world = ps.instantiate() as Node3D
	world.name = "World"
	add_child(world)
	_quiet_world()
	_set_midday()
	_extend_forest()
	var seat := _place_pilot()
	_setup_camera(seat)
	await get_node("/root/ShaderWarmup").call("warm_behind", self)
	if not is_instance_valid(_backdrop) or _starting:
		return
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_SINE)
	tw.tween_property(_backdrop, "color:a", 0.0, WORLD_IN)
	tw.tween_callback(_backdrop.queue_free)


func _quiet_world() -> void:
	var player := world.get_node("Player")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.visible = false
	world.get_node("HUD").visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _set_midday() -> void:
	var clock := world.get_node("DayNight")
	clock.skip_to(11.0)
	clock.set_process(false)
	clock.set_process_unhandled_input(false)
	var env: Environment = world.get_node("WorldEnvironment").environment
	env.fog_depth_begin = 100.0
	env.fog_depth_end = 360.0
	_boost_smoke()


# Thicker, wind-blown smoke column so the wreck reads from the ring.
func _boost_smoke() -> void:
	var smoke: CPUParticles3D = world.get_node("CrashSite/Smoke")
	smoke.amount = 90
	smoke.lifetime = 16.0
	smoke.preprocess = 16.0
	smoke.emission_sphere_radius = 1.6
	smoke.initial_velocity_min = 2.4
	smoke.initial_velocity_max = 3.4
	smoke.spread = 8.0
	smoke.gravity = Vector3(0.18, 0.5, 0.1)
	smoke.scale_amount_min = 6.0
	smoke.scale_amount_max = 10.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.2, 0.18, 0.18, 1.0))
	ramp.add_point(0.35, Color(0.38, 0.34, 0.34, 0.85))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.62, 0.56, 0.58, 0.0))
	smoke.color_ramp = ramp
	# Keep the dusk haze from turning the column red.
	var mat: StandardMaterial3D = smoke.mesh.material.duplicate()
	mat.disable_fog = true
	mat.billboard_keep_scale = true
	mat.albedo_color = Color(1, 1, 1, 1)
	var quad: QuadMesh = smoke.mesh.duplicate()
	quad.material = mat
	smoke.mesh = quad
	smoke.restart()


## The redwoods' size on the title screen (they're 20-70 m tall in the
## game): lower, and spread wider so the crowns close up.
const MENU_TREE_SCALE := Vector3(0.85, 0.48, 0.85)
## Extra trees fill the gaps between the game's (deliberately airy) redwoods
## on this shot only: one per cell of this size, where there's room.
const MENU_FILL_SPACING := 10.0


# The crash-site forest only covers the play area; thicken it for the title
# shot and tile it around so the view from the ring is forest to the horizon.
func _extend_forest() -> void:
	var site := world.get_node("CrashSite")
	var offsets := [Vector3(184, 0, 0), Vector3(0, 0, 184), Vector3(0, 0, -184),
		Vector3(184, 0, 184), Vector3(184, 0, -184), Vector3(-184, 0, 0),
		Vector3(-184, 0, 184), Vector3(-184, 0, -184)]
	# One multimesh per distant redwood mesh (kind and part), gathered from
	# every tree, then copied round.
	var merged := {}  # mesh -> [material, transforms]
	for tree: Node3D in site.get_node("Redwoods").get_children():
		# Shrunk for this shot, so from the ring Gana looks out over the
		# treetops to the wreck instead of into a wall of giant trunks.
		tree.scale *= MENU_TREE_SCALE
		for part: MeshInstance3D in [tree.get_node("BarkFar"), tree.get_node("Foliage")]:
			# The far foliage: same kind, saved next to the full one.
			var mesh: Mesh = part.mesh if part.name == "BarkFar" else load(part.mesh.resource_path.replace("_lod0_", "_lod1_"))
			if not merged.has(mesh):
				merged[mesh] = [part.material_override, []]
			(merged[mesh][1] as Array).append(tree.transform)
	var fill := _fill_trees(site, merged)
	for mesh: Mesh in fill:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var xfs: Array = fill[mesh][1]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = fill[mesh][0]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		site.add_child(mmi)
	for mesh: Mesh in merged:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var xfs: Array = merged[mesh][1]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		for off in offsets:
			var copy := MultiMeshInstance3D.new()
			copy.multimesh = mm
			copy.material_override = merged[mesh][0]
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			copy.position = off
			site.add_child(copy)


## Distant-version redwoods (smaller kinds) in the gaps of the play area,
## kept off the clearing, the wreck and its trail. Returns them as
## mesh -> [material, transforms], and adds them to `merged` for the tiling.
func _fill_trees(site: Node3D, merged: Dictionary) -> Dictionary:
	var taken: Array[Vector2] = []
	for tree: Node3D in site.get_node("Redwoods").get_children():
		taken.append(Vector2(tree.position.x, tree.position.z))
	var bark: Material = load("res://world/materials/redwood_bark.tres")
	var leaf: Material = load("res://world/materials/redwood_foliage.tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var fill := {}
	var x := -90.0
	while x <= 90.0:
		var z := -90.0
		while z <= 90.0:
			var p := Vector2(x, z) + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-3.5, 3.5))
			var kind: int = [2, 3, 4, 4, 5][rng.randi() % 5]
			var sc := rng.randf_range(0.8, 1.2)
			var yaw := rng.randf() * TAU
			z += MENU_FILL_SPACING
			var clearing := Vector2((p.x - 4.0) / 31.0, p.y / 26.0).length() < 1.0
			var trail := absf(p.x + 0.8) < 8.0 and p.y > 6.0 and p.y < 88.0
			if clearing or trail or taken.any(func(q: Vector2) -> bool: return q.distance_to(p) < 7.0):
				continue
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(MENU_TREE_SCALE * sc), Vector3(p.x, -0.5, p.y))
			for part in 2:
				var mesh: Mesh = load("res://world/redwoods/kind%d_lod1_%s.res" % [kind, ["bark", "foliage"][part]])
				for d in [fill, merged]:
					if not d.has(mesh):
						d[mesh] = [[bark, leaf][part], []]
					(d[mesh][1] as Array).append(xf)
		x += MENU_FILL_SPACING
	return fill


func _place_pilot() -> Transform3D:
	var ring: Node3D = world.get_node("CrashSite/Ruins/GreatRing")
	var top: Vector3 = ring.global_transform * RING_TOP_LOCAL
	var ship: Node3D = world.get_node("Ship")
	var look: Vector3 = ship.global_position - top
	look.y = 0.0
	var basis := Basis.looking_at(look.normalized(), Vector3.UP)
	var seat := Transform3D(basis, top)
	var pilot: Node3D = (load("res://character/character.tscn") as PackedScene).instantiate()
	add_child(pilot)
	pilot.set_process(false)
	# Hips sit on the edge; the model's origin is at its feet when standing.
	var hips: float = pilot.hip_height() - 0.1
	pilot.global_transform = Transform3D(basis, top + Vector3(0, -hips, 0) - basis.z * 0.12)
	_pose_sitting(pilot)
	return seat


func _pose_sitting(pilot: Node3D) -> void:
	pilot.hold("Idle", 0.4)
	var skel: Skeleton3D = pilot.find_children("*", "Skeleton3D", true, false)[0]
	# Work in skeleton space: thighs swing forward 90 degrees, shins hang down.
	var to_skel := skel.global_transform.affine_inverse().basis
	var forward := (to_skel * -pilot.global_basis.z).normalized()
	var right := (to_skel * pilot.global_basis.x).normalized()
	for side in ["L", "R"]:
		var thigh: int = pilot.bone("UpperLeg." + side)
		var shin: int = pilot.bone("LowerLeg." + side)
		var hip := skel.get_bone_global_pose(thigh)
		var knee := skel.get_bone_global_pose(shin)
		var down := (knee.origin - hip.origin).normalized()
		var swing := Basis(right, down.signed_angle_to(forward, right))
		hip.basis = swing * hip.basis
		skel.set_bone_global_pose(thigh, hip)
		var knee2 := skel.get_bone_global_pose(shin)
		knee2.basis = swing.inverse() * Basis(right, -0.15) * knee2.basis
		skel.set_bone_global_pose(shin, knee2)
	# Lean back a touch on straight arms.
	var spine: int = pilot.bone("Abdomen")
	var sp := skel.get_bone_global_pose(spine)
	sp.basis = Basis(right, 0.12) * sp.basis
	skel.set_bone_global_pose(spine, sp)


func _setup_camera(seat: Transform3D) -> void:
	_cam = Camera3D.new()
	_cam.fov = 68
	_cam.far = 900
	add_child(_cam)
	# From the side of the deck: the pilot in profile on the left third, the
	# wreck and its smoke far below in the valley he is looking at.
	var ring: Node3D = world.get_node("CrashSite/Ruins/GreatRing")
	var side := ring.global_basis.x.normalized()
	side.y = 0.0
	side = side.normalized()
	var facing := -seat.basis.z
	if facing.dot(side) > 0.0:
		side = -side
	var eye := seat.origin + side * 4.4 + facing * -0.6 + Vector3(0, 0.9, 0)
	# Turn from looking at the pilot toward where he's looking, tilt down a bit.
	var yaw_dir := (-side * cos(deg_to_rad(52.0)) + facing * sin(deg_to_rad(52.0))).normalized()
	var fwd := (yaw_dir * cos(deg_to_rad(10.0)) + Vector3.DOWN * sin(deg_to_rad(10.0))).normalized()
	_cam.global_position = eye
	_cam.look_at(eye + fwd)
	_cam_base = _cam.global_transform
	_cam.make_current()
	# One gigantic and one small moon in the sky of this shot.
	var b := _cam_base.basis
	var moons := world.get_node("SkyMoons")
	moons.point_at("giant", (-b.z + b.y * 0.47 - b.x * 0.12).normalized())
	moons.point_at("small", (-b.z + b.y * 0.56 + b.x * 1.0).normalized())
	# The giant cumulus towers up in this shot too, left of the moons.
	var clouds := world.get_node_or_null("SkyClouds")
	if clouds:
		clouds.point_hero_at(-b.z - b.x * 0.55, 20.0)


func _process(delta: float) -> void:
	if _world_loading:
		var st := ResourceLoader.load_threaded_get_status(WORLD)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_world_loading = false
			_add_world(ResourceLoader.load_threaded_get(WORLD) as PackedScene)
		elif st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_world_loading = false
			_add_world(load(WORLD))
	if _cam == null:
		return
	_t += delta
	# Slow, breathing drift.
	var sway := Vector3(sin(_t * 0.13) * 0.25, sin(_t * 0.09) * 0.12, 0.0)
	_cam.global_transform = _cam_base.translated_local(sway).rotated_local(Vector3.UP, sin(_t * 0.07) * 0.012)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var items := [
		["continue", "Continue", "play", Game.state().has_save()],
		["new", "New Game", "plus", true],
		["load", "Load Game", "folder", not Game.state().list_saves().is_empty()],
		# No settings screen yet: shown, not usable.
		["settings", "Settings", "gear", false],
		["quit", "Quit", "power", true],
	]
	if PAINTED:
		_art_menu = TitleArtMenu.new()
		_art_menu.items = items
		_art_menu.chosen.connect(_on_chosen)
		layer.add_child(_art_menu)
		_art_menu.add_link("PREVIEW CRASH SITE", _on_crash_site)
	else:
		_build_panel(layer, items)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, TITLE_IN)


func _build_panel(layer: CanvasLayer, items: Array) -> void:
	# Behind the title until the world's in (dusk dark, not grey).
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.025, 0.02, 0.035)
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_backdrop)
	# The menu panel (ui/title_menu/title_menu.gd).
	_menu = TitleMenu.new()
	_menu.items = items
	_menu.chosen.connect(_on_chosen)
	layer.add_child(_menu)
	# The crash-site preview (a look around that doesn't touch the save):
	# a small link at the foot of the panel rather than a main button.
	_menu.add_link("PREVIEW CRASH SITE", _on_crash_site)


## The menu's music comes from AudioManager's MENU state (its track slot).
func _start_music() -> void:
	AudioHub.get_manager().set_state(AudioHub.State.MENU, 4.0)


func _go(scene: String, load_save := false) -> void:
	if _starting:
		return
	_starting = true
	var tw := create_tween().set_parallel()
	tw.tween_property(_fade, "color:a", 1.0, 0.6)
	AudioHub.get_manager().set_state(AudioHub.State.SILENCE, 0.6)
	await tw.finished
	_show_loading()
	# Let the black screen and "Loading" draw before the load takes over.
	await get_tree().process_frame
	await get_tree().process_frame
	if load_save and Game.state().load_game(_load_path):
		return
	if load_save:
		Game.state().reset()
	Game.state().change_scene(scene)


func _show_loading() -> void:
	var l := Label.new()
	l.text = "Loading..."
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", Color(1.0, 0.93, 0.86, 0.75))
	_fade.add_child(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 36)


func _on_chosen(id: String) -> void:
	if _starting or is_instance_valid(_saves):
		return
	match id:
		"continue":
			_on_continue()
		"new":
			_on_new_game()
		"load":
			_on_load_game()
		"quit":
			_on_quit()


func _on_new_game() -> void:
	get_tree().root.remove_meta("preview")
	Game.state().reset()
	_go("res://intro.tscn")


func _on_continue() -> void:
	get_tree().root.remove_meta("preview")
	_load_path = ""
	_go("res://intro.tscn", true)


## The save/load screen (ui/save_menu/save_screen.gd) over the title.
func _on_load_game() -> void:
	if is_instance_valid(_saves) or _starting:
		return
	if PAINTED:
		# Over the painting, which stays lit on Load Game underneath.
		_art_menu.light("load")
		_art_menu.locked = true
		_saves = SaveScreen.open(self, SaveScreen.Mode.LOAD)
		_saves.closed.connect(func() -> void:
			if is_instance_valid(_art_menu):
				_art_menu.locked = false)
		_saves.load_chosen.connect(func(path: String) -> void:
			_saves.close()
			get_tree().root.remove_meta("preview")
			_load_path = path
			_go("res://intro.tscn", true))
		return
	# Beside the menu, which narrows to a sidebar with Load Game lit.
	_menu.look = TitleMenu.Look.LOAD
	_menu.light("load")
	_menu.locked = true
	_saves = SaveScreen.new()
	_saves.mode = SaveScreen.Mode.LOAD
	_saves.dock = _menu.load_area
	add_child(_saves)
	_saves.closed.connect(func() -> void:
		if is_instance_valid(_menu):
			_menu.look = TitleMenu.Look.FULL
			_menu.locked = false)
	_saves.load_chosen.connect(func(path: String) -> void:
		_saves.close()
		get_tree().root.remove_meta("preview")
		_load_path = path
		_go("res://intro.tscn", true))


func _on_crash_site() -> void:
	# Just a look around: don't let it overwrite the saved game.
	get_tree().root.set_meta("preview", true)
	_go("res://crash_site.tscn")


func _on_quit() -> void:
	get_tree().quit()
