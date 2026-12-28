class_name MekiRepair
extends Interactable

## Meki's repair on the engineering workbench, by hand (the user's design,
## December 2026). interactables/workbench.gd opens it.
##
##   open    the view moves into Gana's eyes at the bench; the scanner over it
##           sweeps Meki once and says what's wrong: a blown fuse
##   turn    drag him with the mouse (arrows/WASD, or the left stick, for one
##           portion at a time). Let go and he rolls on to the nearest portion
##           of himself and locks there: front, back, either side, his top,
##           his underside. He always rests on the bench, never in it
##   nuts    four of them hold the hub on his left side; each is undone on its
##           own, with the ratchet
##   panel   the hub comes away; inside are his wiring and the burnt fuse
##   fuse    out with the burnt one, in with the new one from Gana's pockets,
##           and its ends run in with the welding torch
##   close   the panel and its four nuts back on
##   wake    he starts up a piece at a time, and the view goes back to Gana
##
## There's nothing to equip: having the tool or part on him is enough, as at
## the heater. What can be used lights up under the mouse with the usual
## silhouette and key; click it or press E. Esc steps back, and every step is
## a saved flag, so it carries on from where it was.
##
## Flags: meki_scanned, meki_nut_off_0..3, meki_panel_off, meki_fuse_out,
## meki_fuse_in, meki_fuse_secured, meki_panel_on, meki_nut_on_0..3 (then meki_repaired).
##
## This node's frame is the bench's: origin on the mat under Meki, X to the
## screen's right, Y up, Z towards Gana.

signal finished

@export_group("Seconds")
@export var enter_time := 0.8
@export var leave_time := 0.8
@export var scan_power_time := 0.4
@export var scan_sweep_time := 2.5
@export var scan_fade_time := 0.3
@export var result_fade_time := 0.4
@export var nut_time := 1.1
@export var panel_time := 0.8
@export var fuse_time := 0.7
@export var torch_time := 1.9
## The wake-up: silence, first hum, status lights, machinery, his lens, and
## his awakening.
@export var wake_silence := 0.6
@export var wake_hum := 0.6
@export var wake_lights := 0.8
@export var wake_machinery := 0.8
@export var wake_lens := 0.7
@export var wake_rise := 1.5
@export_group("Turning")
@export var drag_speed := 0.0085          ## radians a pixel
@export var damping := 11.0               ## how quickly he follows the hand
@export var roll_on := 0.10               ## seconds of a flick he carries on for

const HATCH_YAW := PI * 0.5
## How far each portion leans back towards Gana's eyes: his sides, then his
## underside and his top.
const LEAN := 0.24
const LEANS: Array[float] = [-1.3, LEAN, 1.3]
const EYE := Vector3(0.0, 0.60, 0.98)
const LOOK := Vector3(0.0, 0.235, 0.0)
const FOV := 44.0
## Leaning in on the hatch: how far of the way to it Gana's eyes come and the
## lens, at the nuts and panel, and again with the fuse in reach.
const LEAN_IN := {"undo": [0.30, 32.0], "open": [0.30, 32.0], "tighten": [0.30, 32.0],
	"remove": [0.50, 25.0], "fit": [0.50, 25.0], "secure": [0.46, 27.0]}
const GLOW := 0.55
## Where what comes off is put down (this frame), and the fuse.
const PANEL_SPOT := Vector3(-0.415, 0.012, 0.02)
const NUT_SPOTS: Array[Vector3] = [Vector3(0.20, -0.0285, 0.123), Vector3(0.245, -0.0285, 0.128), Vector3(0.29, -0.0285, 0.121), Vector3(0.335, -0.0285, 0.127)]
const FUSE_SPOT := Vector3(0.30, 0.0, 0.05)

const CLICK := "res://audio/sfx/click.ogg"
const THUNK := "res://audio/sfx/thunk.ogg"
const BEEP := "res://audio/sfx/beep.ogg"
const BOOT := "res://audio/sfx/boot.ogg"
const WELD := "res://audio/sfx/weld.ogg"
const SPARK := "res://audio/sfx/spark.ogg"
const CLUNK := "res://audio/heater/lever_clunk.wav"
const WHIRR := "res://audio/heater/machine_struggle.wav"
const HUM := "res://audio/wreck/emergency_buzz.wav"

var scanner: BenchScanner
var hatch: MekiHatch
var is_open := false
var busy := false
## Where he's turned to, and where he's turning to.
var yaw := 0.0
var pitch := LEAN
var want_yaw := 0.0
var want_pitch := LEAN
## The part under the mouse (or chosen on the controller): "" or an id.
var hover := ""

var _meki: Node3D
var _view: Control
var _cam: Camera3D
var _focus: ShaderMaterial
var _glow: SpotLight3D
var _prev_cam: Camera3D
var _rest := PackedVector3Array()   # his furthest points, for resting him
var _settle := 1.0                  # 0 as he lay .. 1 sat up for the repair
var _settle_from := Transform3D.IDENTITY
var _placed := Vector2(INF, INF)
var _drag := false
var _dragged := 0.0
var _flick := Vector2.ZERO
var _locked := true
var _nav_armed := true
var _mouse := Vector2.ZERO
var _sets := {}
var _ratchet: RatchetModel
var _torch: PocketTorch
var _scan_mat: ShaderMaterial
var _hidden: Array[Node3D] = []


func _enter_tree() -> void:
	pass   # not for the player to walk up to: the workbench is


func _ready() -> void:
	set_process(false)
	set_process_input(false)


## Every step's flag in order, the first one not done: what's next.
func stage() -> String:
	var gs := Game.state()
	if not gs.has_flag("meki_scanned"):
		return "scan"
	if not gs.has_flag("meki_panel_off"):
		return "undo" if _nuts_left("off") else "open"
	if not gs.has_flag("meki_fuse_out"):
		return "remove"
	if not gs.has_flag("meki_fuse_in"):
		return "fit"
	if not gs.has_flag("meki_fuse_secured"):
		return "secure"
	if not gs.has_flag("meki_panel_on"):
		return "close"
	return "tighten" if _nuts_left("on") else "wake"


func _nuts_left(way: String) -> bool:
	for i in 4:
		if not Game.state().has_flag("meki_nut_%s_%d" % [way, i]):
			return true
	return false


# ------------------------------------------------------- in and out ---

func open(meki: Node3D) -> void:
	if is_open or meki == null:
		return
	is_open = true
	busy = true
	_meki = meki
	_prepare()
	if hatch == null:
		is_open = false
		busy = false
		return
	_view.visible = true
	_view.hint("")
	_prev_cam = get_viewport().get_camera_3d()
	if _prev_cam:
		_cam.global_transform = _prev_cam.global_transform
		_cam.fov = _prev_cam.fov
	_cam.make_current()
	_settle_from = global_transform.affine_inverse() * Transform3D(_body().global_basis.orthonormalized(), _meki.global_position)
	_settle = 0.0
	_placed = Vector2(INF, INF)
	want_yaw = yaw
	want_pitch = pitch
	_hide_gana(true)
	set_process(true)
	set_process_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var from := _cam.global_transform
	var fov0 := _cam.fov
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		_settle = t
		_cam.global_transform = from.interpolate_with(_eye(), t)
		_cam.fov = lerpf(fov0, FOV, t)
		_focus.set_shader_parameter("amount", t)
		_glow.light_energy = GLOW * t, 0.0, 1.0, enter_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	if stage() == "scan":
		await _scan()
	else:
		scanner.light(true, scan_power_time)
	if stage() == "undo" and not _any_off():
		_view.show_result(true, result_fade_time)
	if stage() == "wake":
		_wake()
		return
	busy = false
	_update_hint()


func close() -> void:
	if not is_open or busy:
		return
	busy = true
	_drag = false
	want_yaw = _nearest_yaw(yaw)
	want_pitch = _nearest_pitch(pitch)
	await _leave()


func _leave() -> void:
	_choose("")
	_view.show_result(false, 0.2)
	_view.hint("")
	scanner.light(false, leave_time)
	var from := _cam.global_transform
	var fov0 := _cam.fov
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(_prev_cam):
			_cam.global_transform = from.interpolate_with(_prev_cam.global_transform, t)
			_cam.fov = lerpf(fov0, _prev_cam.fov, t)
		_focus.set_shader_parameter("amount", 1.0 - t)
		_glow.light_energy = GLOW * (1.0 - t), 0.0, 1.0, leave_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	_hide_gana(false)
	_view.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	set_process(false)
	set_process_input(false)
	is_open = false
	busy = false


func _body() -> Node3D:
	return _meki.call("body")


## Everything the repair needs, made the first time it's opened.
func _prepare() -> void:
	if _view == null:
		_view = (load("res://interactables/meki_repair/repair_view.gd") as GDScript).new()
		_view.name = "MekiRepairView"
		_view.visible = false
		hud().add_overlay(_view)
		_cam = Camera3D.new()
		_cam.name = "RepairCamera"
		_cam.near = 0.03
		add_child(_cam)
		var quad := MeshInstance3D.new()
		quad.name = "Focus"
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		quad.mesh = q
		quad.extra_cull_margin = 1000.0
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_focus = ShaderMaterial.new()
		_focus.shader = load("res://interactables/meki_repair/bench_focus.gdshader")
		# Before anything else see-through, so glass and outlines stay sharp.
		_focus.render_priority = -100
		quad.material_override = _focus
		quad.position.z = -0.1
		_cam.add_child(quad)
		# The wrist terminal's amber glow, from Gana's arm.
		_glow = SpotLight3D.new()
		_glow.name = "WristGlow"
		_glow.position = Vector3(-0.16, -0.05, 0.0)
		_glow.rotation = Vector3(-0.05, -0.16, 0)
		_glow.light_color = Color(1.0, 0.88, 0.72)
		_glow.light_energy = 0.0
		_glow.spot_range = 2.0
		_glow.spot_angle = 30.0
		_glow.light_specular = 0.4
		_cam.add_child(_glow)
		_ratchet = RatchetModel.new()
		_ratchet.name = "Ratchet"
		_ratchet.socket = true
		_ratchet.visible = false
		add_child(_ratchet)
		_torch = PocketTorch.new()
		_torch.name = "PocketTorch"
		_torch.visible = false
		add_child(_torch)
	if hatch == null or not is_instance_valid(hatch):
		hatch = MekiHatch.fit(_meki)
		if hatch == null:
			return
		_measure()
		_scan_mat = ShaderMaterial.new()
		_scan_mat.shader = load("res://interactables/meki_repair/scan_line.gdshader")
	_restore()


## The parts as the flags say they are.
func _restore() -> void:
	var gs := Game.state()
	for i in 4:
		if gs.has_flag("meki_nut_off_%d" % i) and not gs.has_flag("meki_nut_on_%d" % i):
			_put(hatch.nuts[i], self, _nut_down(i))
		else:
			_put(hatch.nuts[i], hatch, Transform3D(Basis.IDENTITY, MekiHatch.NUTS[i]))
	if gs.has_flag("meki_panel_off") and not gs.has_flag("meki_panel_on"):
		_put(hatch.panel, self, _panel_down())
	else:
		_put(hatch.panel, hatch, Transform3D.IDENTITY)
	if gs.has_flag("meki_fuse_out"):
		_put(hatch.fuse_old, self, _fuse_down())
	hatch.fuse_new.visible = gs.has_flag("meki_fuse_in")
	for w in hatch.welds:
		w.visible = gs.has_flag("meki_fuse_secured")


func _put(n: Node3D, parent: Node3D, at: Transform3D) -> void:
	if n.get_parent() != parent:
		n.reparent(parent, false)
	n.transform = at


func _nut_down(i: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, i * 1.3) * Basis(Vector3.RIGHT, -PI * 0.5), NUT_SPOTS[i])


func _panel_down() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -PI * 0.5), PANEL_SPOT)


func _fuse_down() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, 0.7), FUSE_SPOT)


func _any_off() -> bool:
	for i in 4:
		if Game.state().has_flag("meki_nut_off_%d" % i):
			return true
	return false


# ---------------------------------------------------------- turning him ---

## His furthest points out in every direction, from his meshes, so that he can
## be set down on the bench whichever way he's turned.
func _measure() -> void:
	var to_body := _body().global_transform.affine_inverse()
	var far := {}
	for mi: MeshInstance3D in _body().find_children("*", "MeshInstance3D", true, false):
		if mi.name.begins_with("Outline") or hatch.is_ancestor_of(mi) and not hatch.panel.is_ancestor_of(mi):
			continue
		var xf := to_body * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var v: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for i in range(0, v.size(), maxi(1, v.size() / 2500)):
				var p := xf * v[i]
				var key := Vector3i((p.normalized() * 8.0).round())
				if not far.has(key) or (far[key] as Vector3).length_squared() < p.length_squared():
					far[key] = p
	_rest = PackedVector3Array(far.values())


## His orientation (this frame) for a yaw and a lean. At 0, 0 his lens faces
## Gana; more yaw turns his front to the right, more lean tips it up.
static func turned(y: float, p: float) -> Basis:
	return Basis(Vector3.RIGHT, -p) * Basis(Vector3.UP, y - PI * 0.5)


## How high his middle is with him resting on the mat like that.
func rest_height(b: Basis) -> float:
	var low := 0.0
	for p in _rest:
		low = minf(low, (b * p).y)
	return 0.002 - low


func _place() -> void:
	var now := Vector2(yaw, pitch)
	if now.is_equal_approx(_placed) and _settle >= 1.0:
		return
	_placed = now if _settle >= 1.0 else Vector2(INF, INF)
	var b := turned(yaw, pitch)
	if _settle < 1.0:
		b = Basis(_settle_from.basis.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), _settle))
	var at := Vector3(0, rest_height(b), 0)
	if _settle < 1.0:
		at = _settle_from.origin.lerp(at, _settle)
		at.y = maxf(at.y, rest_height(b))
	_body().position = Vector3.ZERO
	_meki.global_position = global_transform * at
	_body().global_basis = global_basis * b


static func _nearest_yaw(y: float) -> float:
	return roundf(y / (PI * 0.5)) * PI * 0.5


static func _nearest_pitch(p: float) -> float:
	var best := LEANS[0]
	for l in LEANS:
		if absf(l - p) < absf(best - p):
			best = l
	return best


## One portion round: x to the right, y up.
func turn_by(x: int, y: int) -> void:
	if busy:
		return
	want_yaw = _nearest_yaw(want_yaw) + x * PI * 0.5
	var i := LEANS.find(_nearest_pitch(want_pitch))
	want_pitch = LEANS[clampi(i + y, 0, LEANS.size() - 1)]
	_locked = false


## Which way he's locked, for tests and the close view: his hatch to Gana.
func on_hatch() -> bool:
	return absf(wrapf(want_yaw - HATCH_YAW, -PI, PI)) < 0.01 and absf(want_pitch - LEAN) < 0.01


func _to_hatch() -> void:
	want_yaw = yaw + wrapf(HATCH_YAW - yaw, -PI, PI)
	want_pitch = LEAN
	while absf(yaw - want_yaw) > 0.01 or absf(pitch - want_pitch) > 0.01:
		await get_tree().process_frame
	yaw = want_yaw
	pitch = want_pitch
	_place()


func _turn(delta: float) -> void:
	var k := 1.0 - exp(-damping * delta)
	yaw = lerpf(yaw, want_yaw, k)
	pitch = lerpf(pitch, want_pitch, k)
	if not _drag and not _locked and absf(yaw - want_yaw) < 0.03 and absf(pitch - want_pitch) < 0.03:
		_locked = true
		if not busy:
			_play(CLICK, -20.0, 0.75)
			_rumble(0.15, 0.05)
	if _locked and not _drag:
		if absf(yaw - want_yaw) < 0.0005:
			yaw = want_yaw
		if absf(pitch - want_pitch) < 0.0005:
			pitch = want_pitch


# --------------------------------------------------------------- the view ---

func _eye() -> Transform3D:
	return global_transform * Transform3D(Basis.looking_at(LOOK - EYE, Vector3.UP), EYE)


func _process(delta: float) -> void:
	if not is_open:
		return
	if _settle >= 1.0:
		if not busy and not hud().dialogue().is_open():
			_steer()
		_turn(delta)
	_place()
	# Sharp as far as the back of him, whatever the view's doing.
	_focus.set_shader_parameter("focus", _cam.global_position.distance_to(_meki.global_position) + 0.17)
	if _settle < 1.0:
		return
	if stage() != "wake" and not (busy and stage() == "scan"):
		_zoom(delta)
	if not busy:
		_look_for_part()


## Once he's locked with the hatch facing her way Gana leans in on it, and
## sits back for turning him or for anything lying on the bench.
func _zoom(delta: float) -> void:
	var near := on_hatch() and not _drag and LEAN_IN.has(stage())
	var k := 1.0 - exp(-5.0 * delta)
	var fov := FOV
	var aim := _eye()
	if near:
		var at := hatch.global_position
		aim.origin = aim.origin.lerp(at, LEAN_IN[stage()][0])
		aim = aim.looking_at(at, global_basis.y)
		fov = LEAN_IN[stage()][1]
	_cam.fov = lerpf(_cam.fov, fov, k)
	_cam.global_transform = _cam.global_transform.interpolate_with(aim, k)


# ------------------------------------------------------------ what's usable ---

## The parts that can be used now: id, outline, where it is, how big round
## (metres), which way it faces (zero: any) and the word beside the key.
func parts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var gs := Game.state()
	var face := hatch.global_basis.z.normalized()
	match stage():
		"undo", "tighten":
			var way := "off" if stage() == "undo" else "on"
			for i in 4:
				if not gs.has_flag("meki_nut_%s_%d" % [way, i]):
					out.append({"id": "nut%d" % i, "at": hatch.to_global(MekiHatch.NUTS[i]), "r": 0.0105, "n": face,
						"word": "Loosen" if way == "off" else "Tighten"})
		"open":
			out.append({"id": "panel", "at": hatch.to_global(Vector3(0, 0, 0.03)), "r": 0.068, "n": face, "word": "Open"})
		"remove":
			out.append({"id": "fuse", "at": hatch.to_global(MekiHatch.FUSE_AT), "r": 0.024, "n": face, "word": "Remove"})
		"fit":
			out.append({"id": "slot", "at": hatch.to_global(MekiHatch.FUSE_AT), "r": 0.024, "n": face, "word": "Fit fuse"})
		"secure":
			out.append({"id": "weld", "at": hatch.to_global(MekiHatch.FUSE_AT), "r": 0.024, "n": face, "word": "Secure"})
		"close":
			out.append({"id": "panel", "at": hatch.panel.global_position, "r": 0.07, "n": Vector3.ZERO, "word": "Refit"})
	return out.filter(func(p: Dictionary) -> bool:
		return p.n == Vector3.ZERO or (p.n as Vector3).dot((_cam.global_position - p.at).normalized()) > 0.35)


func _find_part(id: String) -> Dictionary:
	for p in parts():
		if p.id == id:
			return p
	return {}


## The usable part under a point on the screen, "" for none.
func part_at(px: Vector2) -> String:
	var best := ""
	var best_d := 1.0
	for p in parts():
		if _cam.is_position_behind(p.at):
			continue
		var c := _cam.unproject_position(p.at)
		var r := maxf(18.0, c.distance_to(_cam.unproject_position((p.at as Vector3) + _cam.global_basis.x * float(p.r))))
		var d := c.distance_to(px) / r
		if d < best_d:
			best_d = d
			best = p.id
	return best


func _look_for_part() -> void:
	var id := hover
	if Gamepad.using_pad:
		if _find_part(id).is_empty():
			var all := parts()
			id = all[0].id if not all.is_empty() else ""
	else:
		id = "" if _drag and _dragged > 6.0 else part_at(_mouse)
	if id != hover:
		_choose(id)
	elif _key and _key.visible:
		_key.global_position = _key_spot()
	# Where the new fuse goes, once Gana has one.
	if stage() == "fit" and hover != "slot":
		(hatch.ghosts["fuse"] as OutlineSet).show(Game.state().has_item("fuse"), OutlineSet.AMBER)


func _choose(id: String) -> void:
	for o: OutlineSet in _sets.values():
		o.show(false)
	if hatch:
		for g: OutlineSet in hatch.ghosts.values():
			g.show(false)
	hover = id
	if id == "":
		_show_key(false)
		return
	_outline(id).show(true, OutlineSet.WHITE)
	key_word = _find_part(id).get("word", "")
	_show_key(true)


func _outline(id: String) -> OutlineSet:
	if id == "slot":
		return hatch.ghosts["fuse"]
	if stage() == "tighten":
		return hatch.ghosts[id]
	if not _sets.has(id):
		var n: Node3D = hatch.fuse_old if id == "fuse" else (hatch.fuse_new if id == "weld" else (hatch.panel if id == "panel" else hatch.nuts[int(id.substr(3))]))
		_sets[id] = OutlineSet.new(n, 0.0022)
	return _sets[id]


func _key_spot() -> Vector3:
	var p := _find_part(hover)
	if p.is_empty():
		return global_position
	return (p.at as Vector3) + _cam.global_basis.y * (float(p.r) + 0.012)


# ------------------------------------------------------------------ input ---

func _input(event: InputEvent) -> void:
	if not is_open:
		return
	Gamepad.note(event)
	if hud().dialogue().is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
		return
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		_mouse = m.position
		if _drag:
			_dragged += m.relative.length()
			if not busy and _dragged > 6.0:
				want_yaw += m.relative.x * drag_speed
				want_pitch = clampf(want_pitch - m.relative.y * drag_speed, LEANS[0], LEANS[-1])
				_flick = m.velocity * drag_speed
				_locked = false
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		_mouse = b.position
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_drag = true
				_dragged = 0.0
				_flick = Vector2.ZERO
			elif _drag:
				let_go()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") or (event is InputEventJoypadButton and event.is_action_pressed("ui_accept")):
		use(hover)
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		if event.is_pressed() and not busy:
			_next_part(1 if (event as InputEventJoypadButton).button_index in [JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN] else -1)
		get_viewport().set_input_as_handled()
	else:
		for a in ["toggle_vitals", "headlight", "read", "drink", "discoveries", "wrist_terminal", "interact", "grab"]:
			if InputMap.has_action(a) and event.is_action(a):
				get_viewport().set_input_as_handled()
				return


## The button's up: a click if he hardly moved, else he rolls on to the
## nearest portion and locks.
func let_go() -> void:
	_drag = false
	if _dragged <= 6.0:
		use(part_at(_mouse) if not busy else "")
		return
	if busy:
		return
	var on := (_flick * roll_on).limit_length(0.9)
	want_yaw = _nearest_yaw(want_yaw + on.x)
	want_pitch = _nearest_pitch(want_pitch - on.y)
	_locked = false
	_update_hint()


func _next_part(way: int) -> void:
	var ids := parts().map(func(p: Dictionary) -> String: return p.id)
	if not ids.is_empty():
		_choose(ids[wrapi(ids.find(hover) + way, 0, ids.size())])


## Arrows, WASD or the left stick: one portion a push.
func _steer() -> void:
	var v := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	if InputMap.has_action("ui_left") and v.length() < 0.3 and not Gamepad.using_pad:
		v = Input.get_vector("ui_left", "ui_right", "ui_down", "ui_up")
	if v.length() < 0.3:
		_nav_armed = true
	elif _nav_armed and v.length() > 0.6 and not _drag:
		_nav_armed = false
		if absf(v.x) >= absf(v.y):
			turn_by(int(signf(v.x)), 0)
		else:
			turn_by(0, -int(signf(v.y)))
		_update_hint()


func _update_hint() -> void:
	if Gamepad.using_pad:
		_view.hint("Left stick: turn Meki     ·     %s: use     ·     %s: step back" % [Gamepad.label("interact", "E"), Gamepad.button_name(JOY_BUTTON_B)])
	else:
		_view.hint("Drag: turn Meki     ·     E or click: use     ·     Esc: step back")


# -------------------------------------------------------------- the scan ---

func _scan() -> void:
	scanner.light(true, scan_power_time)
	_play(CLUNK, -10.0, 1.25)
	await _wait(scan_power_time)
	var meshes := _body().find_children("*", "MeshInstance3D", true, false).filter(func(m: Node) -> bool: return not m.name.begins_with("Outline"))
	for m: MeshInstance3D in meshes:
		m.material_overlay = _scan_mat
	var axis := global_basis.x.normalized()
	_scan_mat.set_shader_parameter("axis", axis)
	scanner.drop = scanner.global_position.y - global_position.y
	var whirr := _play(WHIRR, -13.0, 1.35)
	var sweep := func(t: float, level: float) -> void:
		scanner.set_sweep(t, level)
		_scan_mat.set_shader_parameter("at", axis.dot(scanner.emitter()))
		_scan_mat.set_shader_parameter("level", level)
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: sweep.call(t, smoothstep(0.0, 0.06, t)), 0.0, 1.0, scan_sweep_time)
	tw.tween_method(func(l: float) -> void: sweep.call(1.0, l), 1.0, 0.0, scan_fade_time)
	if whirr:
		tw.parallel().tween_property(whirr, "volume_db", -50.0, scan_fade_time)
	await tw.finished
	if is_instance_valid(whirr):
		whirr.queue_free()
	for m: MeshInstance3D in meshes:
		m.material_overlay = null
	scanner.set_sweep(0.0, 0.0)
	_play(BEEP, -8.0, 1.0)
	Game.state().set_flag("meki_scanned")


# ------------------------------------------------------------- the hands-on ---

## Use a part (its id from parts()).
func use(id: String) -> void:
	if busy or id == "" or _find_part(id).is_empty():
		return
	var gs := Game.state()
	if id.begins_with("nut") and not gs.has_item("ratchet"):
		_refuse("Socket wrench required.")
		return
	if id == "slot" and not gs.has_item("fuse"):
		_refuse("Replacement fuse required.")
		return
	if id == "weld" and not gs.has_item("welder"):
		_refuse("Welding torch required.")
		return
	busy = true
	var doing := stage()
	_choose("")
	_view.show_result(false, 0.25)
	if not on_hatch() or not _locked:
		_locked = true
		await _to_hatch()
	match doing:
		"undo":
			await _undo_nut(int(id.substr(3)))
		"open":
			await _take_panel()
		"remove":
			await _take_fuse()
		"fit":
			await _fit_fuse()
		"secure":
			await _torch_fuse()
		"close":
			await _refit_panel()
		"tighten":
			await _do_up_nut(int(id.substr(3)))
	if stage() == "wake":
		_wake()
		return
	busy = false


func _refuse(why: String) -> void:
	_view.notice(why)
	_play(THUNK, -16.0, 1.5)


## The ratchet over nut i: `off` metres short of it, its handle at `angle`.
func _hold_ratchet(i: int, off: float, angle: float, up: float) -> void:
	var at := MekiHatch.NUTS[i] + Vector3(0, 0, MekiHatch.THREAD * up + off - RatchetModel.SOCKET_TIP - MekiHatch.NUT_H * 0.3)
	_ratchet.global_transform = hatch.global_transform.orthonormalized() * Transform3D(Basis(Vector3.BACK, angle), at)


## Seat the ratchet, work the nut `way` (1 undoes it, -1 does it up) in three
## swings with the ratchet clicking back between them, and lift off.
func _work_nut(i: int, way: float, t: float) -> void:
	var n := MekiHatch.NUTS[i]
	# The handle hangs clear of the hub: out past this nut.
	var out := atan2(n.x, -n.y)
	var rest := out - way * 0.45
	var from := 0.0 if way > 0.0 else 1.0
	var climb := [from]
	var turn := [0.0]
	_ratchet.visible = true
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: _hold_ratchet(i, k * 0.055, rest + k * 0.3, climb[0]), 1.0, 0.0, t * 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: _play(CLICK, -9.0, 0.7))
	for s in 3:
		var base := from + (s / 3.0) * way
		var last := [0.0]
		tw.tween_method(func(k: float) -> void:
			climb[0] = base + way * k / 3.0
			turn[0] = way * (s + k) * 0.95
			hatch.set_nut(i, climb[0], turn[0])
			_hold_ratchet(i, 0.0, rest + way * 0.95 * k, climb[0]), 0.0, 1.0, t * 0.145).set_trans(Tween.TRANS_SINE)
		if s < 2:
			tw.tween_method(func(k: float) -> void:
				_hold_ratchet(i, 0.0, rest + way * 0.95 * (1.0 - k), climb[0])
				if k - last[0] > 0.3:
					last[0] = k
					_play(CLICK, -15.0, randf_range(1.45, 1.6)), 0.0, 1.0, t * 0.075)
		tw.tween_callback(func() -> void: _rumble(0.25, 0.05))
	tw.tween_callback(func() -> void: _play(THUNK, -14.0, 1.7 if way > 0.0 else 1.25))
	tw.tween_method(func(k: float) -> void: _hold_ratchet(i, k * 0.055, rest + way * 0.95, climb[0]), 0.0, 1.0, t * 0.12)
	await tw.finished
	_ratchet.visible = false


func _undo_nut(i: int) -> void:
	await _work_nut(i, 1.0, nut_time * 0.8)
	Game.state().set_flag("meki_nut_off_%d" % i)
	await _carry(hatch.nuts[i], self, _nut_down(i), nut_time * 0.2, 0.05)
	_play(CLICK, -16.0, 1.9)


func _do_up_nut(i: int) -> void:
	await _carry(hatch.nuts[i], hatch, Transform3D(Basis.IDENTITY, MekiHatch.NUTS[i] + Vector3(0, 0, MekiHatch.THREAD)), nut_time * 0.2, 0.05)
	await _work_nut(i, -1.0, nut_time * 0.8)
	Game.state().set_flag("meki_nut_on_%d" % i)


func _take_panel() -> void:
	_play(CLUNK, -14.0, 1.6)
	_play(SPARK, -30.0, 0.6)
	var p := hatch.panel
	# It sticks, gives, and comes straight out before it goes anywhere.
	var tw := create_tween()
	tw.tween_property(p, "position:z", 0.003, panel_time * 0.12)
	tw.tween_property(p, "position:z", 0.002, panel_time * 0.06)
	tw.tween_property(p, "position:z", 0.075, panel_time * 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished
	Game.state().set_flag("meki_panel_off")
	await _carry(p, self, _panel_down(), panel_time * 0.5, 0.06)
	_play(THUNK, -13.0, 1.0)


func _refit_panel() -> void:
	var p := hatch.panel
	await _carry(p, hatch, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.075)), panel_time * 0.6, 0.08)
	var tw := create_tween()
	tw.tween_property(p, "position:z", 0.0, panel_time * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	_play(CLUNK, -12.0, 1.3)
	_rumble(0.3, 0.08)
	Game.state().set_flag("meki_panel_on")


func _take_fuse() -> void:
	var f := hatch.fuse_old
	_play(CLICK, -8.0, 1.15)
	var tw := create_tween()
	tw.tween_property(f, "position", MekiHatch.FUSE_AT + Vector3(0, 0, 0.004), fuse_time * 0.2)
	tw.tween_property(f, "position", MekiHatch.FUSE_AT + Vector3(0, 0, 0.075), fuse_time * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished
	Game.state().set_flag("meki_fuse_out")
	await _carry(f, self, _fuse_down(), fuse_time * 0.45, 0.04)
	_play(CLICK, -18.0, 2.0)


func _fit_fuse() -> void:
	var gs := Game.state()
	var f := hatch.fuse_new
	f.position = MekiHatch.FUSE_AT + Vector3(0, -0.02, 0.13)
	f.visible = true
	var tw := create_tween()
	tw.tween_property(f, "position", MekiHatch.FUSE_AT + Vector3(0, 0, 0.012), fuse_time * 0.65).set_trans(Tween.TRANS_SINE)
	tw.tween_property(f, "position", MekiHatch.FUSE_AT, fuse_time * 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await tw.finished
	# Seated: only now is it used up, and only once.
	if not gs.has_flag("meki_fuse_in"):
		gs.remove_item("fuse")
		gs.set_flag("meki_fuse_in")
	_play(CLICK, -3.0, 0.85)
	_play(THUNK, -15.0, 1.6)
	_rumble(0.3, 0.06)


## Run a bead into each clip: the torch comes in from the right, lit, works
## one end and then the other, and the metal cools as it goes.
func _torch_fuse() -> void:
	var t := torch_time
	# The flame's way in: down from the upper right, as Gana holds it.
	var way := Vector3(-0.42, -0.3, -0.86).normalized()
	var hold := func(at: Vector3, back: float) -> void:
		_torch.global_transform = hatch.global_transform.orthonormalized() * Transform3D(Basis.looking_at(way, Vector3.UP), at - way * (0.021 + back))
	var a := MekiHatch.weld_point(1.0)
	var b := MekiHatch.weld_point(-1.0)
	hold.call(a, 0.12)
	_torch.visible = true
	_play(CLICK, -8.0, 1.3)
	_torch.burn(true)
	var hiss := _play(WELD, -7.0, 1.0)
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: hold.call(a, 0.12 * (1.0 - k)), 0.0, 1.0, t * 0.14).set_trans(Tween.TRANS_SINE)
	var run := func(k: float, at: Vector3, bead: MeshInstance3D) -> void:
		bead.visible = k > 0.15
		hatch.set_weld_heat(smoothstep(0.1, 0.5, k))
		hold.call(at + Vector3(0, lerpf(-0.0036, 0.0036, k), 0), 0.0)
	tw.tween_method(func(k: float) -> void: run.call(k, a, hatch.welds[0]), 0.0, 1.0, t * 0.28)
	tw.tween_method(func(k: float) -> void: hold.call(a.lerp(b, k), 0.016 * sin(k * PI)), 0.0, 1.0, t * 0.12).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(k: float) -> void: run.call(k, b, hatch.welds[1]), 0.0, 1.0, t * 0.28)
	tw.tween_callback(func() -> void: _torch.burn(false))
	tw.tween_method(func(k: float) -> void:
		hold.call(b, 0.14 * k)
		hatch.set_weld_heat(1.0 - k * 0.6), 0.0, 1.0, t * 0.18)
	if hiss:
		tw.parallel().tween_property(hiss, "volume_db", -45.0, t * 0.18)
	await tw.finished
	if is_instance_valid(hiss):
		hiss.queue_free()
	_torch.visible = false
	Game.state().set_flag("meki_fuse_secured")
	create_tween().tween_method(hatch.set_weld_heat, 0.4, 0.0, 1.6)


## Lift something over to somewhere else (a place in `parent`), in an arc.
func _carry(n: Node3D, parent: Node3D, to: Transform3D, seconds: float, arc: float) -> void:
	n.reparent(parent, true)
	var from := n.transform
	var up := parent.global_basis.inverse() * global_basis.y * arc
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		var x := from.interpolate_with(to, t)
		x.origin += up * sin(t * PI)
		n.transform = x, 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	n.transform = to


# ------------------------------------------------------------- waking him ---

## The last nut's tight: nothing, then a hum, his lights, his works, his lens,
## and he's up. The view creeps in on him all the while.
func _wake() -> void:
	busy = true
	_choose("")
	_view.hint("")
	_view.show_result(false, 0.2)
	want_yaw = yaw + wrapf(-yaw, -PI, PI)   # his face to Gana
	want_pitch = LEAN
	_locked = true
	var from := _cam.transform
	var fov0 := _cam.fov
	var face := Vector3(0, 0.2, 0)
	var near := Transform3D(Basis.looking_at(face - Vector3(0, 0.5, 0.8), Vector3.UP), Vector3(0, 0.5, 0.8))
	var still := wake_silence + wake_hum + wake_lights + wake_machinery + wake_lens
	var push := create_tween()
	push.tween_method(func(t: float) -> void:
		_cam.transform = from.interpolate_with(near, t)
		_cam.fov = lerpf(fov0, 38.0, smoothstep(0.0, 0.45, t)), 0.0, 1.0, still).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait(wake_silence)
	var hum := _play(HUM, -34.0, 0.8)
	if hum:
		create_tween().tween_property(hum, "volume_db", -22.0, wake_hum)
	await _wait(wake_hum)
	# Status lights: a flicker that catches.
	var end := Time.get_ticks_msec() + int(wake_lights * 1000.0)
	_play(SPARK, -24.0, 1.3)
	while Time.get_ticks_msec() < end:
		var k := 1.0 - (end - Time.get_ticks_msec()) / (wake_lights * 1000.0)
		_meki.call("set_lights", randf_range(0.0, 0.35 + k * 0.6) if randf() > 0.25 else 0.0, 0.0)
		await _wait(randf_range(0.04, 0.11))
	_meki.call("set_lights", 1.0, 0.0)
	# Something inside him turns over; he shivers with it.
	var works := _play(WHIRR, -20.0, 0.75)
	var body := _body()
	var sat := body.quaternion
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < wake_machinery * 1000.0:
		var t := (Time.get_ticks_msec() - t0) * 0.001
		var a := 0.007 * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(wake_machinery - 0.2, wake_machinery, t))
		body.quaternion = sat * Quaternion(Vector3.UP, sin(t * 61.0) * a) * Quaternion(Vector3.RIGHT, sin(t * 47.0) * a)
		await get_tree().process_frame
	body.quaternion = sat
	# His lens.
	_play(BOOT, -4.0, 1.0)
	var eye := create_tween()
	for l: float in [0.35, 0.05, 0.6, 0.45, 1.0]:
		eye.tween_method(func(v: float) -> void: _meki.call("set_lights", 1.0, v), l * 0.6, l, wake_lens / 5.0)
	await eye.finished
	for s: AudioStreamPlayer3D in [hum, works]:
		if is_instance_valid(s):
			var out := s.create_tween()
			out.tween_property(s, "volume_db", -50.0, 0.8)
			out.tween_callback(s.queue_free)
	set_process(false)   # he moves himself from here
	await _meki.call("rise", wake_rise)
	await _leave()
	_meki.call("wake_up")
	finished.emit()


# ------------------------------------------------------------------ odds ---

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Gana out of his own view (and put back as he was).
func _hide_gana(on: bool) -> void:
	if not on:
		for n in _hidden:
			if is_instance_valid(n):
				n.visible = true
		_hidden.clear()
		return
	var player := get_tree().current_scene.get_node_or_null("Player") if get_tree().current_scene else null
	if player == null:
		return
	for n: Node3D in player.find_children("*", "VisualInstance3D", true, false):
		if n.visible:
			n.visible = false
			_hidden.append(n)


func _rumble(strength: float, seconds: float) -> void:
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, strength, strength * 0.5, seconds)


func _play(path: String, db: float, pitch: float) -> AudioStreamPlayer3D:
	if not ResourceLoader.exists(path):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.bus = AudioHub.BUS_SFX
	p.unit_size = 2.0
	p.volume_db = db
	p.pitch_scale = pitch
	p.position = Vector3(0, 0.2, 0.1)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p
