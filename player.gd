extends CharacterBody3D

const SPEED = 5.0
const CreekPath := preload("res://world/creek/creek_path.gd")
const WALK_SPEED = 1.4
const JUMP_VELOCITY = 4.5
const MOUSE_SENSITIVITY = 0.003

var has_coffee := false:
	set(value):
		has_coffee = value
		_show_held()
## Id of the book we're carrying (see Library), or "".
var held_book := "":
	set(value):
		held_book = value
		_show_held()

var current_target: Interactable
var _target_usable := false
var _steps: AudioStreamPlayer
## Steps on the ship's deck: the user's cement footsteps recording
## ("FootstepsCement_BW"), cut into single steps (audio/steps/ship_*.wav).
var _ship_steps: AudioStreamPlayer
## Wading the creek: a splash on each step, and a soft swish while moving
## (audio/steps/wade_*.ogg); how deep the water is round his feet.
var _wade_steps: AudioStreamPlayer
var _wade_loop: AudioStreamPlayer
var _wade := 0.0
var _creek: Node3D
var _floor: Object
var _seat: Node3D  # couch seat we're sitting on, if any
var _sit_cam: Camera3D
var _sit_look := Vector2.ZERO  # yaw, pitch offsets while seated
var _bike: Node3D  # the hover bike we're riding, if any (world/vehicles/hoverbike.gd)
var _cooking: Node  # the cooking view, while Gana is at the galley counter (cooking/cook_session.gd)
var _ride_cam: Camera3D  # first-person view while riding
var _ride_look := Vector2.ZERO  # yaw, pitch of the riding view off straight ahead
var _look_idle := 0.0  # seconds since the mouse last turned the riding view
var _pivot_offset := Vector3.ZERO  # the camera pivot's place above Gana


## The camera pivot follows Gana's smoothed position every frame (it's
## top-level, so it doesn't step with the 60 Hz physics); riding, the
## first-person view follows the bike's. Run from the tree's frame signal,
## not _process, so it keeps following while Gana's processing is switched
## off (cutscenes move him that way).
func _follow_camera() -> void:
	if not is_inside_tree():
		return
	pivot.global_position = get_global_transform_interpolated().origin + _pivot_offset
	if _bike and _ride_cam:
		var eye: Transform3D = _bike.get_global_transform_interpolated() * _bike.eye_local()
		var look := Basis(Vector3.UP, _ride_look.x) * Basis(Vector3.RIGHT, _ride_look.y)
		_ride_cam.global_transform = Transform3D(eye.basis * look, eye.origin)


## After a jump (teleport, sitting, getting off): no smoothing across it.
func _jumped() -> void:
	reset_physics_interpolation()
	pivot.global_position = global_position + _pivot_offset

@onready var pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var mesh: Node3D = $Model
@onready var hud: Node = get_tree().get_first_node_in_group("hud")

func _ready() -> void:
	# Smoothed between physics steps on faster screens (see game_state.gd
	# _ready); the camera follows the smoothed position (_process).
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_pivot_offset = pivot.position
	pivot.top_level = true
	pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pivot.global_position = global_position + _pivot_offset
	get_tree().process_frame.connect(_follow_camera)
	_add_key("move_forward", KEY_W)
	_add_key("move_back", KEY_S)
	_add_key("move_left", KEY_A)
	_add_key("move_right", KEY_D)
	_add_key("jump", KEY_SPACE)
	_add_key("walk", KEY_SHIFT)
	_add_key("run", KEY_Q)
	_add_key("interact", KEY_E)
	_add_key("drink", KEY_F)
	_add_key("read", KEY_R)
	_add_key("brake", KEY_B)
	_add_key("headlight", KEY_L)
	# Grab (hold, then move: the heater panel): G or the right mouse button.
	_add_key("grab", KEY_G)
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("grab", rmb)
	Gamepad.bind_all()   # controller buttons and sticks (ui/gamepad.gd)
	spring_arm.add_excluded_object(get_rid())
	spring_arm.collision_mask |= CAMERA_LAYER
	_camera_blockers.call_deferred()
	_setup_footsteps()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Coming from the intro's exterior shot: the montage, the quarters and
	# the window scene (ship/opening_cinematic.gd).
	if get_tree().root.has_meta("opening_cinematic"):
		get_tree().root.remove_meta("opening_cinematic")
		var cine := Node.new()
		cine.name = "OpeningCinematic"
		cine.set_script(load("res://ship/opening_cinematic.gd"))
		get_parent().add_child.call_deferred(cine)
	# Start sat in the pilot seat.
	elif get_tree().root.has_meta("spawn_cockpit"):
		get_tree().root.remove_meta("spawn_cockpit")
		_start_in_pilot_seat.call_deferred()
	# Continuing a saved game: back where we were (GameState.load_game).
	elif get_tree().root.has_meta("load_spawn"):
		var spawn: Dictionary = get_tree().root.get_meta("load_spawn")
		get_tree().root.remove_meta("load_spawn")
		_apply_save.call_deferred(spawn)
		# Saved in the ship during the opening (after the wake-up, before the
		# cockpit beat): the window, beacon gate and cockpit beat still run.
		var gs := Game.state()
		if gs.has_flag("opening_started") and not gs.has_flag("cockpit_briefed") \
				and get_tree().current_scene.scene_file_path == "res://main.tscn":
			var cine := Node.new()
			cine.name = "OpeningCinematic"
			cine.set_script(load("res://ship/opening_cinematic.gd"))
			cine.set("start_at", "free")
			get_parent().add_child.call_deferred(cine)


## The camera sits SHOULDER m to Gana's side; where something's closer
## than that (narrow cockpit, passages), the side offset shrinks so the
## boom never starts on the far side of a wall.
const SHOULDER := 0.5
const SHOULDER_GAP := 0.22


func _fit_shoulder(delta: float) -> void:
	var from := pivot.global_position
	var to := pivot.to_global(Vector3(SHOULDER + SHOULDER_GAP, 0, 0))
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | CAMERA_LAYER, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var want := SHOULDER
	if hit:
		want = clampf(from.distance_to(hit.position) - SHOULDER_GAP, 0.0, SHOULDER)
	# Pull in at once, ease back out.
	var x := spring_arm.position.x
	spring_arm.position.x = want if want < x else move_toward(x, want, delta * 0.8)


## The camera's own collision layer: everything you can see inside the ship
## (models without physics too: the cockpit's wall sections, dashboard,
## the kitchen cabinet and stove, pipes, crates) stops the camera boom, so
## it pulls in toward Gana instead of passing through. Nothing walks on it.
const CAMERA_LAYER := 1 << 18


func _camera_blockers() -> void:
	# The ship's runtime-built parts (cockpit, galley) are added in their
	# own _ready; wait for them.
	for i in 3:
		await get_tree().process_frame
	var scene := get_tree().current_scene
	var ship: Node = null
	for n in ["ShipInterior", "Ship"]:
		ship = scene.get_node_or_null(n) if scene else null
		if ship:
			break
	if ship == null:
		return
	var to_ship := (ship as Node3D).global_transform.affine_inverse()
	var shapes := {}   # [mesh, its scale and mirroring] -> shape
	for mi: MeshInstance3D in ship.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.transparency > 0.0:
			continue
		# Glass, glows and tiny bits don't stop the camera.
		var nm := String(mi.name).to_lower()
		if "glass" in nm or "window" in nm or "windshield" in nm or "glow" in nm or "light" in nm:
			continue
		if mi.get_aabb().size.length() * absf(mi.global_basis.get_scale().x) < 0.25:
			continue
		# In the ship's frame, unscaled (physics mishandles mirrored or
		# scaled concave shapes: the right cockpit wall is a mirror). The
		# scale is baked into the shape and the body only turned and placed,
		# so pieces alike (the ceiling panels) share one shape.
		var xf: Transform3D = to_ship * mi.global_transform
		var turn := xf.basis.orthonormalized()
		if turn.determinant() < 0.0:
			turn = Basis(-turn.x, -turn.y, -turn.z)
		var stretch := turn.inverse() * xf.basis
		var key := [mi.mesh, stretch.x.snappedf(0.0001), stretch.y.snappedf(0.0001), stretch.z.snappedf(0.0001)]
		if not shapes.has(key):
			var faces := _blocker_faces(mi.mesh, xf.basis.get_scale().abs())
			var made: ConcavePolygonShape3D = null
			if not faces.is_empty():
				made = ConcavePolygonShape3D.new()
				made.backface_collision = true
				made.set_faces(Transform3D(stretch, Vector3.ZERO) * faces)
			shapes[key] = made
		if shapes[key] == null:
			continue
		var body := StaticBody3D.new()
		body.name = "CameraBlocker"
		body.collision_layer = CAMERA_LAYER
		body.collision_mask = 0
		body.transform = Transform3D(turn, xf.origin)
		var cs := CollisionShape3D.new()
		cs.shape = shapes[key]
		body.add_child(cs)
		ship.add_child(body)


## Meshes with more triangles than this block the camera with one of their
## own distance versions (LODs), the simplest that stays within
## BLOCKER_ERROR metres of the full surface. Every triangle counts at load:
## the ceiling panels alone (400,000 each) once froze it for 30 seconds.
const BLOCKER_TRIANGLES := 5000
const BLOCKER_ERROR := 0.03


## The triangles that stand in for `mesh` (drawn at `size` scale) as a
## camera blocker.
func _blocker_faces(mesh: Mesh, size: Vector3) -> PackedVector3Array:
	var am := mesh as ArrayMesh
	if am == null:
		return mesh.get_faces()
	var count := 0
	for s in am.get_surface_count():
		count += maxi(am.surface_get_array_index_len(s), am.surface_get_array_len(s)) / 3
	if count <= BLOCKER_TRIANGLES:
		return mesh.get_faces()
	var out := PackedVector3Array()
	for s in am.get_surface_count():
		if am.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var data := RenderingServer.mesh_get_surface(am.get_rid(), s)
		var best := PackedByteArray()
		var best_error := -1.0
		for lod: Dictionary in data.get("lods", []):
			var error := float(lod["edge_length"]) * maxf(size.x, maxf(size.y, size.z))
			if error <= BLOCKER_ERROR and error > best_error:
				best = lod["index_data"]
				best_error = error
		var arrays := am.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx := PackedInt32Array()
		if best.is_empty():
			if arrays[Mesh.ARRAY_INDEX] != null:
				idx = arrays[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				out.append_array(verts)
				continue
		elif verts.size() <= 65536:   # stored as 16-bit
			idx.resize(best.size() / 2)
			for i in idx.size():
				idx[i] = best.decode_u16(i * 2)
		else:
			idx = best.to_int32_array()
		var from := out.size()
		out.resize(from + idx.size())
		for i in idx.size():
			out[from + i] = verts[idx[i]]
	return out


func _apply_save(spawn: Dictionary) -> void:
	if spawn.get("riding", false):
		var bike := get_tree().get_first_node_in_group("hoverbike")
		if bike:
			var clock0 := get_tree().get_first_node_in_group("day_night")
			if clock0 and spawn.has("hour"):
				clock0.set_hour(float(spawn["hour"]))
			pivot.rotation = Vector3(float(spawn.get("pitch", -0.15)), float(spawn.get("yaw", 0.0)), 0.0)
			mount(bike, true)
			return
	var clock := get_tree().get_first_node_in_group("day_night")
	if clock and spawn.has("hour"):
		clock.set_hour(float(spawn["hour"]))
	if spawn.get("pilot_seat", false):
		var seat := get_tree().get_first_node_in_group("pilot_seat")
		if seat:
			sit(seat)
			return
	var p: Array = spawn.get("position", [])
	if p.size() == 3:
		global_position = Vector3(p[0], p[1], p[2])
		_jumped()
	velocity = Vector3.ZERO
	pivot.rotation = Vector3(float(spawn.get("pitch", pivot.rotation.x)), float(spawn.get("yaw", pivot.rotation.y)), 0.0)
	mesh.rotation.y = float(spawn.get("model_yaw", mesh.rotation.y))

func _start_in_pilot_seat() -> void:
	var seat := get_tree().get_first_node_in_group("pilot_seat")
	if seat:
		sit(seat)


func _add_key(action: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = key
	InputMap.action_add_event(action, ev)

func _input(event: InputEvent) -> void:
	Gamepad.note(event)


## The right stick turns the view (the mouse does it in the input handlers).
func _process(delta: float) -> void:
	if hud.is_busy() or process_mode == Node.PROCESS_MODE_DISABLED:
		return
	var turn := Gamepad.look(delta)
	if turn == Vector2.ZERO:
		return
	if _seat:
		if _seat.has_method("captures_look") and _seat.captures_look():
			return
		var lim := Vector4(1.1, 1.1, 0.5, 0.45)
		if _seat.has_method("look_limits"):
			lim = _seat.look_limits()
		_sit_look.x = clampf(_sit_look.x + turn.x, -lim.x, lim.y)
		_sit_look.y = clampf(_sit_look.y + turn.y, -lim.z, lim.w)
		_aim_sit_cam()
	elif _bike:
		_ride_look.x = clampf(_ride_look.x + turn.x, -1.7, 1.7)
		_ride_look.y = clampf(_ride_look.y + turn.y, -0.7, 0.55)
		_look_idle = 0.0
	elif not _cooking:
		pivot.rotate_y(turn.x)
		pivot.rotation.x = clamp(pivot.rotation.x + turn.y, deg_to_rad(-60), deg_to_rad(30))


func _unhandled_input(event: InputEvent) -> void:
	if hud.is_busy():
		return
	if _seat:
		_seated_input(event)
		return
	if _bike:
		_riding_input(event)
		return
	if _cooking:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		pivot.rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		pivot.rotation.x = clamp(pivot.rotation.x - event.relative.y * MOUSE_SENSITIVITY, deg_to_rad(-60), deg_to_rad(30))
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("interact") and current_target and current_target.can_interact(self) and _has_power(current_target):
		current_target.interact(self)
		if mesh.has_method("play_action"):
			mesh.play_action("Interact")
	if event.is_action_pressed("drink") and has_coffee:
		has_coffee = false
		pass   # (his line here is held back for now: ui/hud.gd THOUGHTS)
	if event.is_action_pressed("read") and held_book != "":
		hud.open_book(held_book)

func _physics_process(delta: float) -> void:
	var busy: bool = hud.is_busy()
	if _seat:
		_update_seated_prompt()
		return
	if _bike:
		_riding_update(delta)
		return
	if _cooking:
		hud.set_prompt("")
		return

	if _climb_t >= 0.0:
		_climbing(delta)
		return

	if not is_on_floor():
		velocity += get_gravity() * delta
	_wading(delta)

	var input_dir := Vector2.ZERO if busy else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := pivot.global_transform.basis * Vector3(input_dir.x, 0, input_dir.y)
	direction.y = 0
	direction = direction.normalized()

	# Climbing onto rocks, logs and ledges: Space while walking into one
	# (up to CLIMB_HIGH), or just walking into a low one (up to CLIMB_STEP).
	if not busy and direction and Input.is_action_just_pressed("jump") and _try_climb(direction, CLIMB_HIGH):
		return
	if not busy and direction and is_on_floor() and is_on_wall() and get_wall_normal().dot(direction) < -0.5 \
			and _try_climb(direction, CLIMB_STEP):
		return

	if not busy and Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		if mesh.has_method("play_jump"):
			mesh.play_jump(Vector2(velocity.x, velocity.z).length() > SPEED * 0.55)

	if direction:
		# Walk by default; hold Q to run.
		var speed := SPEED if Input.is_action_pressed("run") else WALK_SPEED
		speed *= Game.state().modifier("move_speed")   # food and drink (game_state.gd)
		# Wading the creek: slower the deeper it is (half speed at thigh deep).
		speed *= lerpf(1.0, 0.5, smoothstep(0.05, 0.6, _wade))
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
		mesh.rotation.y = lerp_angle(mesh.rotation.y, atan2(-direction.x, -direction.z), 10 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		velocity.z = move_toward(velocity.z, 0, SPEED)

	move_and_slide()
	# What Gana is standing on (for the footstep sounds), looked up every
	# frame. Floor snapping doesn't always report a slide collision, so a
	# remembered floor went stale: after stepping on a rock, every later
	# step still counted as the rock and the grass went silent.
	_floor = _ground_below() if is_on_floor() else null
	mesh.set_move(Vector2(velocity.x, velocity.z).length() / SPEED)
	_fit_shoulder(delta)
	# Hide the body when a wall shoves the camera right up against it.
	mesh.visible = spring_arm.get_hit_length() > 0.9
	_update_target(busy)

# ------------------------------------------------------------------ climbing

## Highest ledge Gana climbs onto (Space), and the highest he steps up onto
## just by walking into it (metres above his feet).
const CLIMB_HIGH := 1.8
const CLIMB_STEP := 0.6
const CLIMB_LOW := 0.3
## Seconds to climb a metre (and the least a climb takes).
const CLIMB_TIME := 0.4

var _climb_t := -1.0
var _climb_len := 0.0
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO


## Is there a top to climb onto just ahead (within `most` of his feet), with
## room to stand on it? Then climb.
func _try_climb(dir: Vector3, most: float) -> bool:
	var cs := get_node_or_null("CollisionShape3D") as CollisionShape3D
	var cap := cs.shape as CapsuleShape3D if cs else null
	if cap == null:
		return false
	var feet := global_position.y + cs.position.y - cap.height * 0.5
	var space := get_world_3d().direct_space_state
	for reach: float in [cap.radius + 0.2, cap.radius + 0.45, cap.radius + 0.7, cap.radius + 1.0]:
		var over: Vector3 = global_position + dir * reach
		var q := PhysicsRayQueryParameters3D.create(Vector3(over.x, feet + most + 0.4, over.z), Vector3(over.x, feet + CLIMB_LOW - 0.05, over.z))
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.55:
			continue
		var top: Vector3 = hit["position"]
		var rise := top.y - feet
		if rise < CLIMB_LOW or rise > most:
			continue
		# Room to stand there.
		# (A slimmer body than his own, so a bumpy or rounded top still has
		# room; tried a little higher if it touches.)
		var slim := CapsuleShape3D.new()
		slim.radius = cap.radius * 0.75
		slim.height = cap.height - (cap.radius - slim.radius) * 2.0 - 0.1
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = slim
		sq.exclude = [get_rid()]
		var target := Vector3.INF
		for lift: float in [0.08, 0.2, 0.35]:
			var t := Vector3(top.x, top.y + (global_position.y - feet) + lift, top.z)
			sq.transform = Transform3D(cs.global_basis, t + cs.position)
			if space.intersect_shape(sq, 1).is_empty():
				target = t
				break
		if target == Vector3.INF:
			continue
		_climb_from = global_position
		_climb_to = target
		_climb_len = maxf(CLIMB_TIME * rise, 0.18)
		_climb_t = 0.0
		velocity = Vector3.ZERO
		mesh.rotation.y = atan2(-dir.x, -dir.z)
		if mesh.has_method("play_jump"):
			mesh.play_jump(false)
		return true
	return false


## Up first, then over onto the top.
func _climbing(delta: float) -> void:
	_climb_t = minf(_climb_t + delta / _climb_len, 1.0)
	var up := smoothstep(0.0, 0.7, _climb_t)
	var over := smoothstep(0.45, 1.0, _climb_t)
	var p := _climb_from.lerp(_climb_to, over)
	p.y = lerpf(_climb_from.y, _climb_to.y, up)
	global_position = p
	velocity = Vector3.ZERO
	mesh.set_move(0.0)
	if _climb_t >= 1.0:
		_climb_t = -1.0
		apply_floor_snap()
	_update_target(hud.is_busy())


# Picks the in-range interactable closest to where the camera is facing.
func _update_target(busy: bool) -> void:
	var previous := current_target
	current_target = null
	if not busy:
		var forward := -pivot.global_transform.basis.z
		forward.y = 0
		forward = forward.normalized()
		var best_facing := 0.3
		for node in get_tree().get_nodes_in_group("interactables"):
			var to: Vector3 = node.global_position - global_position
			to.y = 0
			var dist := to.length()
			if dist > node.interact_range:
				continue
			var facing := forward.dot(to / dist) if dist > 0.01 else 1.0
			if facing > best_facing:
				best_facing = facing
				current_target = node

	# The thing Gana is looking at glows, with a tiny [E] above it when it
	# can be used (interactable.gd).
	var usable := current_target != null and current_target.can_interact(self) and _has_power(current_target)
	if current_target != previous or usable != _target_usable:
		if previous and is_instance_valid(previous) and previous != current_target:
			previous.set_highlighted(false)
		if current_target:
			current_target.set_highlighted(true, usable)
	_target_usable = usable
	if current_target == null:
		hud.set_prompt("")
	elif not _has_power(current_target):
		hud.set_prompt(current_target.get_prompt() + "   (no power)")
	elif current_target.can_interact(self):
		hud.set_prompt("[E] " + current_target.get_prompt())
	else:
		hud.set_prompt(current_target.get_prompt())

# Random grass step samples, triggered by the model's footstep signal.
func _setup_footsteps() -> void:
	var random := AudioStreamRandomizer.new()
	random.random_pitch = 1.12
	random.random_volume_offset_db = 2.0
	for i in 6:
		random.add_stream(i, load("res://audio/steps/grass_%d.ogg" % (i + 1)))
	_steps = AudioStreamPlayer.new()
	_steps.stream = random
	add_child(_steps)
	var deck := AudioStreamRandomizer.new()
	deck.random_pitch = 1.08
	deck.random_volume_offset_db = 2.0
	for i in 8:
		deck.add_stream(i, load("res://audio/steps/ship_%d.wav" % (i + 1)))
	_ship_steps = AudioStreamPlayer.new()
	_ship_steps.stream = deck
	add_child(_ship_steps)
	var splash := AudioStreamRandomizer.new()
	splash.random_pitch = 1.1
	splash.random_volume_offset_db = 2.0
	for i in 4:
		splash.add_stream(i, load("res://audio/steps/wade_%d.ogg" % (i + 1)))
	_wade_steps = AudioStreamPlayer.new()
	_wade_steps.stream = splash
	add_child(_wade_steps)
	var swish := (load("res://audio/steps/wade_loop.ogg") as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	swish.loop = true
	_wade_loop = AudioStreamPlayer.new()
	_wade_loop.stream = swish
	_wade_loop.volume_db = -60.0
	add_child(_wade_loop)
	if mesh.has_signal("footstep"):
		mesh.footstep.connect(_on_footstep)

## The collider straight below Gana's feet (the capsule's centre is 1 m
## above them), else this frame's floor collision, else the last floor.
func _ground_below() -> Object:
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 1.3)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		return hit.collider
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.7:
			return c.get_collider()
	return _floor


## How deep Gana stands in the creek, and the swish of the water round his
## legs while he moves through it (louder the faster and deeper).
func _wading(delta: float) -> void:
	_wade = _creek_depth()
	if _wade_loop == null:
		return
	var moving := Vector2(velocity.x, velocity.z).length()
	var loud := smoothstep(0.05, 0.3, _wade) * smoothstep(0.3, 2.5, moving)
	var target := lerpf(-40.0, -12.0, loud)
	_wade_loop.volume_db = move_toward(_wade_loop.volume_db, target, 60.0 * delta)
	if loud > 0.0 and not _wade_loop.playing:
		_wade_loop.play()
	elif loud == 0.0 and _wade_loop.playing and _wade_loop.volume_db <= -39.0:
		_wade_loop.stop()


## How deep the creek (world/creek/creek.gd, in the "creek" group) is round
## Gana's feet (1 m below his capsule's centre); 0 where there's no creek.
func _creek_depth() -> float:
	if _creek == null or not is_instance_valid(_creek):
		_creek = get_tree().get_first_node_in_group("creek") as Node3D
		if _creek == null:
			return 0.0
	return CreekPath.wade_depth(_creek.to_local(global_position - Vector3(0.0, 1.0, 0.0)))


func _on_footstep() -> void:
	if _wade > 0.08 and _wade_steps:
		var running := Vector2(velocity.x, velocity.z).length() > SPEED * 0.4
		_wade_steps.volume_db = (-8.0 if running else -13.0) + lerpf(-4.0, 0.0, smoothstep(0.08, 0.5, _wade))
		_wade_steps.play()
		return
	if _floor is Node and (_floor as Node).is_in_group("grass_surface"):
		var running := Vector2(velocity.x, velocity.z).length() > SPEED * 0.55
		_steps.volume_db = -6.0 if running else -11.0
		_steps.play()
	elif _floor is Node and _on_ship_floor():
		var running := Vector2(velocity.x, velocity.z).length() > SPEED * 0.55
		_ship_steps.volume_db = -8.0 if running else -13.0
		_ship_steps.play()


## Standing on the ship's deck: aboard in space (no OutdoorMusic: every floor
## is the ship's), or inside the wreck's hull at the crash site.
func _on_ship_floor() -> bool:
	var site := get_tree().current_scene
	var music := site.get_node_or_null("OutdoorMusic") if site else null
	if music == null or not music.has_method("is_outside"):
		return true
	return not music.call("is_outside")

# ---------- sitting ----------

## Sit on a couch seat: first-person view toward the holo-table, and the
## hologram turns to face us. E then works the media player; Space stands.
func sit(seat: Node3D) -> void:
	_seat = seat
	velocity = Vector3.ZERO
	mesh.set_move(0.0)
	mesh.visible = false
	global_position = seat.global_position + Vector3(0, 0.5, 0)
	_jumped()
	if not _sit_cam:
		_sit_cam = Camera3D.new()
		_sit_cam.fov = 70
		_sit_cam.near = 0.05
		get_parent().add_child(_sit_cam)
	_sit_look = Vector2.ZERO
	_aim_sit_cam()
	_sit_cam.make_current()
	if seat.has_method("on_sit"):
		seat.on_sit(self)


func stand() -> void:
	var seat := _seat
	_seat = null
	if seat.has_method("on_stand"):
		seat.on_stand(self)
	if seat.has_method("stand_position"):
		var spot: Transform3D = seat.stand_position()
		global_position = spot.origin
		_jumped()
		var face := -spot.basis.z
		var y := atan2(-face.x, -face.z)
		pivot.rotation = Vector3(-0.15, y, 0)
		mesh.rotation.y = y
		mesh.visible = true
		($CameraPivot/SpringArm3D/Camera3D as Camera3D).make_current()
		return
	# Step off the couch toward the room.
	var ahead: Vector3 = seat.look_target() - seat.global_position
	ahead.y = 0
	ahead = ahead.normalized()
	global_position = seat.global_position + ahead * 0.85 + Vector3(0, 1.0, 0)
	_jumped()
	var yaw := atan2(-ahead.x, -ahead.z)
	pivot.rotation = Vector3(-0.15, yaw, 0)
	mesh.rotation.y = yaw
	mesh.visible = true
	($CameraPivot/SpringArm3D/Camera3D as Camera3D).make_current()


func _aim_sit_cam() -> void:
	var eye: Vector3 = _seat.eye_position()
	_sit_cam.global_position = eye
	_sit_cam.look_at(_seat.look_target())
	_sit_cam.rotate_y(_sit_look.x)
	_sit_cam.rotate_object_local(Vector3.RIGHT, _sit_look.y)


## Point the seated camera again (seats call this when they change view).
func reaim() -> void:
	_sit_look = Vector2.ZERO
	_aim_sit_cam()


func _seated_input(event: InputEvent) -> void:
	# The seat gets first go (e.g. the pilot seat's menu and panel).
	if _seat.has_method("seated_input") and _seat.seated_input(self, event):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Yaw either way, pitch down and up (a seat can widen them).
		var lim := Vector4(1.1, 1.1, 0.5, 0.45)
		if _seat.has_method("look_limits"):
			lim = _seat.look_limits()
		_sit_look.x = clampf(_sit_look.x - event.relative.x * MOUSE_SENSITIVITY, -lim.x, lim.y)
		_sit_look.y = clampf(_sit_look.y - event.relative.y * MOUSE_SENSITIVITY, -lim.z, lim.w)
		_aim_sit_cam()
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("jump") or event.is_action_pressed("move_back"):
		stand()
	elif event.is_action_pressed("interact") and _seat.has_method("media"):
		var media: Node = _seat.media()
		if media and _has_power(media):
			media.interact(self)
	elif event.is_action_pressed("read") and held_book != "":
		hud.open_book(held_book)


func _update_seated_prompt() -> void:
	current_target = null
	if _seat.has_method("seated_prompt"):
		hud.set_prompt(_seat.seated_prompt(self))
		return
	var media: Node = _seat.media()
	var text := "[Space] Stand up"
	if held_book != "":
		text = "[R] Read      " + text
	if media and _has_power(media):
		text = "[E] " + media.get_prompt() + "      " + text
	hud.set_prompt(text)


func _show_held() -> void:
	var lines := PackedStringArray()
	if has_coffee:
		lines.append("Coffee   [F] Drink")
	if held_book != "":
		lines.append("%s   [R] Read" % Library.find(held_book).title)
	hud.set_held("\n".join(lines))


func _has_power(target: Interactable) -> bool:
	return not target.needs_power or Game.state().power_restored


# ---------- cooking ----------

## At the galley counter (cooking/cook_session.gd runs the view): Gana
## stands still, out of sight of the cooking camera, and the session takes
## the mouse.
func start_cooking(session: Node) -> void:
	_cooking = session
	velocity = Vector3.ZERO
	mesh.set_move(0.0)
	mesh.visible = false
	if current_target and is_instance_valid(current_target):
		current_target.set_highlighted(false)
	current_target = null
	_target_usable = false


func stop_cooking() -> void:
	_cooking = null
	mesh.visible = true
	($CameraPivot/SpringArm3D/Camera3D as Camera3D).make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ---------- riding the hover bike ----------

## Get on the hover bike: a first-person view from the seat, past the
## handlebars (the bike places it: ride_follow). Gana's body is hidden, as
## in the other seats.
func mount(bike: Node3D, _instant := false) -> void:
	_bike = bike
	velocity = Vector3.ZERO
	if _wade_loop:
		_wade_loop.stop()
	mesh.set_move(0.0)
	mesh.visible = false
	($CollisionShape3D as CollisionShape3D).disabled = true
	bike.mount(self)
	if _ride_cam == null:
		_ride_cam = Camera3D.new()
		_ride_cam.name = "RideCamera"
		_ride_cam.near = 0.05
		get_parent().add_child(_ride_cam)
	_ride_cam.fov = RIDE_FOV
	_ride_look = Vector2.ZERO
	_look_idle = 0.0
	ride_follow(bike)
	_jumped()
	_ride_cam.make_current()
	# The bike was the thing being looked at: its outline and [E] go.
	if current_target and is_instance_valid(current_target):
		current_target.set_highlighted(false)
	current_target = null
	_target_usable = false


## Get off on whichever side is clear, standing beside the bike and facing
## the way it points.
func dismount() -> void:
	var bike := _bike
	if bike == null:
		return
	var spot := _dismount_spot(bike)
	bike.dismount()
	_bike = null
	($CollisionShape3D as CollisionShape3D).disabled = false
	global_position = spot
	_jumped()
	velocity = Vector3.ZERO
	var fwd := -bike.global_basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	mesh.rotation = Vector3(0, yaw, 0)
	mesh.visible = true
	pivot.rotation = Vector3(-0.15, yaw, 0)
	($CameraPivot/SpringArm3D/Camera3D as Camera3D).make_current()


## Beside the bike (left, then right, then behind), where Gana's capsule fits
## and there's ground.
func _dismount_spot(bike: Node3D) -> Vector3:
	var space := get_world_3d().direct_space_state
	var shape := PhysicsShapeQueryParameters3D.new()
	shape.shape = ($CollisionShape3D as CollisionShape3D).shape
	shape.exclude = [get_rid(), bike.get_rid()]
	for local in [Vector3(-1.3, 0, 0.3), Vector3(1.3, 0, 0.3), Vector3(0, 0, 2.2), Vector3(-1.3, 0, -1.0), Vector3(1.3, 0, -1.0)]:
		var p: Vector3 = bike.global_transform * local
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 3.0)
		q.exclude = [get_rid(), bike.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var at: Vector3 = hit.position + Vector3.UP * 1.02
		shape.transform = Transform3D(Basis(), at)
		if space.intersect_shape(shape, 1).is_empty():
			return at
	return bike.global_position + Vector3.UP * 2.2


const RIDE_FOV := 74.0
## How much wider the view gets at boost speed (a sense of speed).
const RIDE_FOV_BOOST := 10.0

## Called by the bike each physics frame after it moves: Gana's body goes
## with it (for saving, the compass, the grass) and the camera sits at his
## eyes, tipping with the bike.
func ride_follow(bike: Node3D) -> void:
	global_position = bike.global_position + Vector3.UP * 1.0
	if _ride_cam:
		var eye: Transform3D = bike.eye_transform()
		var look := Basis(Vector3.UP, _ride_look.x) * Basis(Vector3.RIGHT, _ride_look.y)
		_ride_cam.global_transform = Transform3D(eye.basis * look, eye.origin)


func _riding_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_ride_look.x = clampf(_ride_look.x - event.relative.x * MOUSE_SENSITIVITY, -1.7, 1.7)
		_ride_look.y = clampf(_ride_look.y - event.relative.y * MOUSE_SENSITIVITY, -0.7, 0.55)
		_look_idle = 0.0
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("jump"):
		# Starting up: the switch panel's toggles, one at a time.
		_bike.flip_switch()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("headlight"):
		_bike.toggle_headlight()
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("interact"):
		dismount()
		get_viewport().set_input_as_handled()


func _riding_update(delta: float) -> void:
	current_target = null
	hud.set_prompt(_bike.riding_prompt())
	# Once the mouse has been left alone a moment, the view eases back to
	# straight ahead while the bike is moving.
	_look_idle += delta
	var spd: float = absf(float(_bike.get("speed")))
	if _look_idle > 1.0 and spd > 2.0:
		_ride_look = _ride_look.lerp(Vector2.ZERO, clampf(delta * 2.0, 0.0, 1.0))
	var top: float = float(_bike.get("boost_speed"))
	_ride_cam.fov = RIDE_FOV + RIDE_FOV_BOOST * clampf((spd - 8.0) / (top - 8.0), 0.0, 1.0)
