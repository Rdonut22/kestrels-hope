extends CharacterBody3D

## Meki: the ship's drone, and also the voice of the ship's computer. In
## space he's awake from the start (the opening turns him on: wake_quiet).
## The crash knocks him out (GameState.meki_online false, flag "meki_down");
## repaired on the crashed ship's workbench (interactables/meki_repair) he wakes and
## floats along after Gana, bobbing and keeping an eye on him. E talks to
## him (see meki_talk.gd).

const MODEL := "res://characters/meki/meki.glb"
const PAINT := "res://characters/meki/meki_paint.gdshader"
const SCALE := 0.7

var dead := true
var _model: Node3D
var _glow_mats: Array[StandardMaterial3D] = []
var _lens_mats: Array[StandardMaterial3D] = []
var _hover := 0.0
var _sfx: AudioStreamPlayer3D
var _player: Node3D
var _spark_light: OmniLight3D
## While set, Meki hovers here (e.g. jacked into a computer) instead of
## following Gana; `_hold_look` is what he faces.
var _hold := Vector3.INF
var _hold_look := Vector3.ZERO
## Docked exactly in place (plugged in), no drifting or bobbing.
var _docked := false
var _arm: Node3D
## Where Gana has been walking (open floor, newest last); when a wall cuts
## Meki off he pops back onto this trail instead of grinding into it.
var _trail: Array[Vector3] = []
var _trail_timer := 0.0
var _blocked := 0.0
var _flash: Node3D
var _flash_tween: Tween
var _flash_target := Vector3.INF


func _enter_tree() -> void:
	add_to_group("meki")


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	# His own layer: the player walks through him, doors still notice him.
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.18
	shape.shape = ball
	add_child(shape)
	_build_model()
	_arm = Node3D.new()
	_arm.name = "JackArm"
	_arm.set_script(load("res://characters/meki/jack_arm.gd"))
	_arm.set("reach", 0.5)
	add_child(_arm)
	_sfx = AudioStreamPlayer3D.new()
	_sfx.unit_size = 4.0
	add_child(_sfx)
	if Game.state().meki_online:
		dead = false
		_set_glow(1.0)
		_add_talk()
	else:
		# Slumped on the bench, lights out.
		_model.rotation = Vector3(0.35, 0.4, 0.75)
		_set_glow(0.0)


func _build_model() -> void:
	_model = Node3D.new()
	add_child(_model)
	var scene: Node3D = (load(MODEL) as PackedScene).instantiate()
	_model.add_child(scene)
	scene.scale = Vector3.ONE * SCALE
	# Centre the model on this node.
	var box := AABB()
	var first := true
	var to_model := _model.global_transform.affine_inverse()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = to_model * mi.global_transform * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	scene.position = -box.get_center()
	var paint: Shader = load(PAINT)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if not m:
				continue
			if m.albedo_texture:
				# Beige paint, rust and grime over the original metal.
				var pm := ShaderMaterial.new()
				pm.shader = paint
				pm.set_shader_parameter("detail", m.albedo_texture)
				if m.normal_texture:
					pm.set_shader_parameter("normal_tex", m.normal_texture)
					pm.set_shader_parameter("has_normal", true)
				mi.set_surface_override_material(i, pm)
			elif m.resource_name.begins_with("light") or m.resource_name == "Verre":
				var own := m.duplicate() as StandardMaterial3D
				own.emission_enabled = true
				mi.set_surface_override_material(i, own)
				if m.resource_name == "Verre":
					own.emission = Color(0.3, 0.8, 1.0)
					_lens_mats.append(own)
				else:
					own.emission = Color(1.0, 0.75, 0.25)
					_glow_mats.append(own)


func _set_glow(amount: float) -> void:
	for m in _glow_mats:
		m.emission_energy_multiplier = 2.5 * amount
	for m in _lens_mats:
		m.emission_energy_multiplier = 3.0 * amount


## Little sparks and sounds while he's being repaired on the bench.
func repair_fx(kind: String) -> void:
	_play("res://audio/sfx/%s.ogg" % ("weld" if kind == "weld" else "click"))
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.amount = 40 if kind == "weld" else 18
	sparks.lifetime = 0.6
	sparks.explosiveness = 0.2 if kind == "weld" else 0.9
	sparks.direction = Vector3.UP
	sparks.spread = 70.0
	sparks.initial_velocity_min = 1.0
	sparks.initial_velocity_max = 2.5
	sparks.gravity = Vector3(0, -6, 0)
	sparks.scale_amount_min = 0.01
	sparks.scale_amount_max = 0.025
	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dot.radial_segments = 4
	dot.rings = 2
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(1.0, 0.75, 0.35)
	dot.material = hot
	sparks.mesh = dot
	sparks.position = Vector3(0, 0.12, 0)
	add_child(sparks)
	sparks.emitting = true
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.6, 0.8, 1.0) if kind == "weld" else Color(1.0, 0.8, 0.5)
	flash.omni_range = 2.0
	flash.position = Vector3(0, 0.25, 0)
	add_child(flash)
	var t := 1.8 if kind == "weld" else 0.25
	var end := Time.get_ticks_msec() + int(t * 1000)
	while Time.get_ticks_msec() < end:
		flash.light_energy = randf_range(0.5, 2.5)
		await get_tree().process_frame
	flash.queue_free()
	await get_tree().create_timer(1.0).timeout
	sparks.queue_free()


## Awake without a scene (the start of the game in space).
func wake_quiet() -> void:
	if not dead:
		return
	dead = false
	_model.rotation = Vector3.ZERO
	_set_glow(1.0)
	_add_talk()


## Lying dark where the crash threw him (the crashed ship's floor).
func knock_out() -> void:
	dead = true
	velocity = Vector3.ZERO
	_hold = Vector3.INF
	_docked = false
	_model.rotation = Vector3(0.35, 0.4, 1.4)
	_model.position.y = 0.0
	_set_glow(0.0)
	for c in get_children():
		if c.get_script() == load("res://interactables/meki_talk.gd"):
			c.queue_free()


## His model, for the repair to turn over and open up
## (interactables/meki_repair).
func body() -> Node3D:
	return _model


## His running lights and his lens on their own (0..1), while he's started up
## a piece at a time.
func set_lights(status: float, lens: float) -> void:
	for m in _glow_mats:
		m.emission_energy_multiplier = 2.5 * status
	for m in _lens_mats:
		m.emission_energy_multiplier = 3.0 * lens


## Up again after the repair: he rights himself and rises off the bench.
func rise(seconds := 1.5) -> void:
	var from := _model.quaternion
	var tw := create_tween().set_parallel()
	tw.tween_method(func(t: float) -> void: _model.quaternion = from.slerp(Quaternion.IDENTITY, t), 0.0, 1.0, seconds * 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(self, "global_position", global_position + Vector3(0, 0.55, 0), seconds).set_trans(Tween.TRANS_SINE)
	await tw.finished


## Awake for good: he floats after Gana and says his first words.
func wake_up() -> void:
	if not dead:
		return
	_play("res://audio/sfx/beep.ogg")
	dead = false
	_add_talk()
	Game.state().meki_online = true
	diagnose()


## Meki's first words after his repair on the crashed ship: he brings
## the backup power up (world/crash_story.gd puts the lights back).
func diagnose() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	await hud.think([
		["MEKI", "...Gana? We're down? We're alive?"],
		"Barely. Welcome back, buddy.",
		["MEKI", "Main power's out. Switching us over to backup."],
	])
	_play("res://audio/sfx/power_on.ogg")
	Game.state().set_flag("meki_repaired")


## Park at a spot (plugged into a computer) looking at `look`.
func hold_at(pos: Vector3, look: Vector3) -> void:
	_hold = pos
	_hold_look = look


func release() -> void:
	_hold = Vector3.INF
	_docked = false


## Glide to exactly `pos` facing `look` and stay put there (to plug in).
func dock(pos: Vector3, look: Vector3) -> void:
	hold_at(pos, look)
	_docked = true
	velocity = Vector3.ZERO
	var face := look - pos
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "global_position", pos, 0.9).set_trans(Tween.TRANS_SINE)
	var yaw := _model.rotation.y + wrapf(atan2(face.x, face.z) - _model.rotation.y, -PI, PI)
	tw.tween_property(_model, "rotation", Vector3(0, yaw, 0), 0.6)
	tw.tween_property(_model, "position:y", 0.0, 0.6)
	await tw.finished


## Model yaw that points his lens (on the model's +X side) along `dir`.
static func _yaw_to(dir: Vector3) -> float:
	return atan2(-dir.z, dir.x)


## His flashlight, for when the ship's power is cut (the heater panel,
## interactables/heater/): an LED torch's beam in the dark. The GL
## Compatibility renderer has no light cookies, so the beam is three
## spotlights on one axis, as a real reflector throws it: a tight, hard-
## edged hotspot, the main beam round it, and a wide dim spill; the first
## two cast crisp shadows (a small source). Dust drifts through the beam.
## It sits just in front of his shell (so his body never blocks it), aimed
## at `target`, or where Gana is looking; his hover sways it a little.
func flashlight(on: bool, target := Vector3.INF) -> void:
	_flash_target = target
	if on and _flash == null:
		_flash = _build_flashlight()
	if _flash == null:
		return
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween()
	if on:
		_flash.visible = true
		_aim_flashlight()
		_play("res://audio/sfx/click.ogg")
		# It catches with a stutter, then holds steady.
		for e in [0.7, 0.05, 0.45, 0.15, 1.0]:
			_flash_tween.tween_method(_set_flash, _flash_level, e, 0.05)
	else:
		_flash_tween.tween_method(_set_flash, _flash_level, 0.0, 0.25)
		_flash_tween.tween_callback(func() -> void: _flash.visible = false)


const FLASH_CORE := 9.0
const FLASH_BEAM := 4.2
const FLASH_SPILL := 0.9


func _build_flashlight() -> Node3D:
	var rig := Node3D.new()
	rig.name = "Flashlight"
	rig.top_level = true
	add_child(rig)
	# [name, angle, energy, colour, edge, shadows]
	for l in [["Core", 8.5, FLASH_CORE, Color(0.94, 0.97, 1.0), 0.45, true],
			["Beam", 17.0, FLASH_BEAM, Color(0.96, 0.97, 1.0), 0.9, true],
			["Spill", 36.0, FLASH_SPILL, Color(1.0, 0.95, 0.88), 1.8, false]]:
		var s := SpotLight3D.new()
		s.name = l[0]
		s.spot_angle = l[1]
		s.light_energy = 0.0
		s.light_color = l[3]
		s.spot_angle_attenuation = l[4]
		s.spot_range = 6.0
		s.spot_attenuation = 1.2
		s.light_specular = 1.0
		s.shadow_enabled = l[5]
		s.shadow_bias = 0.004
		s.shadow_normal_bias = 0.4
		s.shadow_blur = 0.35
		s.set_meta("full", l[2])
		rig.add_child(s)
	# Dust motes, lit only where the beam catches them.
	var dust := CPUParticles3D.new()
	dust.name = "Dust"
	dust.amount = 70
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(0.16, 0.16, 0.35)
	dust.position = Vector3(0, 0, -0.45)
	dust.direction = Vector3(0, 1, 0)
	dust.spread = 180.0
	dust.gravity = Vector3(0, -0.004, 0)
	dust.initial_velocity_min = 0.002
	dust.initial_velocity_max = 0.01
	dust.scale_amount_min = 0.4
	dust.scale_amount_max = 1.0
	dust.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.0022, 0.0022)
	var dm := StandardMaterial3D.new()
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.85, 0.82, 0.78, 0.55)
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.roughness = 1.0
	dm.shadow_to_opacity = false
	dm.disable_receive_shadows = true
	q.material = dm
	dust.mesh = q
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(dust)
	return rig


var _flash_level := 0.0

func _set_flash(level: float) -> void:
	_flash_level = level
	for s in _flash.get_children():
		if s is SpotLight3D:
			s.light_energy = float(s.get_meta("full")) * level


func _aim_flashlight() -> void:
	if _flash == null or not _flash.visible:
		return
	var aim := _flash_target
	if aim == Vector3.INF and _player:
		var pivot: Node3D = _player.get_node("CameraPivot")
		aim = _player.global_position + Vector3(0, 1.0, 0) - pivot.global_transform.basis.z * 4.0
	if aim == Vector3.INF:
		return
	# A hand-held sway: his hover, not a tripod.
	var t := Time.get_ticks_msec() * 0.001
	var sway := Vector3(sin(t * 0.9) * 0.006, sin(t * 1.3 + 1.0) * 0.005, 0.0)
	var dir := (aim - global_position).normalized()
	var from := global_position + dir * 0.22
	if from.distance_to(aim) > 0.05:
		_flash.global_position = from
		_flash.look_at(aim + sway)


## His telescoping jack arm (characters/meki/jack_arm.gd).
func jack_arm() -> Node3D:
	return _arm


func play_sfx(path: String) -> void:
	_play(path)


func _add_talk() -> void:
	var talk := Node3D.new()
	talk.set_script(load("res://interactables/meki_talk.gd"))
	talk.set("interact_range", 1.8)
	add_child(talk)


func _physics_process(delta: float) -> void:
	_aim_flashlight()
	if dead or _docked:
		return
	if not _player:
		_player = get_tree().current_scene.get_node_or_null("Player")
		if not _player:
			return
	var t := Time.get_ticks_msec() * 0.001
	# Hover off Gana's right shoulder, drifting a little.
	var pivot: Node3D = _player.get_node("CameraPivot")
	var right := pivot.global_transform.basis.x
	right.y = 0
	right = right.normalized()
	var target := _player.global_position + right * 0.75 + Vector3(0, 0.75 + sin(t * 0.7) * 0.08, 0) \
		+ Vector3(sin(t * 0.31), 0, cos(t * 0.23)) * 0.25
	var seat: Node3D = _player.get("_seat")
	if _hold != Vector3.INF:
		target = _hold
	elif seat and seat.has_method("stand_position"):
		# Out of the way while he's sitting: hover behind the seat.
		var stand: Transform3D = seat.stand_position()
		target = stand.origin + Vector3(0, 0.6 + sin(t * 0.7) * 0.06, 0.3)
	_record_trail(delta)
	var following := _hold == Vector3.INF and not seat
	if _cut_off(target, following, delta):
		return
	var to := target - global_position
	velocity = velocity.lerp(to * 2.2, minf(1.0, delta * 4.0)).limit_length(4.0)
	move_and_slide()
	# Bob, tilt into the motion and keep the lens on Gana.
	_hover += delta
	_model.position.y = sin(_hover * 2.1) * 0.04
	var look := (_player.global_position + Vector3(0, 0.6, 0) if _hold == Vector3.INF else _hold_look) - global_position
	_model.rotation.y = lerp_angle(_model.rotation.y, _yaw_to(look), minf(1.0, delta * 3.0))
	_model.rotation.z = lerpf(_model.rotation.z, -clampf(velocity.length() * 0.08, 0.0, 0.3), minf(1.0, delta * 3.0))


func _record_trail(delta: float) -> void:
	_trail_timer -= delta
	if _trail_timer > 0.0 or not _player.is_on_floor():
		return
	_trail_timer = 0.2
	var p := _player.global_position + Vector3(0, 0.8, 0)
	if _trail.is_empty() or _trail[-1].distance_to(p) > 0.3:
		_trail.append(p)
		if _trail.size() > 40:
			_trail.pop_front()


func _clear_line(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1, [get_rid(), _player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Walls between Meki and where he's going for over a second: jump to the
## closest open spot instead (his hold spot, or back along Gana's trail).
## True if he moved.
func _cut_off(target: Vector3, following: bool, delta: float) -> bool:
	var head := _player.global_position + Vector3(0, 0.8, 0)
	# Following, it's Gana he needs to see (his shoulder spot can be in a wall).
	var goal := head if following else target
	var far := global_position.distance_to(target) > 7.0
	if _clear_line(global_position, goal) and not far:
		_blocked = 0.0
		return false
	_blocked += delta
	if _blocked < 1.0 and not far:
		return false
	_blocked = 0.0
	var spot := target
	if following:
		# The most recent trail point that can see Gana and is a little
		# behind him (so he appears from where Gana just came).
		spot = head + _player.get_node("CameraPivot").global_transform.basis.z * 0.6
		for i in range(_trail.size() - 1, -1, -1):
			if _trail[i].distance_to(head) > 0.9 and _clear_line(_trail[i], head):
				spot = _trail[i]
				break
	global_position = spot
	velocity = Vector3.ZERO
	return true


func _play(path: String) -> void:
	_sfx.stream = load(path)
	_sfx.play()
