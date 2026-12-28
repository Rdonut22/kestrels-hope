extends SceneTree

## Meki's repair on the crashed ship's workbench (interactables/meki_repair),
## played start to finish in the real crash site without a window:
##   godot --headless --path . --script tools/meki_repair_check.gd
## The scan, turning and locking on, never sinking into the bench, each nut on
## its own, being refused without the tool or the part, stepping away and
## coming back, the fuse used up once, and Meki waking.

var fails := 0
var r: MekiRepair
var gs: Node
var meki: Node3D
var player: Node


func _check(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _secs(s: float) -> void:
	await create_timer(s).timeout


func _idle(limit := 12.0) -> void:
	var end := Time.get_ticks_msec() + int(limit * 1000)
	await process_frame
	while r.busy and Time.get_ticks_msec() < end:
		await process_frame


func _settled() -> void:
	var end := Time.get_ticks_msec() + 4000
	while (r.yaw != r.want_yaw or r.pitch != r.want_pitch) and Time.get_ticks_msec() < end:
		await process_frame


func _move(at: Vector2, by := Vector2.ZERO) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.relative = by
	r._input(e)


func _button(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	r._input(e)


func _click(at: Vector2) -> void:
	_move(at)
	_button(at, true)
	_button(at, false)


func _drag(by: Vector2) -> void:
	var at := Vector2(500, 400)
	_button(at, true)
	for i in 10:
		at += by / 10.0
		_move(at, by / 10.0)
		await process_frame
	_button(at, false)


func _where(id: String) -> Vector2:
	var p := r._find_part(id)
	return r._cam.unproject_position(p.at) if not p.is_empty() else Vector2(-1, -1)


## Hover, check only that lights up, click, wait.
func _do(id: String) -> void:
	var at := _where(id)
	_click(at)
	await _idle()


## How far he's sunk into the mat (metres), from his real vertices.
func _sunk() -> float:
	var low := INF
	var inv := r.global_transform.affine_inverse()
	for mi: MeshInstance3D in meki.call("body").find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Outline") or mi.layers == 0 or not mi.is_visible_in_tree():
			continue
		var xf := inv * mi.global_transform
		var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size(), 5):
			low = minf(low, (xf * v[i]).y)
	return -low


func _run() -> void:
	if not OS.get_user_data_dir().contains("scratchpad") and not OS.get_cmdline_user_args().has("--here"):
		print("This writes a save: run it with HOME set to a scratch folder (or -- --here).")
		quit(2)
		return
	gs = Game.state()
	for f in ["meki_down", "meki_on_bench"]:
		gs.set_flag(f)
	change_scene_to_file("res://crash_site.tscn")
	for i in 30:
		await process_frame
	player = current_scene.get_node("Player")
	meki = get_first_node_in_group("meki")
	var bench: Node = current_scene.get_node("Ship/ShipInterior/Interactables/Workbench")
	r = bench.repair
	_check(r != null and r.scanner != null, "the bench has its scanner")
	_check(bench.get_prompt() == "Scan", "Meki on the bench offers Scan")
	_check(not r.is_open, "nothing starts by itself")
	bench.set_highlighted(true)
	_check(not bench._outlines.is_empty() and (bench._key.get_node("Word") as Label3D).text == "Scan", "he's outlined, with the key and Scan beside it")

	# In, and the scan.
	var t := Time.get_ticks_usec()
	bench.interact(player)
	print("INFO opening blocks for ms ", (Time.get_ticks_usec() - t) / 1000)
	_check(r.hatch != null and r.hatch.nuts.size() == 4 and r.hatch.panel.get_node("Hub").mesh.get_surface_count() > 0, "his own hub and four bolts are the hatch")
	_check(current_scene.get_node("Player/..") != null and get_first_node_in_group("hud").is_busy(), "Gana stays put and the HUD's away")
	await _secs(0.9 + 0.4 + 1.2)
	_check(r.scanner._sheet.visible and r._cam.current, "the sheet of light is crossing him")
	_check(r._scan_mat.get_shader_parameter("level") > 0.5, "and lights him where it touches")
	_check(r.busy, "no touching while it scans")
	await _idle()
	await _secs(0.5)
	_check(gs.has_flag("meki_scanned") and r._view.result_shown(), "then the result")
	var eye := r._cam.global_position

	# Turning.
	await _secs(0.2)
	_check(r.parts().is_empty(), "face on, there's nothing to undo yet")
	var worst := 0.0
	for way: Vector2 in [Vector2(200, 0), Vector2(150, 0), Vector2(0, -160), Vector2(-170, 20), Vector2(0, 330), Vector2(-190, 0), Vector2(0, -170)]:
		await _drag(way)
		for i in 6:
			worst = maxf(worst, _sunk())
			await process_frame
		await _settled()
		worst = maxf(worst, _sunk())
		_check(is_equal_approx(r.yaw, MekiRepair._nearest_yaw(r.yaw)) and r.pitch in r.LEANS, "dragged %s: locks on a portion (%d, %.1f)" % [way, roundi(rad_to_deg(r.yaw)), r.pitch])
	print("INFO deepest into the bench mm ", snappedf(worst * 1000.0, 0.1))
	_check(worst < 0.004, "never into the bench")
	_check(r._cam.global_position.distance_to(eye) < 0.003, "sat back, the view is where it was")
	while not r.on_hatch():
		if absf(r.want_pitch - r.LEAN) > 0.01:
			r.turn_by(0, 1 if r.want_pitch < r.LEAN else -1)
		else:
			r.turn_by(1, 0)
		await _settled()
	await _secs(0.8)
	_check(r.parts().size() == 4, "his side: four nuts to undo")

	# Nuts.
	gs.items.clear()
	_move(_where("nut1"))
	await process_frame
	await process_frame
	var lit := 0
	for o: OutlineSet in r._sets.values():
		lit += int(o._shells[0].visible)
	_check(r.hover == "nut1" and lit == 1, "only the nut under the mouse is outlined")
	_check(r._key.visible, "with its key")
	await _do("nut1")
	_check(r._view.notice_text() == "Socket wrench required." and not gs.has_flag("meki_nut_off_1"), "no ratchet: says so, and nothing moves")
	gs.add_item("ratchet")
	for i in 4:
		var t0 := Time.get_ticks_msec()
		await _do("nut%d" % i)
		if i == 0:
			var took := (Time.get_ticks_msec() - t0) * 0.001
			_check(took > 0.7 and took < 1.6, "a nut takes %.2f s" % took)
			_check(gs.has_flag("meki_nut_off_0") and not gs.has_flag("meki_nut_off_1"), "one nut at a time")
			_check(not r._view.result_shown(), "the result goes once the repair begins")
	_check(r.parts().size() == 1 and r.parts()[0].id == "panel", "all four off: now the panel")

	# Step away half way, and back.
	r.close()
	await _idle()
	_check(not r.is_open and player.get_viewport().get_camera_3d() != r._cam, "Esc: back to Gana")
	_check(bench.get_prompt() == "Repair Meki", "no second scan")
	bench.interact(player)
	await _idle()
	await _secs(0.8)
	_check(r.on_hatch() and r.parts().size() == 1 and r.hatch.nuts[2].get_parent() == r, "as he was left, his nuts on the bench")

	await _do("panel")
	_check(gs.has_flag("meki_panel_off") and r.hatch.panel.get_parent() == r, "the panel's off, on the bench")
	await _secs(0.4)
	_check(r.parts()[0].id == "fuse", "the burnt fuse is in reach")
	await _do("fuse")
	_check(gs.has_flag("meki_fuse_out") and r.hatch.fuse_old.get_parent() == r, "the burnt fuse is out")
	_move(Vector2(5, 5))
	await process_frame
	await process_frame
	_check(not (r.hatch.ghosts["fuse"] as OutlineSet)._shells[0].visible, "no new fuse: no outline for one")
	await _do("slot")
	_check(r._view.notice_text() == "Replacement fuse required." and not gs.has_flag("meki_fuse_in"), "and none is handed out")
	gs.add_item("fuse")
	gs.add_item("fuse")
	_move(Vector2(5, 5))
	await process_frame
	await process_frame
	_check((r.hatch.ghosts["fuse"] as OutlineSet)._shells[0].visible, "with one on him its place is outlined")
	r.use("slot")
	r.use("slot")
	await _idle()
	_check(gs.has_flag("meki_fuse_in") and gs.items.count("fuse") == 1, "fitted: one fuse used, not two")
	await _secs(0.3)
	await _do("weld")
	_check(r._view.notice_text() == "Welding torch required." and not gs.has_flag("meki_fuse_secured"), "no torch: says so")
	gs.add_item("welder")
	_click(_where("weld"))
	await _secs(0.8)
	_check(r._torch.visible and r._torch.lit and r.hatch.welds[0].visible, "the torch is lit and running a bead")
	await _idle()
	_check(gs.has_flag("meki_fuse_secured") and r.hatch.welds[1].visible and not r._torch.visible, "both ends secured")
	await _secs(0.8)
	await _do("panel")
	_check(gs.has_flag("meki_panel_on") and r.hatch.panel.position.length() < 0.001, "the panel's back in its seat")
	await _secs(0.8)
	_check(r.parts().size() == 4 and not meki.get("dead") == false, "four nuts to do up, and he's still out")
	for i in 3:
		await _do("nut%d" % i)
	_check(not gs.meki_online and gs.has_flag("meki_nut_on_2"), "three tight: nothing yet")
	_click(_where("nut3"))
	await _secs(2.0)
	_check(r.busy, "the last one starts him up")
	var end := Time.get_ticks_msec() + 15000
	while not gs.meki_online and Time.get_ticks_msec() < end:
		await process_frame
	_check(gs.meki_online and not meki.get("dead"), "Meki's awake")
	_check(not r.is_open and not r._cam.current, "and the view's back with Gana")
	_check(bench.get_prompt() == "Workbench", "it can't be started again")
	end = Time.get_ticks_msec() + 8000
	print("FAILS ", fails)
	quit(1 if fails else 0)
