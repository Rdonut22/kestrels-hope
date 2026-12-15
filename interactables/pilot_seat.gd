extends Interactable

## The pilot's chair. Sitting gives a first-person view of the dashboard and
## the center console; Space stands up. The console's left lever (the T
## grip, toward the pilot) is the throttle, the other two are the ship's
## systems. Whatever you look at lights up.
##
## The throttle is worked by hand: look at it, hold W to take hold of it
## and push the mouse forward to drive it up its slot (the camera stays put
## while you hold it). It gets stiffer the further it goes. On a controller:
## hold the right trigger and push the right stick up.
##
##   before the reroute   it fights back: past about 40% the engine
##                        struggles and dies, the lever snaps back down, and
##                        Meki sends Gana to engineering (flag "meki_waiting").
##                        Let go early and it springs back down.
##   power restored       systems: [E] turn everything on (cockpit_panel.gd),
##                        and Meki says to ease the throttle up.
##   everything on        it holds where you leave it; the engine spools up
##                        with it, and at the top stop the landing cinematic
##                        starts (world/crash_landing.gd, in the crash site).

const LOOK_ANGLE := deg_to_rad(11.0)
## Throttle travel per pixel of mouse pushed forward, before resistance.
const PUSH_PER_PX := 0.0016
## Without power: where it stalls, and how hard it pulls back while held.
const STALL_AT := 0.42
const SPRING := 0.6
## How fast it returns when let go (without power), per second.
const RETURN_SPEED := 3.0
## The right stick held fully up pushes like this many pixels of mouse a
## second (ui/gamepad.gd: hold the right trigger to take hold).
const STICK_PX := 700.0
const STRUGGLE := "res://audio/sfx/engine_struggle.ogg"
const RUMBLE := "res://audio/sfx/engine_rumble.ogg"

@export var panel_path: NodePath
@export var computer_path: NodePath

var _eye := Vector3.ZERO
var _target := Vector3.ZERO
var _player: Node
var _looking := ""   # "throttle", "systems" or ""
var _busy := false
var _throttle := 0.0   # 0 back (idle) .. 1 pushed to the top stop
var _grip := false
var _strain: AudioStreamPlayer
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _sfx: AudioStreamPlayer
var _rumble: AudioStreamPlayer


func _enter_tree() -> void:
	super()
	add_to_group("pilot_seat")


func get_prompt() -> String:
	return "Sit in the pilot seat"


func can_interact(player: Node) -> bool:
	return player.has_method("sit")


func interact(player: Node) -> void:
	player.sit(self)


func _panel() -> Node:
	return get_node_or_null(panel_path)


func _seat_eye() -> Vector3:
	return global_position + Vector3(0.0, 1.15, 0.05)


func _seat_target() -> Vector3:
	return global_position + Vector3(0.3, 0.68, -1.6)


func eye_position() -> Vector3:
	return _eye if _eye != Vector3.ZERO else _seat_eye()


func look_target() -> Vector3:
	return _target if _target != Vector3.ZERO else _seat_target()


func on_sit(player: Node) -> void:
	_player = player
	_eye = _seat_eye()
	_target = _seat_target()


func on_stand(_player_node: Node) -> void:
	_player = null
	_eye = Vector3.ZERO
	_target = Vector3.ZERO
	_grip = false
	_strain_sound(0.0)
	_set_look("")


## Standing up puts Gana behind the chairs, facing back into the ship
## (in front of the seat is boxed in by the console).
func stand_position() -> Transform3D:
	var spot := global_position + Vector3(0.45, 1.0, 0.95)
	return Transform3D(Basis(Vector3.UP, PI), spot)


# ---------- looking at the console ----------

## Seated mouse-look range (player.gd): yaw right, yaw left, pitch down,
## pitch up. Wider than a couch to the right and down, so the throttle
## (pulled back beside the seat) is in reach.
func look_limits() -> Vector4:
	return Vector4(1.4, 1.1, 0.8, 0.45)


func _sit_cam() -> Camera3D:
	return _player.get("_sit_cam") as Camera3D if _player else null


func _process(delta: float) -> void:
	if not _player or _player.get("_seat") != self:
		return
	if _busy:
		return
	var panel := _panel()
	var cam := _sit_cam()
	if not panel or not cam or not panel.has_method("lever_point"):
		return
	var gs := Game.state()
	var look := ""
	if _grip:
		look = "throttle"
	else:
		var fwd := -cam.global_basis.z
		# Whichever usable lever is nearest the middle of the view.
		var best := LOOK_ANGLE
		if not gs.power_restored or panel.systems_on():
			var a: float = _angle_to_throttle(cam, fwd)
			if a < best:
				best = a
				look = "throttle"
		if gs.power_restored and not panel.systems_on():
			var sys_at: Vector3 = (panel.lever_point(1) + panel.lever_point(2)) * 0.5
			var a: float = fwd.angle_to(sys_at - cam.global_position)
			if a < best:
				best = a
				look = "systems"
	# Not before Meki's cockpit talk, and never again once landed.
	if (not gs.has_flag("cockpit_briefed") and gs.has_flag("opening_started")) or gs.has_flag("landing_started"):
		look = ""
		_grip = false
	_set_look(look)
	_work_throttle(delta)


# ---------- the throttle ----------

## How far off the middle of the view the throttle is: the nearest point
## of its shaft, from the foot in the slot up to the grip.
func _angle_to_throttle(cam: Camera3D, fwd: Vector3) -> float:
	var panel := _panel()
	var grip: Vector3 = panel.lever_point(0)
	var t: Node3D = panel.throttle() if panel.has_method("throttle") else null
	if not t:
		return fwd.angle_to(grip - cam.global_position)
	var foot := t.global_position + (grip - t.global_position) * 0.55
	var best := PI
	for i in 7:
		var p := foot.lerp(grip, i / 6.0)
		best = minf(best, fwd.angle_to(p - cam.global_position))
	return best


## Holding W keeps hold of it; the mouse moves it (seated_input). Without
## power it pulls back against the hand and stalls; with everything on it
## stays where it's left and the engine follows it.
func _work_throttle(delta: float) -> void:
	var powered: bool = _panel().systems_on()
	if _grip and not _holding():
		_grip = false
	# On a controller: hold the right trigger, push the right stick up.
	if _grip and InputMap.has_action("look_up"):
		var stick := Input.get_axis("look_down", "look_up")
		if absf(stick) > 0.0:
			_push_throttle(stick * STICK_PX * delta)
	if powered:
		if _throttle > 0.0:
			_accelerate(_throttle)
		if _throttle >= 1.0:
			_throttle = 1.0
			_pose_throttle()
			_land()
			return
	elif _grip:
		_throttle = maxf(0.0, _throttle - SPRING * (_throttle + 0.05) * delta)
		_strain_sound(_throttle)
		if _throttle >= STALL_AT:
			_throttle_fail()
			return
	elif _throttle > 0.0:
		_throttle = maxf(0.0, _throttle - RETURN_SPEED * delta)
		_strain_sound(0.0)
	_pose_throttle()


## Taking hold: W, or a controller's right trigger.
func _holding() -> bool:
	return Input.is_action_pressed("move_forward") or (InputMap.has_action("grip") and Input.is_action_pressed("grip"))


## While the throttle's held the right stick pushes it, not the view.
func captures_look() -> bool:
	return _grip


## Mouse forward pushes it up: each pixel moves it less the higher it is
## (much less without power). Pulling back is easy.
func _push_throttle(px: float) -> void:
	var powered: bool = _panel().systems_on()
	if px > 0.0:
		var give := (1.0 - 0.55 * _throttle) if powered else (1.0 - 0.7 * _throttle / STALL_AT)
		_throttle += px * PUSH_PER_PX * maxf(give, 0.25)
	else:
		_throttle += px * PUSH_PER_PX
	_throttle = clampf(_throttle, 0.0, 1.0)
	_pose_throttle()


## Lever angle from _throttle, with a shudder while it's fighting the hand.
func _pose_throttle() -> void:
	var t: Node3D = _panel().throttle() if _panel().has_method("throttle") else null
	if not t:
		return
	var a := lerpf(CockpitFitout.THROTTLE_REST, CockpitFitout.THROTTLE_FULL, _throttle)
	if _grip and not _panel().systems_on() and _throttle > 0.1:
		var k := _throttle / STALL_AT
		a += sin(Time.get_ticks_msec() * 0.09) * 0.006 * k
	t.rotation.x = a
	if _ring and _ring.visible and _looking == "throttle":
		_ring.global_position = _panel().lever_point(0) + Vector3(0, 0.05, 0)


## The engine trying to catch while the lever's pushed without power.
func _strain_sound(k: float) -> void:
	if k <= 0.05:
		if _strain:
			_strain.queue_free()
			_strain = null
		return
	if not _strain:
		_strain = _audio(RUMBLE, -34.0)
		_strain.play()
	_strain.volume_db = lerpf(-34.0, -14.0, clampf(k / STALL_AT, 0.0, 1.0))
	_strain.pitch_scale = lerpf(0.55, 0.8, clampf(k / STALL_AT, 0.0, 1.0))


func _set_look(what: String) -> void:
	if what == _looking:
		return
	_looking = what
	if what == "":
		if _ring:
			_ring.visible = false
		return
	_make_ring()
	var panel := _panel()
	var at: Vector3 = panel.lever_point(0) if what == "throttle" else (panel.lever_point(1) + panel.lever_point(2)) * 0.5
	_ring.global_position = at + Vector3(0, 0.05, 0)
	_ring.scale = Vector3.ONE * (1.0 if what == "throttle" else 1.8)
	_ring.visible = true


## The amber glow around whatever lever you're looking at.
func _make_ring() -> void:
	if _ring:
		return
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.045
	tm.outer_radius = 0.058
	tm.rings = 16
	tm.ring_segments = 6
	_ring.mesh = tm
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.albedo_color = Color(1.0, 0.7, 0.25)
	_ring_mat.no_depth_test = true
	_ring_mat.render_priority = 1
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(_ring)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.65, 0.25)
	glow.light_energy = 0.6
	glow.omni_range = 0.35
	_ring.add_child(glow)
	var tw := create_tween().set_loops()
	tw.tween_property(_ring_mat, "albedo_color:a", 0.45, 0.6)
	tw.tween_property(_ring_mat, "albedo_color:a", 1.0, 0.6)
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


# ---------- seated input ----------

func seated_prompt(_p: Node) -> String:
	if _busy:
		return ""
	match _looking:
		"throttle":
			if _grip:
				return "[Mouse forward] Push the throttle up      [Release W] Let go"
			return "[Hold W] Take the throttle"
		"systems":
			return "[E] Turn everything on"
	return "[Space] Stand up"


func seated_input(_player_node: Node, event: InputEvent) -> bool:
	if _busy:
		return not event is InputEventMouseMotion
	if _grip:
		if event is InputEventMouseMotion:
			# Raw mouse movement, so the lever feels the same at any window size.
			_push_throttle(-(event as InputEventMouseMotion).screen_relative.y)
			return true
		return not event.is_action_pressed("jump") and not event.is_action_pressed("move_back")
	if (event.is_action_pressed("move_forward") or event.is_action_pressed("grip")) and _looking == "throttle":
		_grip = true
		return true
	if not event.is_action_pressed("interact"):
		return false
	if _looking == "systems":
		_systems_on()
	return true


func _audio(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	p.volume_db = db
	add_child(p)
	return p


func _say(lines: Array) -> void:
	var box: DialogueBox = hud().dialogue()
	for l in lines:
		await box.show_line(l[0], l[1], {"hold": 1.2})


## No power to the turbine: it struggles, coughs and winds down, and the
## lever slams back to idle out of Gana's hand.
func _throttle_fail() -> void:
	_busy = true
	_grip = false
	_strain_sound(0.0)
	_set_look("")
	var s := _audio(STRUGGLE, -4.0)
	s.play()
	var from := _throttle
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		_throttle = v
		_pose_throttle(), from, 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_shake(2.6, 0.012)
	await get_tree().create_timer(3.2).timeout
	s.queue_free()
	var gs := Game.state()
	if not gs.has_flag("meki_waiting"):
		gs.set_flag("meki_waiting")
		await _say([["meki", "I'll have to reroute the power. Meet me in engineering."]])
	_busy = false


func _systems_on() -> void:
	_busy = true
	_set_look("")
	await _panel().power_up()
	await get_tree().create_timer(1.2).timeout
	await _say([["meki", "Everything's live. Ease the throttle up, Gana."]])
	_busy = false


## Throttle held: the engine spools up and the cockpit shakes harder.
func _accelerate(k: float) -> void:
	if not _rumble:
		_rumble = _audio(RUMBLE, -30.0)
		if _rumble.stream is AudioStreamOggVorbis:
			(_rumble.stream as AudioStreamOggVorbis).loop = true
		_rumble.play()
	_rumble.volume_db = lerpf(-30.0, -2.0, clampf(k, 0.0, 1.0))
	_rumble.pitch_scale = lerpf(0.7, 1.25, clampf(k, 0.0, 1.0))
	var amp := 0.02 * k
	var t := Time.get_ticks_msec() * 0.001
	_eye = _seat_eye() + Vector3(sin(t * 41.0), sin(t * 53.0 + 1.0), 0.0) * amp
	if _player:
		_player.call("_aim_sit_cam")


func _shake(secs: float, amp: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end and _player:
		var t := Time.get_ticks_msec() * 0.001
		var fade := float(end - Time.get_ticks_msec()) / (secs * 1000.0)
		_eye = _seat_eye() + Vector3(sin(t * 37.0), sin(t * 47.0 + 2.0), 0.0) * amp * fade
		_player.call("_aim_sit_cam")
		await get_tree().process_frame
	_eye = _seat_eye()


## Full throttle: white out, and the crash site scene shows the fall.
func _land() -> void:
	_busy = true
	_set_look("")
	var gs := Game.state()
	gs.set_flag("landing_started")
	var white := ColorRect.new()
	white.color = Color(1, 1, 1, 0)
	white.set_anchors_preset(Control.PRESET_FULL_RECT)
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud().add_overlay(white)
	var tw := create_tween()
	tw.tween_property(white, "color:a", 1.0, 1.2)
	tw.tween_property(white, "color", Color(0, 0, 0, 1), 0.8)
	await tw.finished
	if _rumble:
		_rumble.stop()
	# The crash knocks Meki out; Gana comes to in this seat at dusk.
	gs.meki_online = false
	gs.set_flag("meki_down")
	gs.set_flag("crash_cinematic")
	gs.set_flag("wake_after_crash")
	get_tree().change_scene_to_file("res://crash_site.tscn")
