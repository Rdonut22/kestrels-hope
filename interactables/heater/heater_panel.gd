extends Interactable

## The heater's electrical panel in the crashed ship (the user's design,
## December 2026). Gana can't touch it until Meki is awake. Then:
##
##   walk up      the door is shut; its latch handle lights up (silhouette)
##   RB (hold)    grab: the view drops into the panel (G or the right mouse
##                button on a keyboard; the use key works too)
##   left stick   while holding RB, moves what's held: push left to swing the
##                door open, pull the lever down, pull the coil out, push a
##                new one in, circle the stick clockwise to tighten a nut
##   d-pad/stick  (not holding RB) pick another part; each has its own
##                silhouette
##   B            step back
##
## The coil is burnt out and sparking. Touch it, or a terminal, with the
## power on and Gana gets a shock (flash, shake, rumble, the meter
## struggles). Pull the lever down and the backup power dies with every
## light in the ship; Meki's flashlight comes on, on the panel. Take the
## burnt coil out, fit the copper coil from the parts barrel, tighten the
## three terminal nuts with the ratchet from the workbench (without it, Meki
## says to fetch it), then push the lever back up: the lights come back a
## little brighter and the heater (heater_unit.gd) glows and warms the ship.
## Then the door can be swung shut.
##
## Flags: heater_coil_out, heater_coil_in, heater_nut_0..2, heater_fixed.
## Placed by world/crash_story.gd. This node's origin is on the wall, +Z out.

const SCALE := 0.34
const STRUGGLE := "res://audio/heater/machine_struggle.wav"
const CLUNK := "res://audio/heater/lever_clunk.wav"
const ZAP := "res://audio/heater/shock_zap.wav"
const SPARK := "res://audio/sfx/spark.ogg"
const THUNK := "res://audio/sfx/thunk.ogg"
const CLICK := "res://audio/sfx/click.ogg"
const POWER_ON := "res://audio/sfx/power_on.ogg"
const PARTS := ["door", "nut0", "nut1", "nut2", "coil", "lever"]
## Volts on the meter (0..600) for each state.
const V_OFF := 0.0
const V_SICK := 205.0
const V_NO_LOAD := 248.0
const V_GOOD := 232.0

## Set by crash_story.gd: the heater on engineering's wall.
var heater: Node3D

var model: HeaterPanelModel
var _player: Node3D
var _mode := "idle"            # idle, work
var _sel := "door"
var _door := 0.0               # 0 shut .. 1 open
var _door_open := false
var _powered := true
var _lever_vis := 0.0
var _coil := "burnt"           # burnt, out, new
var _coil_pull := 0.0
var _nut := [0.0, 0.0, 0.0]
var _nut_angle := INF
var _nut_click := 0.0
var _volts := V_SICK
var _needle := 0.0
var _needle_v := 0.0
var _struggle_t := 0.0
var _grab_was := false
var _grab_locked := false      # after a shock: let go before trying again
var _nav_armed := true
var _mouse_stick := Vector2.ZERO
var _spark_wait := 2.0
var _shake := 0.0
var _busy := false

var _cam: Camera3D
var _prev_cam: Camera3D
var _cam_focus := Vector3.ZERO
var _ui: Control
var _hint: Label
var _title: Label
var _flash: ColorRect
var _part_sets := {}
var _approach: OutlineSet
var _sparks: CPUParticles3D
var _spark_light: OmniLight3D
var _snd: AudioStreamPlayer3D
var _snd_struggle: AudioStreamPlayer3D
var _coil_mats: Array[ShaderMaterial] = []


func _ready() -> void:
	prompt = "Heater panel"
	interact_range = 1.7
	model = HeaterPanelModel.new()
	model.units = SCALE
	model.name = "Model"
	model.scale = Vector3.ONE * SCALE
	model.position = Vector3(0, 0, 0.52 * SCALE)
	add_child(model)
	_build_conduit()
	_build_collision()
	_build_effects()
	for mi: MeshInstance3D in model.coil_old.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override is ShaderMaterial:
			_coil_mats.append(mi.material_override)
	_restore()
	Game.state().flag_set.connect(_on_flag)


# ------------------------------------------------------------- building ---

## The box's conduit carried on up the wall into a fitting and back into
## the wall, and down into the deck.
func _build_conduit() -> void:
	var pipe := HeaterPanelModel._surface(Color(0.1, 0.1, 0.105), 0.5, 0.7,
		{"wear": 0.6, "detail": 40.0, "macro": 3.0, "tint": Color(0.5, 0.26, 0.12), "tint_amount": 0.5, "bright": 0.15})
	var x := -0.032 * SCALE
	var z := (-0.338 + 0.52) * SCALE
	var r := 0.099 * SCALE
	var top := 0.95 * SCALE
	var up := 0.66 - top
	HeaterPanelModel._part(self, "ConduitUp", HeaterPanelModel._cyl(r, r, up, 20), pipe, Vector3(x, top + up * 0.5, z), Vector3.ZERO)
	HeaterPanelModel._part(self, "Fitting", HeaterPanelModel._rounded_bar(Vector3(r * 2.6, r * 3.0, z + r * 1.2), 0.012), pipe,
		Vector3(x, 0.66 + r * 0.6, (z + r * 1.2) * 0.5), Vector3.ZERO)
	# Down to the deck (this node's height above it, in the ship's frame).
	var down := position.y - top
	HeaterPanelModel._part(self, "ConduitDown", HeaterPanelModel._cyl(r, r, down, 20), pipe, Vector3(x, -top - down * 0.5, z), Vector3.ZERO)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Body"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.12, 1.3, 0.42) * SCALE
	shape.shape = box
	shape.position = Vector3(0.218 * SCALE, 0, 0.21 * SCALE)
	body.add_child(shape)
	add_child(body)


func _build_effects() -> void:
	# Sparks off the burnt coil's hot spot.
	_sparks = CPUParticles3D.new()
	_sparks.name = "Sparks"
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.explosiveness = 0.92
	_sparks.amount = 46
	_sparks.lifetime = 0.55
	_sparks.direction = Vector3(0, 0.2, 1)
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 0.6
	_sparks.initial_velocity_max = 2.4
	_sparks.gravity = Vector3(0, -6.0, 0)
	_sparks.damping_min = 0.5
	_sparks.damping_max = 1.5
	_sparks.scale_amount_min = 0.35
	_sparks.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.006, 0.006)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.85, 0.55)
	sm.emission_enabled = true
	sm.emission = Color(1.0, 0.7, 0.35)
	sm.emission_energy_multiplier = 6.0
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	q.material = sm
	_sparks.mesh = q
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
	_sparks.color_ramp = fade
	add_child(_sparks)
	_spark_light = OmniLight3D.new()
	_spark_light.name = "ArcLight"
	_spark_light.light_color = Color(0.75, 0.85, 1.0)
	_spark_light.omni_range = 2.2
	_spark_light.light_energy = 0.0
	_spark_light.visible = false
	add_child(_spark_light)
	_snd = AudioStreamPlayer3D.new()
	_snd.bus = AudioHub.BUS_SFX
	_snd.unit_size = 2.0
	add_child(_snd)
	_snd_struggle = AudioStreamPlayer3D.new()
	_snd_struggle.bus = AudioHub.BUS_SFX
	_snd_struggle.unit_size = 2.5
	_snd_struggle.stream = load(STRUGGLE)
	_snd_struggle.volume_db = -4.0
	add_child(_snd_struggle)


## Where the coil arcs (its burn), in this node's space.
func _arc_point() -> Vector3:
	var c := HeaterPanelModel.COIL_C + Vector3(0, 0.18 * HeaterPanelModel.COIL_LEN / HeaterPanelModel.COIL_MODEL_LEN, 0.07)
	return model.position + c * SCALE


## Back as the save left it (the lever's always up after a load).
func _restore() -> void:
	var gs := Game.state()
	if gs.has_flag("heater_coil_out") or gs.has_flag("heater_coil_in"):
		_coil = "new" if gs.has_flag("heater_coil_in") else "out"
	for i in 3:
		_nut[i] = 1.0 if gs.has_flag("heater_nut_%d" % i) else 0.0
		model.set_nut(i, _nut[i])
	model.coil_old.visible = _coil == "burnt"
	model.coil_new.visible = _coil == "new"
	model.set_coil_out(model.coil_new, 0.0)
	model.set_door(0.0)
	model.set_lever(0.0)
	_powered = true
	_volts = _target_volts()
	_needle = _volts_to_angle(_volts)
	model.set_needle(_needle)
	if heater and gs.has_flag("heater_fixed"):
		heater.call("set_powered", true, true)


# ----------------------------------------------------------- the player ---

func get_prompt() -> String:
	return "Work on the heater panel" if _door_open else "Heater panel"


## The silhouette on the latch handle while Gana's near and looking (the
## whole front once the door's open), and the grab button over it.
func set_highlighted(on: bool, usable := true) -> void:
	if _approach == null:
		_approach = OutlineSet.new(model.handle)
	_approach.show(on and _mode == "idle")
	if on and _door_open:
		_part_outline("lever").show(on and _mode == "idle", OutlineSet.WHITE)
	elif not on:
		_part_outline("lever").show(false)
	_show_key(on and usable)
	if _key and _key.visible:
		(_key.get_node("Key") as Label3D).text = _grab_label()
		_key.global_position = model.to_global(model.door_edge + Vector3(-0.1, 0.32, 0.05))


func interact(_p: Node) -> void:
	_try_enter()


func _try_enter() -> void:
	if _mode != "idle" or _busy:
		return
	if not Game.state().meki_online:
		hud().think(["It's freezing in here... and the heater's dead.",
			"No power to it. I can't do anything about this without Meki."], "", false, true)
		return
	_enter()


func _process(delta: float) -> void:
	_update_meter(delta)
	_update_coil_fx(delta)
	if _mode == "idle":
		_idle_input()
		return
	_work(delta)
	_update_camera(delta)


func _idle_input() -> void:
	if not Input.is_action_just_pressed("grab"):
		return
	if _player == null:
		_player = get_tree().current_scene.get_node_or_null("Player") as Node3D
	if _player and _player.get("current_target") == self:
		_try_enter()


# --------------------------------------------------------- the panel view ---

func _enter() -> void:
	if _player == null:
		_player = get_tree().current_scene.get_node_or_null("Player") as Node3D
	_mode = "work"
	_sel = "lever" if _door_open else "door"
	_grab_locked = Input.is_action_pressed("grab") and _door_open
	_build_ui()
	_ui.visible = true
	if _approach:
		_approach.show(false)
	_part_outline("lever").show(false)
	_prev_cam = get_viewport().get_camera_3d()
	if _cam == null:
		_cam = Camera3D.new()
		_cam.name = "PanelCamera"
		_cam.near = 0.02
		add_child(_cam)
	_cam.global_transform = _prev_cam.global_transform if _prev_cam else _view_transform()
	_cam.fov = _prev_cam.fov if _prev_cam else 50.0
	_cam.make_current()
	_cam_focus = _focus_point()
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# (_update_camera eases the view in from Gana's camera.)
	tw.tween_property(_cam, "fov", 48.0, 0.55)
	_hide_gana(true)
	_select(_sel)
	if not _powered:
		_meki_light(true)
		_dark(true)


func _exit() -> void:
	if _mode != "work":
		return
	_mode = "idle"
	_select("")
	model.show_ratchet(-1)
	# The overlay stays up (Gana stays put) until the view's back on him.
	_hint.text = ""
	_title.text = ""
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _prev_cam and is_instance_valid(_prev_cam):
		tw.tween_property(_cam, "global_transform", _prev_cam.global_transform, 0.45)
		tw.tween_property(_cam, "fov", _prev_cam.fov, 0.45)
	tw.tween_interval(0.45)
	await tw.finished
	_ui.visible = false
	if _prev_cam and is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	_hide_gana(false)
	_dark(false)
	var meki := _meki()
	if meki and _powered:
		meki.call("release")


## The view: square on to the panel, a little more than arm's length out.
func _view_transform() -> Transform3D:
	var eye := to_global(Vector3(0.07, 0.03, 0.74))
	var look := _focus_point()
	return Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)


## What the view leans towards: the panel's middle, drawn a third of the way
## towards the selected part.
func _focus_point() -> Vector3:
	var centre := model.to_global(Vector3(0.218, 0.0, -0.33))
	if _sel == "":
		return centre
	return centre.lerp(_anchor(_sel), 0.3)


func _update_camera(delta: float) -> void:
	_cam_focus = _cam_focus.lerp(_focus_point(), minf(1.0, delta * 4.0))
	var eye := to_global(Vector3(0.07, 0.03, 0.74))
	var want := Transform3D(Basis.looking_at(_cam_focus - eye, Vector3.UP), eye)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		var k := _shake * _shake * 0.06
		want.origin += Vector3(randf_range(-k, k), randf_range(-k, k), randf_range(-k, k))
		want.basis = want.basis.rotated(want.basis.z, randf_range(-k, k) * 2.0)
	_cam.global_transform = _cam.global_transform.interpolate_with(want, minf(1.0, delta * 9.0))


# ---------------------------------------------------------------- input ---

func _input(event: InputEvent) -> void:
	if _mode != "work":
		return
	Gamepad.note(event)
	# A line on screen (the green dialogue box) takes the input till it's
	# dismissed.
	if hud().dialogue().is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _busy:
			_exit()
		return
	if event is InputEventMouseMotion and Input.is_action_pressed("grab"):
		_mouse_stick = (_mouse_stick + (event as InputEventMouseMotion).relative * 0.006).limit_length(1.0)
	# The vitals panel, headlight and the rest stay put while working here.
	for a in ["toggle_vitals", "headlight", "read", "drink", "discoveries", "wrist_terminal", "interact"]:
		if InputMap.has_action(a) and event.is_action(a):
			get_viewport().set_input_as_handled()
			return


## The held part follows this: the left stick, WASD, or the mouse while
## holding the grab button. x right, y down.
func _stick() -> Vector2:
	var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	return _mouse_stick if _mouse_stick.length() > v.length() else v


func _work(delta: float) -> void:
	var talking: bool = hud().dialogue().is_open()
	_hint.visible = not talking
	_title.visible = not talking
	if talking:
		_grab_was = Input.is_action_pressed("grab")
		_grab_locked = true
		return
	var grab := Input.is_action_pressed("grab")
	if not grab:
		_mouse_stick = Vector2.ZERO
		_grab_locked = false
	if _busy:
		_grab_was = grab
		return
	var st := _stick()
	if not grab:
		if _grab_was:
			_let_go()
		_navigate()
		_relax(delta)
	elif not _grab_locked:
		if not _grab_was:
			if not _grab_start():
				_grab_locked = true
				_grab_was = grab
				return
		_drive(st, delta)
	_grab_was = grab
	_update_hint()


func _navigate() -> void:
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var m := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if m.length() > v.length():
		v = m
	if v.length() < 0.3:
		_nav_armed = true
		return
	if not _nav_armed or v.length() < 0.65:
		return
	_nav_armed = false
	var here := _cam.unproject_position(_anchor(_sel))
	var best := ""
	var best_score := INF
	for p in _selectable():
		if p == _sel:
			continue
		var d := _cam.unproject_position(_anchor(p)) - here
		var along := d.normalized().dot(v.normalized())
		if along < 0.45:
			continue
		var score := d.length() / along
		if score < best_score:
			best_score = score
			best = p
	if best != "":
		_select(best)
		_play(CLICK, -18.0, 1.4)


## The door only, until it's open.
func _selectable() -> Array:
	return PARTS if _door >= 0.6 else ["door"]


func _select(p: String) -> void:
	for k in _part_sets:
		(_part_sets[k] as OutlineSet).show(false)
	_sel = p
	if p != "":
		_part_outline(p).show(true, OutlineSet.WHITE)
		_title.text = _part_name(p)
	_update_hint()


func _part_outline(p: String) -> OutlineSet:
	var key := p
	if p == "coil":
		key = "coil_" + _coil
	elif p == "door":
		key = "door_open" if _door_open else "door_shut"
	if not _part_sets.has(key):
		var target: Node
		match key:
			"door_shut":
				target = model.handle
			"door_open":
				target = model.door_pivot
			"lever":
				target = model.lever_pivot
			"coil_burnt":
				target = model.coil_old
			"coil_new":
				target = model.coil_new
			"coil_out":
				target = model.coil_mount
			_:
				target = model.nuts[int(p.substr(3))]
		_part_sets[key] = OutlineSet.new(target, 0.0022)
	return _part_sets[key]


func _anchor(p: String) -> Vector3:
	match p:
		"door":
			return model.handle.global_position if not _door_open else model.door_mesh.global_transform * model.door_mesh.get_aabb().get_center()
		"lever":
			return model.to_global(HeaterPanelModel.LEVER_PIVOT + Vector3(0.02, 0.2, 0.04))
		"coil":
			return model.to_global(HeaterPanelModel.COIL_C)
		_:
			return model.nuts[int(p.substr(3))].global_position
	return global_position


func _part_name(p: String) -> String:
	match p:
		"door":
			return "PANEL DOOR"
		"lever":
			return "MAIN POWER" + ("  —  ON" if _powered else "  —  OFF")
		"coil":
			return {"burnt": "HEATING COIL (BURNT)", "out": "COIL MOUNT (EMPTY)", "new": "HEATING COIL"}[_coil]
		_:
			var i := int(p.substr(3))
			return "TERMINAL %d" % (i + 1) + ("  —  TIGHT" if _nut[i] >= 1.0 else "  —  LOOSE")
	return ""


# -------------------------------------------------------- handling parts ---

## Grabbing the selected part. False: it can't be handled now (a shock, a
## line from Meki or Gana) and the grab is ignored until let go.
func _grab_start() -> bool:
	match _sel:
		"coil":
			if _powered and _coil != "out":
				_shock()
				return false
			if _coil == "out" and not Game.state().has_item("coil"):
				_say_meki("We need a new coil in there. There's a copper one in the big junk pile outside, past the breach.")
				return false
			if _coil == "out":
				model.coil_new.visible = true
				_coil_pull = 1.0
				model.set_coil_out(model.coil_new, 1.0)
				_part_outline("coil").show(false)
				_play(THUNK, -14.0, 1.2)
		"nut0", "nut1", "nut2":
			var i := int(_sel.substr(3))
			if _powered:
				_shock()
				return false
			if not Game.state().has_item("ratchet"):
				_say_meki("You'll want the ratchet for those, Gana. It's on the workbench pegboard.")
				return false
			if _nut[i] >= 1.0:
				_play(CLICK, -10.0, 0.8)
				return false
			_nut_angle = INF
			model.show_ratchet(i, 0.0)
			_play(CLICK, -12.0, 0.7)
	return true


func _drive(st: Vector2, delta: float) -> void:
	match _sel:
		"door":
			var was := _door
			# Push left to swing it open, right to swing it shut.
			_door = clampf(_door - st.x * delta * 1.5, 0.0, 1.0)
			if not _door_open and _door >= 0.97:
				_door_open = true
				_door = 1.0
				_play(THUNK, -8.0, 0.75)
				_select("door")
			elif _door_open and _door <= 0.03 and was > 0.03:
				_door = 0.0
				_shut_door()
			model.set_door(_door)
		"lever":
			if _powered:
				_lever_vis = clampf(st.y, 0.0, 1.0) * 0.4
				if st.y > 0.88:
					_set_power(false)
			else:
				_lever_vis = 1.0 - clampf(-st.y, 0.0, 1.0) * 0.4
				if st.y < -0.88:
					_set_power(true)
			model.set_lever(_lever_vis)
		"coil":
			if _coil == "burnt":
				_coil_pull = clampf(st.y, 0.0, 1.0) * 0.55
				model.set_coil_out(model.coil_old, _coil_pull)
				if st.y > 0.9:
					_remove_coil()
			elif _coil == "out" and model.coil_new.visible:
				_coil_pull = 1.0 - clampf(-st.y, 0.0, 1.0) * 0.55
				model.set_coil_out(model.coil_new, _coil_pull)
				if st.y < -0.9:
					_fit_coil()
		"nut0", "nut1", "nut2":
			_turn_nut(int(_sel.substr(3)), st)


## Let go: whatever was held settles back.
func _let_go() -> void:
	model.show_ratchet(-1)
	if _sel == "coil" and _coil == "out" and model.coil_new.visible:
		model.coil_new.visible = false
		_select("coil")


func _relax(delta: float) -> void:
	var want := 1.0 if not _powered else 0.0
	_lever_vis = lerpf(_lever_vis, want, minf(1.0, delta * 10.0))
	model.set_lever(_lever_vis)
	if _coil == "burnt" and _coil_pull > 0.0:
		_coil_pull = maxf(0.0, _coil_pull - delta * 3.0)
		model.set_coil_out(model.coil_old, _coil_pull)


## The stick circled clockwise turns the ratchet; anticlockwise it just
## clicks back (it's a ratchet). Three turns and the nut's down tight.
func _turn_nut(i: int, st: Vector2) -> void:
	if _nut[i] >= 1.0:
		return
	if st.length() < 0.55:
		_nut_angle = INF
		return
	var a := atan2(st.y, st.x)
	model.show_ratchet(i, atan2(st.x, st.y))
	if _nut_angle == INF:
		_nut_angle = a
		return
	var d := wrapf(a - _nut_angle, -PI, PI)
	_nut_angle = a
	if d <= 0.0:
		_nut_click += -d
		if _nut_click > 0.5:
			_nut_click = 0.0
			_play(CLICK, -22.0, 1.6)
		return
	_nut[i] = minf(1.0, _nut[i] + d / (TAU * HeaterPanelModel.NUT_TURNS))
	model.set_nut(i, _nut[i])
	_nut_click += d
	if _nut_click > 0.45:
		_nut_click = 0.0
		_play(CLICK, -14.0, randf_range(0.85, 1.0))
	_rumble(0.15, 0.0, 0.04)
	if _nut[i] >= 1.0:
		Game.state().set_flag("heater_nut_%d" % i)
		model.show_ratchet(-1)
		_play(THUNK, -10.0, 1.3)
		_select(_sel)
		if _nut.all(func(n: float) -> bool: return n >= 1.0):
			_say_meki("All three terminals are snug." + ("" if _coil == "new" else " Now the coil."))


func _remove_coil() -> void:
	_busy = true
	_coil = "out"
	Game.state().set_flag("heater_coil_out")
	_play(THUNK, -6.0, 0.9)
	var c := model.coil_old
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: model.set_coil_out(c, t), _coil_pull, 1.0, 0.25)
	tw.tween_property(c, "position:y", c.position.y - 1.6, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	c.visible = false
	_play(THUNK, -14.0, 0.6)
	_busy = false
	_select("coil")
	hud().think(["That thing's cooked."], "", false, true)


func _fit_coil() -> void:
	_busy = true
	_coil = "new"
	Game.state().remove_item("coil")
	Game.state().set_flag("heater_coil_in")
	var c := model.coil_new
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: model.set_coil_out(c, t), _coil_pull, 0.0, 0.3).set_trans(Tween.TRANS_SINE)
	await tw.finished
	_play(CLICK, -4.0, 0.8)
	_play(THUNK, -12.0, 1.1)
	_busy = false
	_select("coil")
	if not _nut.all(func(n: float) -> bool: return n >= 1.0):
		_say_meki("Good fit. Those terminal nuts are loose, though; tighten them before we power up.")


func _shut_door() -> void:
	_door_open = false
	_play(THUNK, -6.0, 1.0)
	_play(CLICK, -8.0, 0.7)
	await get_tree().create_timer(0.35).timeout
	_exit()


# ------------------------------------------------------- power and shock ---

func _fixed() -> bool:
	return _coil == "new" and _nut.all(func(n: float) -> bool: return n >= 1.0)


func _set_power(on: bool) -> void:
	_powered = on
	_lever_vis = 0.0 if on else 1.0
	model.set_lever(_lever_vis)
	_play(CLUNK, 0.0, 1.0)
	_rumble(0.4, 0.7, 0.18)
	var story := get_tree().get_first_node_in_group("crash_story")
	_select("lever")
	if on:
		_dark(false)
	if not on:
		if story:
			story.call("set_power_mode", "off")
		if heater:
			heater.call("set_powered", false)
		_meki_light(true)
		_dark(true)
		return
	if _fixed():
		if story:
			story.call("set_power_mode", "restored")
		_play(POWER_ON, -6.0, 1.0)
		if heater:
			heater.call("set_powered", true)
		var first: bool = not Game.state().has_flag("heater_fixed")
		Game.state().set_flag("heater_fixed")
		_meki_light(false)
		if first:
			await get_tree().create_timer(1.2).timeout
			hud().think([["MEKI", "There we go. The heater's drawing power, and the cells are taking the load."],
				"Oh, that's warm. That's so much better.",
				["MEKI", "Give it a few minutes. The cabin will come up to temperature."]], "", false, true)
		return
	if story:
		story.call("set_power_mode", "backup")
	_meki_light(false)
	if _coil == "new":
		# Loose terminals: it arcs and fights, the lights stutter.
		_struggle(3.5)
		if story:
			story.call("stutter", 1.6)
		_say_meki("Voltage is all over the place. Those terminals are still loose.")
	elif _coil == "out":
		_say_meki("Power's back, but there's nothing in the circuit. It needs a coil.")


## Gana touches something live: a flash, a jolt, the meter fights.
func _shock() -> void:
	_busy = true
	_play(ZAP, 0.0, 1.0)
	_play(SPARK, -6.0, 0.8)
	_struggle(2.6)
	_shake = 0.45
	_rumble(0.9, 1.0, 0.45)
	_burst(1.0)
	_flash.color = Color(0.82, 0.9, 1.0, 0.85)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var story := get_tree().get_first_node_in_group("crash_story")
	if story:
		story.call("stutter", 0.7)
	await get_tree().create_timer(0.5).timeout
	_busy = false
	var meki := _meki()
	if meki and not Game.state().has_flag("heater_shocked"):
		Game.state().set_flag("heater_shocked")
		hud().think(["Agh! Damn it!", ["MEKI", "Gana! Cut the power first. The main lever, on the right."]], "", false, true)
	else:
		hud().think(["Ow! Power's still on."], "", false, true)


func _struggle(seconds: float) -> void:
	_struggle_t = maxf(_struggle_t, seconds)
	_snd_struggle.volume_db = -4.0
	_snd_struggle.play()


func _target_volts() -> float:
	if not _powered:
		return V_OFF
	if _coil == "burnt":
		return V_SICK
	if _coil == "out":
		return V_NO_LOAD
	return V_GOOD if _fixed() else V_SICK


static func _volts_to_angle(v: float) -> float:
	return lerpf(HeaterPanelModel.NEEDLE_MIN, HeaterPanelModel.NEEDLE_MAX, clampf(v / 600.0, 0.0, 1.0))


## The needle on a spring: it swings and settles, flutters on a sick
## circuit, and fights wildly while struggling.
func _update_meter(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var v := _target_volts()
	if _powered and _coil == "burnt":
		v += sin(t * 7.0) * 14.0 + sin(t * 23.0) * 6.0
	elif _powered and _fixed():
		v += sin(t * 31.0) * 1.5
	if _struggle_t > 0.0:
		_struggle_t -= delta
		v = 300.0 + sin(t * 9.0) * 170.0 + sin(t * 27.0) * 90.0 + randf_range(-60.0, 60.0)
		if _struggle_t <= 0.0:
			var tw := create_tween()
			tw.tween_property(_snd_struggle, "volume_db", -40.0, 0.6)
			tw.tween_callback(_snd_struggle.stop)
	var target := _volts_to_angle(v)
	var k := 90.0
	var damp := 9.0
	_needle_v += ((target - _needle) * k - _needle_v * damp) * delta
	_needle += _needle_v * delta
	if _needle < HeaterPanelModel.NEEDLE_MIN:
		_needle = HeaterPanelModel.NEEDLE_MIN
		_needle_v = absf(_needle_v) * 0.3
	model.set_needle(_needle)


## The burnt coil arcs now and then while it has power: sparks, a blue
## flash, a crackle, its heart glowing.
func _update_coil_fx(delta: float) -> void:
	var ember := 0.0
	if _coil == "burnt" and _powered:
		_spark_wait -= delta
		if _spark_wait <= 0.0:
			_spark_wait = randf_range(1.6, 5.5)
			_burst(randf_range(0.4, 0.9))
			_play(SPARK, randf_range(-10.0, -4.0), randf_range(0.85, 1.2))
		ember = 0.35 + 0.25 * sin(Time.get_ticks_msec() * 0.011) + (0.6 if _spark_light.visible else 0.0)
	for m in _coil_mats:
		m.set_shader_parameter("ember", ember)


func _burst(strength: float) -> void:
	_sparks.position = _arc_point()
	_sparks.amount = int(20 + 40 * strength)
	_sparks.restart()
	_spark_light.position = _arc_point() + Vector3(0, 0, 0.05)
	_spark_light.visible = true
	var tw := create_tween()
	for i in 4:
		tw.tween_property(_spark_light, "light_energy", randf_range(1.5, 4.0) * strength, 0.03)
		tw.tween_property(_spark_light, "light_energy", randf_range(0.0, 0.6), 0.04)
	tw.tween_property(_spark_light, "light_energy", 0.0, 0.08)
	tw.tween_callback(func() -> void: _spark_light.visible = false)


# ---------------------------------------------------------------- Meki ---

func _meki() -> Node3D:
	return get_tree().get_first_node_in_group("meki") as Node3D


## Meki hovers above Gana's shoulder and lights the panel (or puts it out).
func _meki_light(on: bool) -> void:
	var meki := _meki()
	if meki == null or not Game.state().meki_online:
		return
	if on:
		# Up and to the right, just behind the view: never in the shot,
		# the beam raking across the panel from where a held torch would.
		var target := model.to_global(Vector3(0.2, -0.05, -0.36))
		meki.call("hold_at", to_global(Vector3(0.34, 0.4, 0.86)), target)
		meki.call("flashlight", true, target)
	else:
		meki.call("flashlight", false)
		if _mode != "work":
			meki.call("release")


## Gana out of the shot: every mesh, particle and light of his hidden
## while the panel view is up (and put back as they were).
var _gana_hidden: Array = []

func _hide_gana(on: bool) -> void:
	if not on:
		for n: Node3D in _gana_hidden:
			if is_instance_valid(n):
				n.visible = true
		_gana_hidden.clear()
		return
	if _player == null:
		return
	for n: Node3D in _player.find_children("*", "VisualInstance3D", true, false):
		if n.visible and not (n is Camera3D):
			n.visible = false
			_gana_hidden.append(n)


## The view in the dark (the power cut): the ship's ambient and reflected
## light gone from the panel camera, so only Meki's torch lights the panel.
func _dark(on: bool) -> void:
	if _cam == null:
		return
	if not on:
		_cam.environment = null
		return
	var base: Environment = get_world_3d().environment
	if base == null:
		return
	var env := base.duplicate() as Environment
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.03, 0.034, 0.045)
	env.ambient_light_energy = 0.12
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_cam.environment = env


func _say_meki(line: String) -> void:
	hud().think([["MEKI", line]], "", true, true)


func _on_flag(flag: String) -> void:
	# Meki's first job once he's awake: the cold.
	if flag == "meki_repaired" and not Game.state().has_flag("heater_fixed"):
		await get_tree().create_timer(7.0).timeout
		hud().think([["MEKI", "Gana, the cabin's at four degrees and falling. The heater's dead."],
			["MEKI", "Its panel's on the corridor wall by the engineering door. I'd bet the coil burnt out in the crash."]],
			"meki_heater_hint", false, true)


# ------------------------------------------------------------------ UI ---

func _build_ui() -> void:
	if _ui:
		return
	_ui = Control.new()
	_ui.name = "HeaterPanelView"
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_ui.add_child(_flash)
	var font := preload("res://ui/fonts/JetBrainsMono-Regular.ttf")
	_title = Label.new()
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.position = Vector2(-300, 34)
	_title.size = Vector2(600, 30)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", font)
	_title.add_theme_font_size_override("font_size", 17)
	_title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.45, 0.95))
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_title.add_theme_constant_override("shadow_offset_y", 2)
	_ui.add_child(_title)
	_hint = Label.new()
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position = Vector2(-500, -78)
	_hint.size = Vector2(1000, 40)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_override("font", font)
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 0.92))
	_hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_hint.add_theme_constant_override("shadow_offset_y", 2)
	_ui.add_child(_hint)
	hud().add_overlay(_ui)


func _grab_label() -> String:
	return Gamepad.button_name(JOY_BUTTON_RIGHT_SHOULDER) if Gamepad.using_pad else "G"


func _update_hint() -> void:
	if _hint == null:
		return
	var pad := Gamepad.using_pad
	var hold := "Hold " + (_grab_label() if pad else "G or right mouse") + " + "
	var mv := func(dir: String) -> String:
		if pad:
			return "push the stick " + dir
		return {"left": "drag left", "right": "drag right", "up": "drag up", "down": "drag down"}[dir]
	var act := ""
	match _sel:
		"door":
			act = hold + (mv.call("right") + " to shut the door" if _door_open else mv.call("left") + " to open the door")
		"lever":
			act = hold + (mv.call("down") + " to cut the power" if _powered else mv.call("up") + " to restore power")
		"coil":
			if _coil == "burnt":
				act = "Live. Cut the power first" if _powered else hold + mv.call("down") + " to pull the coil out"
			elif _coil == "out":
				act = hold + mv.call("up") + " to fit the new coil" if Game.state().has_item("coil") else "Needs a new coil"
			else:
				act = "Coil fitted"
		"nut0", "nut1", "nut2":
			var i := int(_sel.substr(3))
			if _nut[i] >= 1.0:
				act = "Tight"
			elif _powered:
				act = "Live. Cut the power first"
			elif not Game.state().has_item("ratchet"):
				act = "Needs a ratchet"
			else:
				act = hold + ("circle the stick clockwise" if pad else "circle the mouse clockwise") + " to tighten"
	var nav := "     ·     " + ("D-pad: select" if pad else "Arrows: select") + "     ·     " + (Gamepad.button_name(JOY_BUTTON_B) if pad else "Esc") + ": step back"
	_hint.text = act + nav


func _rumble(weak: float, strong: float, seconds: float) -> void:
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, weak, strong, seconds)


func _play(path: String, db: float, pitch: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.bus = AudioHub.BUS_SFX
	p.unit_size = 2.0
	p.volume_db = db
	p.pitch_scale = pitch
	p.position = model.position + Vector3(0.08, 0.0, 0.05)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
