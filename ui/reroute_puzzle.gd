extends Control

## Power reroute puzzle in engineering, played close up on the ship's
## routing board (interactables/routing/routing_board.gd): lengths of real
## cable on toothed gears. It starts as the fire left it, every output wired
## to the burnt-out main cell A and backup cell B switched out. Turn the
## sections so power from cell B reaches all three outputs, around cell A. A section only
## carries power while it's seated, its shoes against the terminals; live
## ones arc as they make and break. Emits solved once every output is lit.
##
##   mouse        click a section to turn it a quarter (right click: back),
##                or drag it round by hand; it settles in the nearest notch
##   keyboard     arrows or WASD choose, E turns, G turns back, Esc leaves
##   controller   stick or d-pad choose, south or west turns, right bumper
##                turns back, east leaves
##
## The board has its own small 3D world in a SubViewport, so nothing in the
## room has to move for it; the room isn't drawn while it's up.

signal solved
signal closed

const COLS := RoutingBoard.COLS
const ROWS := RoutingBoard.ROWS
const N := RoutingBoard.N
const E := RoutingBoard.E
const S := RoutingBoard.S
const W := RoutingBoard.W
const NONE := Vector2i(-1, -1)
const STEPS := [[N, Vector2i(0, -1), S], [E, Vector2i(1, 0), W], [S, Vector2i(0, 1), N], [W, Vector2i(-1, 0), E]]

## Where cell B feeds in (row, from the left edge) and the outputs (row,
## off the right edge).
const SOURCE_ROW := 1
const OUTPUTS := [[0, "LIGHTS + LIFE SUPPORT"], [2, "GALLEY + LOUNGE"], [3, "COCKPIT SYSTEMS"]]
## The solved layout, row by row (bit masks); -1 marks dead cells over the
## cracked main cell.
const SOLUTION := [
	[E | W, S | E, W | E, W | E, W | E, N | E | W],
	[W | E, W | N | S, -1, -1, -1, S | W],
	[N | E, N | E, W | E, W | S | E, W | S | E, W | E],
	[E | S, N | W, N | S, N | E, N | E | W, W | E],
]
## How it starts, where that matters: each output's way back to cell A (the
## top one by its right end, the others by its underside), and cell B's
## first section turned away. The rest are scrambled.
const START := {
	Vector2i(5, 0): N | E | S, Vector2i(5, 1): N | W,
	Vector2i(5, 2): E | W, Vector2i(4, 2): N | E | S,
	Vector2i(5, 3): E | W, Vector2i(4, 3): N | E | S,
	Vector2i(1, 1): N | E | S, Vector2i(0, 1): N | S,
}

## Quarter turns a second under the key, and how much quicker the spring
## snaps the roller into its notch over the last of the turn.
const TURN_SPEED := 2.3
const SNAP_SPEED := 7.0
const SNAP_FROM := 0.16
## Turned within this much of a notch, a section is seated (quarter turns).
const SEATED := 0.012
const DRAG_START := 7.0
const CLICK := "res://audio/sfx/click.ogg"
const THUNK := "res://audio/sfx/thunk.ogg"
const SPARK := "res://audio/sfx/spark.ogg"
const POWER_ON := "res://audio/sfx/power_on.ogg"
const FOV := 34.0

var _goal := {}      # section -> quarter turns clockwise it's heading for
var _turn := {}      # section -> where it is (any fraction)
var _seated := {}    # section -> carrying (in a notch)
var _powered := {}
var _live := {}      # contact -> its place on the board, while live
var _lit := [false, false, false]
var _cursor := Vector2i(0, SOURCE_ROW)
var _done := false
var _nav_armed := true
var _press := NONE   # the section held by the mouse
var _press_at := Vector2.ZERO
var _dragging := false
var _drag_angle := 0.0

var _view: SubViewport
var _board: RoutingBoard
var _task := -1      # building the board, in the background
var _cam: Camera3D
var _lean := Vector3.ZERO
var _lamp: SpotLight3D
var _hint: Label
var _flash: OmniLight3D
var _click_wait := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()


## Starts building the board in the background, so opening it later doesn't
## stall (open() waits for it if it has to).
func prepare() -> void:
	if _board:
		return
	_build_view()
	_task = WorkerThreadPool.add_task(_board.build.bind(SOLUTION, SOURCE_ROW, OUTPUTS), true, "Routing board")


## Puts the finished board in its view and draws it once out of sight.
func _take_board() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_view.add_child(_board)
	_scramble()
	_flow()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func open() -> void:
	prepare()
	_take_board()
	_done = false
	_press = NONE
	_dragging = false
	_flow()
	show()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_viewport().disable_3d = true
	_board.key.position = _board.key_seat(_cursor)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	_put_away()
	closed.emit()


func _put_away() -> void:
	hide()
	_press = NONE
	_dragging = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	get_viewport().disable_3d = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if _task >= 0:   # left before it was finished: it has no parent yet
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_board.free()
	if visible:
		get_viewport().disable_3d = false


# ------------------------------------------------------------- the view ---

func _build_view() -> void:
	var box := SubViewportContainer.new()
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.stretch = true
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.handle_input_locally = false
	_view.size = Vector2i(1280, 720)
	box.add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.008, 0.009)
	# A dim room for the metal to reflect.
	var room := ProceduralSkyMaterial.new()
	room.sky_top_color = Color(0.20, 0.20, 0.20)
	room.sky_horizon_color = Color(0.09, 0.08, 0.07)
	room.ground_horizon_color = Color(0.05, 0.045, 0.04)
	room.ground_bottom_color = Color(0.03, 0.03, 0.03)
	var sky := Sky.new()
	sky.sky_material = room
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.35
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_view.add_child(we)
	# One tired work lamp clipped up at the left: it leaves the corners dark.
	var work := SpotLight3D.new()
	work.position = Vector3(-0.75, 0.85, 1.35)
	work.look_at_from_position(work.position, Vector3(0.03, 0, 0))
	work.light_color = Color(1.0, 0.82, 0.58)
	work.light_energy = 2.1
	work.spot_range = 4.0
	work.spot_angle = 27.0
	work.spot_angle_attenuation = 1.4
	work.spot_attenuation = 0.6
	work.shadow_enabled = true
	work.shadow_bias = 0.01
	work.shadow_normal_bias = 0.4
	_view.add_child(work)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.9, -0.3, 1.0)
	fill.light_color = Color(0.62, 0.75, 1.0)
	fill.light_energy = 0.10
	fill.omni_range = 3.0
	_view.add_child(fill)
	# Gana's torch, on the section in hand.
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.94, 0.84)
	_lamp.light_energy = 1.3
	_lamp.spot_range = 1.2
	_lamp.spot_angle = 10.0
	_lamp.spot_angle_attenuation = 0.7
	_view.add_child(_lamp)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(0.72, 0.84, 1.0)
	_flash.omni_range = 0.5
	_flash.light_energy = 0.0
	_flash.visible = false
	_view.add_child(_flash)
	_board = (load("res://interactables/routing/routing_board.tscn") as PackedScene).instantiate()
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.05
	_cam.far = 10.0
	_view.add_child(_cam)
	_cam.make_current()
	_hint = Label.new()
	_hint.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_hint.offset_top = -54
	_hint.offset_bottom = -22
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", preload("res://ui/fonts/JetBrainsMono-Regular.ttf"))
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 0.92))
	_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_hint.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_hint)
	_place_camera(1.0)


## Square on and a little below, far enough back for the whole board, and
## leaning a touch towards the section in hand.
func _place_camera(weight: float) -> void:
	_lean = _lean.lerp(_board.cell_centre(_cursor) * 0.10, weight)
	var aspect := maxf(size.x, 1.0) / maxf(size.y, 1.0)
	var t := tan(deg_to_rad(FOV) * 0.5)
	var back := maxf(0.40 / t, 0.67 / (t * aspect)) + 0.06
	var middle := Vector3(0.025, -0.012, 0.0)
	_cam.position = middle + Vector3(_lean.x, _lean.y - back * 0.16, back)
	_cam.look_at(middle + _lean * 0.5)
	var at := _board.cell_centre(_cursor)
	_lamp.position = _lamp.position.lerp(at + Vector3(0.10, -0.16, 0.75), weight)
	_lamp.look_at(_lamp.position + (at - (at + Vector3(0.10, -0.16, 0.75))))


## Where a point on the screen falls on the board (at the cables' height).
func _on_board(at: Vector2) -> Vector2:
	var from := _cam.project_ray_origin(at)
	var dir := _cam.project_ray_normal(at)
	var hit := from + dir * ((RoutingBoard.WIRE_Z - from.z) / minf(dir.z, -0.001))
	return Vector2(hit.x, hit.y)


# ----------------------------------------------------------- the puzzle ---

# Lay the board out as it starts: START, and every other section turned away
# from its solved position (fixed seed, so it's the same every time).
func _scramble() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4023
	for r in ROWS:
		for c in COLS:
			var m: int = SOLUTION[r][c]
			if m <= 0:
				continue
			var p := Vector2i(c, r)
			var type := RoutingBoard.type_of(m)
			var off := rng.randi_range(1, 3)
			if type == E | W:
				off = 1   # half a turn would leave a straight one solved
			_goal[p] = RoutingBoard.turns_to(type, START[p]) if START.has(p) else RoutingBoard.turns_to(type, m) + off
			_turn[p] = float(_goal[p])
			_seated[p] = true
			_board.set_turn(p, _turn[p])


## Which sides a section connects right now: none while it's off its notch.
func _mask(p: Vector2i) -> int:
	if not _seated.get(p, false):
		return 0
	return RoutingBoard.turned(RoutingBoard.type_of(SOLUTION[p.y][p.x]), roundi(_turn[p]))


## Works out what's live, lights the lamps, and arcs at any contact beside
## `moved` that just made or broke.
func _flow(moved := NONE) -> void:
	_powered.clear()
	var live := {}
	var start := Vector2i(0, SOURCE_ROW)
	if _mask(start) & W:
		live["feed"] = _board.contact_point(start, W)
		_powered[start] = true
		var todo: Array[Vector2i] = [start]
		while not todo.is_empty():
			var p: Vector2i = todo.pop_back()
			for d: Array in STEPS:
				var q: Vector2i = p + d[1]
				if _mask(p) & d[0] and _is_cell_a(q):
					live["cell a %s %s" % [p, d[0]]] = _board.contact_point(p, d[0])   # it arcs, no more
				if not (_mask(p) & d[0]) or not (_mask(q) & d[2]):
					continue
				live[[mini(p.x, q.x), mini(p.y, q.y), d[0] & (E | W) != 0]] = _board.contact_point(p, d[0])
				if not _powered.has(q):
					_powered[q] = true
					todo.append(q)
	for i in OUTPUTS.size():
		var p := Vector2i(COLS - 1, OUTPUTS[i][0])
		_lit[i] = _powered.has(p) and _mask(p) & E != 0
		if _lit[i]:
			live["out%d" % i] = _board.contact_point(p, E)
		_board.set_output(i, _lit[i])
	for p: Vector2i in _turn:
		_board.set_lamp(p, _powered.has(p))
	if moved != NONE:
		for k: Variant in live:
			if not _live.has(k):
				_arc(live[k], moved)
		for k: Variant in _live:
			if not live.has(k):
				_arc(_live[k], moved)
	_live = live


func _is_cell_a(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < COLS and p.y < ROWS and SOLUTION[p.y][p.x] < 0


func _all_lit() -> bool:
	return not _lit.has(false)


## Sends a section on by `quarters` (clockwise; -1 back).
func _nudge(p: Vector2i, quarters: int) -> void:
	if _done or not _goal.has(p):
		return
	# A few turns can be lined up, no more.
	if absf(_goal[p] + quarters - _turn[p]) > 3.0:
		return
	_goal[p] += quarters


## Moves every section that's under way: driven round by the key at a steady
## pace, then snapped home by the detent.
func _drive(delta: float) -> void:
	for p: Vector2i in _goal:
		if _dragging and p == _press:
			continue
		var to := float(_goal[p])
		var from: float = _turn[p]
		if from == to:
			continue
		var speed := TURN_SPEED if absf(to - from) > SNAP_FROM else SNAP_SPEED
		_move(p, move_toward(from, to, speed * delta))
		if _turn[p] == to:
			_play(THUNK, -13.0, randf_range(1.5, 1.7))
			_rumble(0.25, 0.1, 0.06)


## Puts a section at `turn`: teeth ticking past, contact broken as it leaves
## a notch and made as it lands in one.
func _move(p: Vector2i, turn: float) -> void:
	var teeth := RoutingBoard.GEAR_TEETH / 4.0
	if floori(turn * teeth) != floori(_turn[p] * teeth) and _click_wait <= 0.0:
		_play(CLICK, -21.0, randf_range(1.7, 2.1))
		_click_wait = 0.03
	_turn[p] = turn
	_board.set_turn(p, turn)
	var seated := absf(turn - roundf(turn)) < SEATED
	if seated != _seated[p]:
		_seated[p] = seated
		_flow(p)
		if _all_lit() and not _done:
			_finish()


func _finish() -> void:
	_done = true
	_press = NONE
	_dragging = false
	_play(POWER_ON, -6.0, 1.0)
	await get_tree().create_timer(1.8).timeout
	_put_away()
	solved.emit()


# --------------------------------------------------------------- effects ---

## An arc at a contact, if it's one of the moved section's own.
func _arc(at: Vector3, moved: Vector2i) -> void:
	var c := _board.cell_centre(moved)
	if Vector2(at.x - c.x, at.y - c.y).length() > RoutingBoard.CELL * 0.62 or not visible:
		return
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.amount = 14
	sparks.lifetime = 0.35
	sparks.explosiveness = 0.95
	sparks.direction = Vector3(0, 0.2, 1)
	sparks.spread = 75.0
	sparks.initial_velocity_min = 0.15
	sparks.initial_velocity_max = 0.7
	sparks.gravity = Vector3(0, -2.5, 0)
	sparks.scale_amount_min = 0.4
	sparks.scale_amount_max = 1.0
	var dot := QuadMesh.new()
	dot.size = Vector2(0.0022, 0.0022)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	hot.albedo_color = Color(1.0, 0.86, 0.6)
	dot.material = hot
	sparks.mesh = dot
	_view.add_child(sparks)
	sparks.position = at
	sparks.emitting = true
	get_tree().create_timer(1.0).timeout.connect(sparks.queue_free)
	_flash.position = at + Vector3(0, 0, 0.03)
	_flash.light_energy = 1.2
	_flash.visible = true
	_play(SPARK, -17.0, randf_range(1.2, 1.5))


func _play(path: String, db: float, pitch: float) -> void:
	var a := AudioStreamPlayer.new()
	a.stream = load(path)
	a.bus = AudioHub.BUS_SFX
	a.volume_db = db
	a.pitch_scale = pitch
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()


func _rumble(weak: float, strong: float, seconds: float) -> void:
	if not Gamepad.using_pad:
		return
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, weak, strong, seconds)


# ---------------------------------------------------------------- hands ---

## The next section that way from the cursor, stepping over dead cells.
func _step(d: Vector2i) -> void:
	var p := _cursor + d
	while p.x >= 0 and p.y >= 0 and p.x < COLS and p.y < ROWS:
		if _goal.has(p):
			_cursor = p
			return
		p += d


func _gui_input(event: InputEvent) -> void:
	if _done or _board == null:
		return
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		var p := _board.section_at(_on_board(b.position))
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed and p != NONE:
				_cursor = p
				_press = p
				_press_at = b.position
				_dragging = false
			elif not b.pressed and _press != NONE:
				if _dragging:
					_goal[_press] = roundi(_turn[_press])
				else:
					_nudge(_press, 1)
				_press = NONE
				_dragging = false
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed and p != NONE and _press == NONE:
			_cursor = p
			_nudge(p, -1)
		accept_event()
	elif event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if _press == NONE:
			var p := _board.section_at(_on_board(m.position))
			if p != NONE and not Gamepad.using_pad:
				_cursor = p
		else:
			_drag(m.position)
		accept_event()


## Turning the section held by hand: it follows the mouse round its middle.
func _drag(at: Vector2) -> void:
	var c := _board.cell_centre(_press)
	var arm := _on_board(at) - Vector2(c.x, c.y)
	if not _dragging:
		if at.distance_to(_press_at) < DRAG_START:
			return
		_dragging = true
		_drag_angle = (_on_board(_press_at) - Vector2(c.x, c.y)).angle()
	if arm.length() < 0.008:
		return   # too near the middle to tell which way it's going
	var by := wrapf(arm.angle() - _drag_angle, -PI, PI)
	_drag_angle = arm.angle()
	_move(_press, _turn[_press] - by / (PI / 2))


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# The mouse is _gui_input's; the stick is read in _process.
	if event is InputEventMouse or event is InputEventJoypadMotion:
		return
	var handled := true
	if event.is_action_pressed("ui_cancel"):
		if not _done:
			close()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("move_left"):
		_step(Vector2i.LEFT)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("move_right"):
		_step(Vector2i.RIGHT)
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("move_forward"):
		_step(Vector2i.UP)
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_back"):
		_step(Vector2i.DOWN)
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		_nudge(_cursor, 1)
	elif InputMap.has_action("grab") and event.is_action_pressed("grab"):
		_nudge(_cursor, -1)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_take_board()
	if not visible or _board == null:
		return
	_click_wait -= delta
	_drive(delta)
	_read_stick()
	_place_camera(1.0 - exp(-delta * 5.0))
	# The key goes to the section in hand and turns with its pinion.
	var seat := _board.key_seat(_cursor)
	var off := Vector2(_board.key.position.x - seat.x, _board.key.position.y - seat.y).length()
	var xy := _board.key.position.lerp(seat, 1.0 - exp(-delta * 16.0))
	_board.key.position = Vector3(xy.x, xy.y, clampf(off * 0.8, 0.0, 0.03))
	_board.key.rotation.z = RoutingBoard.pinion_angle(-float(_turn[_cursor]) * PI / 2)
	_flash.light_energy = move_toward(_flash.light_energy, 0.0, delta * 12.0)
	_flash.visible = _flash.light_energy > 0.0
	_update_hint()


func _read_stick() -> void:
	var v := Vector2.ZERO
	for d in Input.get_connected_joypads():
		var s := Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
		if s.length() > v.length():
			v = s
	if v.length() < 0.35:
		_nav_armed = true
	elif v.length() > 0.6 and _nav_armed:
		_nav_armed = false
		_step(Vector2i(int(signf(v.x)), 0) if absf(v.x) > absf(v.y) else Vector2i(0, int(signf(v.y))))


func _update_hint() -> void:
	if _done:
		_hint.text = "Backup cell online"
	elif Gamepad.using_pad:
		_hint.text = "%s: turn     ·     %s: turn back     ·     D-pad: select     ·     %s: step away" % [
			Gamepad.button_name(JOY_BUTTON_A), Gamepad.button_name(JOY_BUTTON_RIGHT_SHOULDER), Gamepad.button_name(JOY_BUTTON_B)]
	else:
		_hint.text = "Click or E: turn     ·     Right click or G: turn back     ·     Drag: turn by hand     ·     Esc: step away"
