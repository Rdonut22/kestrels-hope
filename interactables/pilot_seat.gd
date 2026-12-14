extends Interactable

## The pilot's chair. Sitting gives a first-person view of the dashboard and
## the center console; Space stands up. The console's left lever is the
## throttle, the other two are the ship's systems. Whatever you look at
## lights up:
##
##   before the reroute   throttle: [E] the engine struggles and dies, and
##                        Meki sends Gana to engineering (flag "meki_waiting").
##   power restored       systems: [E] turn everything on (cockpit_panel.gd).
##   everything on        throttle: [hold E] a little acceleration, then the
##                        landing cinematic (world/crash_landing.gd, in the
##                        crash site scene).

const LOOK_ANGLE := deg_to_rad(11.0)
const THROTTLE_SECS := 3.5
const STRUGGLE := "res://audio/sfx/engine_struggle.ogg"
const RUMBLE := "res://audio/sfx/engine_rumble.ogg"

@export var panel_path: NodePath
@export var computer_path: NodePath

var _eye := Vector3.ZERO
var _target := Vector3.ZERO
var _player: Node
var _looking := ""   # "throttle", "systems" or ""
var _busy := false
var _throttle := 0.0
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
	_set_look("")


## Standing up puts Gana behind the chairs, facing back into the ship
## (in front of the seat is boxed in by the console).
func stand_position() -> Transform3D:
	var spot := global_position + Vector3(0.45, 1.0, 0.95)
	return Transform3D(Basis(Vector3.UP, PI), spot)


# ---------- looking at the console ----------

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
	var look := ""
	var fwd := -cam.global_basis.z
	var gs := Game.state()
	# Whichever usable lever is nearest the middle of the view.
	var best := LOOK_ANGLE
	if not gs.power_restored or panel.systems_on():
		var a: float = fwd.angle_to(panel.lever_point(0) - cam.global_position)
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
	_set_look(look)
	# Holding the throttle (everything on): a little acceleration first.
	if _looking == "throttle" and panel.systems_on():
		if Input.is_action_pressed("interact"):
			_throttle += delta
			_accelerate(_throttle / THROTTLE_SECS)
			if _throttle >= THROTTLE_SECS:
				_land()
		elif _throttle > 0.0:
			_throttle = maxf(0.0, _throttle - delta * 2.0)
			_accelerate(_throttle / THROTTLE_SECS)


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
			if not Game.state().power_restored:
				return "[E] Push the throttle"
			return "[Hold E] Throttle up"
		"systems":
			return "[E] Turn everything on"
	return "[Space] Stand up"


func seated_input(_player_node: Node, event: InputEvent) -> bool:
	if _busy:
		return not event is InputEventMouseMotion
	if not event.is_action_pressed("interact"):
		return false
	match _looking:
		"throttle":
			if not Game.state().power_restored:
				_throttle_fail()
			return true
		"systems":
			_systems_on()
			return true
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


## No power to the turbine: it struggles, coughs and winds down.
func _throttle_fail() -> void:
	_busy = true
	_set_look("")
	var s := _audio(STRUGGLE, -4.0)
	s.play()
	_shake(2.6, 0.012)
	await get_tree().create_timer(3.2).timeout
	s.queue_free()
	Game.state().set_flag("meki_waiting")
	await _say([["meki", "I'll have to reroute the power. Meet me in engineering."]])
	_busy = false


func _systems_on() -> void:
	_busy = true
	_set_look("")
	await _panel().power_up()
	await get_tree().create_timer(1.6).timeout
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
