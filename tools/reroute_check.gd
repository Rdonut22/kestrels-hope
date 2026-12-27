extends SceneTree

## The power routing board (ui/reroute_puzzle.gd on
## interactables/routing/routing_board.gd), played without a window:
##   godot --headless --path . --script tools/reroute_check.gd
## Checks the gears really mesh, every section lines up with its terminals,
## power stops while a section is between notches, clicks land on the section
## under the mouse, dragging and turning back work, and solving it lights all
## three outputs and says so once.

var fails := 0
var solved := 0


func _check(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Waits for every section to come to rest.
func _settle(p: Control) -> void:
	for i in 2000:
		await process_frame
		var still := true
		for s: Vector2i in p._goal:
			still = still and p._turn[s] == float(p._goal[s])
		if still:
			return


func _mouse(p: Control, kind: int, at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var e: InputEventMouse
	if kind == 0:
		e = InputEventMouseMotion.new()
	else:
		e = InputEventMouseButton.new()
		(e as InputEventMouseButton).button_index = button
		(e as InputEventMouseButton).pressed = kind == 1
	e.position = at
	p._gui_input(e)


func _run() -> void:
	# The teeth: clear of each other all the way round, and in mesh.
	var g := RoutingBoard.gear_outline(RoutingBoard.GEAR_TEETH, RoutingBoard.MODULE)
	var q := RoutingBoard.gear_outline(RoutingBoard.PINION_TEETH, RoutingBoard.MODULE)
	var at := Vector2.from_angle(RoutingBoard.PINION_DIR) * RoutingBoard.PINION_DIST
	var clash := 0.0
	var reach := 0.0
	for k in 40:
		var a := -k / 40.0 * PI / 2
		var gear := PackedVector2Array()
		var pinion := PackedVector2Array()
		for v in g:
			gear.append(v.rotated(a))
			reach = maxf(reach, v.length())
		for v in q:
			pinion.append(v.rotated(RoutingBoard.pinion_angle(a)) + at)
		for poly in Geometry2D.intersect_polygons(gear, pinion):
			for i in poly.size():
				clash += poly[i].cross(poly[(i + 1) % poly.size()]) * 0.5
	var tip := 0.0
	for v in q:
		tip = maxf(tip, v.length())
	_check(absf(clash) < 1e-8, "gear and pinion teeth never cut into each other")
	_check(reach + tip - RoutingBoard.PINION_DIST > RoutingBoard.MODULE * 1.5, "their teeth are well in mesh")
	_check(is_equal_approx(RoutingBoard.pinion_angle(0.0) - RoutingBoard.pinion_angle(-PI / 2), -TAU), "a quarter turn takes one whole turn of the pinion")

	var p: Control = (load("res://ui/reroute_puzzle.gd") as GDScript).new()
	root.add_child(p)
	p.solved.connect(func() -> void: solved += 1)
	p.open()
	await _frames(3)
	_check(p._goal.size() == 21, "21 sections on the board")
	_check(not p._all_lit() and p._board != null, "it starts unsolved")
	# It starts as the fire left it: every output leads back to cell A, and
	# cell B feeds nothing.
	_check(p._powered.is_empty(), "cell B starts switched out")
	var wired := 0
	for o: Array in p.OUTPUTS:
		var at_end := Vector2i(p.COLS - 1, o[0])
		if not (p._mask(at_end) & 2):
			continue
		var seen := {at_end: true}
		var todo: Array[Vector2i] = [at_end]
		var found := false
		while not todo.is_empty():
			var s: Vector2i = todo.pop_back()
			for d: Array in p.STEPS:
				var n: Vector2i = s + d[1]
				if not (p._mask(s) & d[0]):
					continue
				if p._is_cell_a(n):
					found = true
				elif p._mask(n) & d[2] and not seen.has(n):
					seen[n] = true
					todo.append(n)
		wired += 1 if found else 0
	_check(wired == 3, "all three outputs start wired to cell A (%d)" % wired)
	var shut := true
	var hits := true
	for s: Vector2i in p._goal:
		# The mesh as it stands reaches the sides its mask says.
		var mesh_node: Node3D = p._board._gears[s]
		var type := RoutingBoard.type_of(p.SOLUTION[s.y][s.x])
		var sides := 0
		for d: int in [1, 2, 4, 8]:
			if type & d:
				var v := mesh_node.basis * RoutingBoard._side(d)
				for d2: int in [1, 2, 4, 8]:
					if v.distance_to(RoutingBoard._side(d2)) < 0.001:
						sides |= d2
		shut = shut and sides == p._mask(s)
		var on_screen: Vector2 = p._cam.unproject_position(p._board.cell_centre(s) + Vector3(0, 0, RoutingBoard.WIRE_Z))
		hits = hits and p._board.section_at(p._on_board(on_screen)) == s
		hits = hits and Rect2(Vector2.ZERO, p.size).has_point(on_screen)
	_check(shut, "every cable points where the puzzle says it does")
	_check(hits, "every section is on screen and under its own mouse position")

	# Between notches nothing passes; seated again, it does.
	var first := Vector2i(0, 1)
	var c: Vector3 = p._board.cell_centre(first)
	var screen := func(offset: Vector2) -> Vector2:
		return p._cam.unproject_position(c + Vector3(offset.x, offset.y, RoutingBoard.WIRE_Z))
	while not (p._mask(first) & 8):
		p._nudge(first, 1)
		await _settle(p)
	_check(p._powered.has(first), "the first section takes the feed")
	p._nudge(first, 1)
	await _frames(1)
	while absf(p._turn[first] - roundf(p._turn[first])) < 0.1:
		await _frames(1)
	_check(p._powered.is_empty(), "power's cut while it's between notches")
	await _settle(p)

	# The mouse: a click on, a right click back, and a drag round by hand.
	var was: int = p._goal[first]
	_mouse(p, 1, screen.call(Vector2(0.02, 0)))
	_mouse(p, 2, screen.call(Vector2(0.02, 0)))
	_check(p._goal[first] == was + 1, "a click turns it a quarter clockwise")
	_mouse(p, 1, screen.call(Vector2(0.02, 0)), MOUSE_BUTTON_RIGHT)
	_check(p._goal[first] == was, "a right click turns it back")
	await _settle(p)
	_mouse(p, 1, screen.call(Vector2(0.03, 0)))
	for i in 21:
		_mouse(p, 0, screen.call(Vector2.from_angle(-deg_to_rad(80.0) * i / 20.0) * 0.03))
	_check(p._turn[first] > was + 0.7 and p._turn[first] < was + 1.0, "dragging clockwise carries it round (%.2f)" % (p._turn[first] - was))
	_mouse(p, 2, screen.call(Vector2(0, -0.03)))
	await _settle(p)
	_check(p._goal[first] == was + 1 and p._seated[first], "let go, it drops into the nearest notch")

	# Solve it.
	for s: Vector2i in p._goal:
		var m: int = p.SOLUTION[s.y][s.x]
		for i in 4:
			if RoutingBoard.turned(RoutingBoard.type_of(m), p._goal[s]) == m:
				break
			p._nudge(s, 1)
	await _settle(p)
	_check(p._all_lit() and p._done, "solved: all three outputs lit")
	var t := Time.get_ticks_msec()
	while solved == 0 and Time.get_ticks_msec() - t < 4000:
		await process_frame
	await _frames(5)
	_check(solved == 1, "solved is announced once")
	_check(not p.visible and not root.disable_3d, "the view goes back to the room")
	print("FAILS: ", fails)
	quit(1 if fails else 0)
