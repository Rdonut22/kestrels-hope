extends Node3D

## The cockpit's flight panel: three switches on the dash (MAIN DRIVE, NAV,
## DIAGNOSTICS) with a reactor gauge, and the HUD projected onto the
## windshield. The pilot seat passes input here in panel view.
##
## The pilot seat drives it: once the backup cell is rerouted, "turn
## everything on" latches all three switches and boots the HUD (power_up).
## The left console lever is the throttle (lever_point(0)).

const SWITCHES := ["MAIN DRIVE", "NAV", "DIAGNOSTICS"]
## Windshield: bottom edge centre and the direction up the glass.
const GLASS_BASE := Vector3(4.0, 0.95, -12.6)
const GLASS_UP := Vector3(0.0, 0.8633, 0.5054)
const HUD_SIZE := Vector2(2.5, 1.26)
const HUD_PX := Vector2i(1060, 534)

var view: Control  # windshield_view.gd
var _levers: Array[Node3D] = []
var _lamps: Array[StandardMaterial3D] = []
var _gauge: Label3D
var _tint: StandardMaterial3D
var _sfx: AudioStreamPlayer


func _ready() -> void:
	add_to_group("cockpit_panel")
	_sfx = AudioStreamPlayer.new()
	_sfx.volume_db = -6.0
	add_child(_sfx)
	_build_switches()
	_build_hud()
	if _all_on():
		view.on = true
		view.boot()


# ---------- building ----------

func _build_switches() -> void:
	# The levers stand in the pedestal's slots between the seats
	# (ship/cockpit_fitout.gd builds the pedestal), sliding forward for on.
	var m := {}
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.17, 0.18, 0.19)
	steel.metallic = 0.7
	steel.roughness = 0.5
	m["steel"] = steel
	var edge := steel.duplicate() as StandardMaterial3D
	edge.albedo_color = Color(0.32, 0.31, 0.29)
	edge.roughness = 0.35
	m["steel_edge"] = edge
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.55, 0.38, 0.2)
	bronze.metallic = 0.85
	bronze.roughness = 0.38
	m["bronze"] = bronze
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.06, 0.06, 0.06)
	rubber.roughness = 0.8
	m["rubber"] = rubber
	var font: Font = load("res://ui/fonts/JetBrainsMono-Bold.ttf")
	var top := Basis(Vector3.RIGHT, -0.12)
	var tc := _local(CockpitFitout.top_centre())
	for i in SWITCHES.size():
		var cap := StandardMaterial3D.new()
		cap.albedo_color = Color(0.1, 0.1, 0.1)
		cap.emission_enabled = true
		cap.emission = Color.BLACK
		m["amber"] = cap
		var pivot := CockpitFitout.make_lever(m)
		pivot.transform = _lever_xf(i, -1.0)
		add_child(pivot)
		_levers.append(pivot)
		# The handle's emitter cap is its status lamp.
		_lamps.append(cap)
		var label := Label3D.new()
		label.text = SWITCHES[i]
		label.font = font
		label.font_size = 20
		label.pixel_size = 0.0006
		label.modulate = Color(0.85, 0.8, 0.65)
		label.outline_size = 0
		# Flat on the pedestal top beside its slot, reading from the seats.
		label.basis = top * Basis(Vector3.RIGHT, -PI / 2) * Basis(Vector3.FORWARD, PI / 2)
		label.position = tc + top * Vector3(CockpitFitout.SLOT_X[i] + 0.034, 0.02, 0.02)
		add_child(label)
		if _is_on(i):
			_set_lever(i, true, false)
		# The user's console model between the seats has its own levers:
		# these stay (the switches still work from the panel view) but
		# aren't drawn.
		pivot.visible = false
		label.visible = false
	_gauge = Label3D.new()
	_gauge.font = font
	_gauge.font_size = 24
	_gauge.pixel_size = 0.0007
	_gauge.outline_size = 0
	_gauge.font_size = 16
	_gauge.basis = Basis(Vector3.RIGHT, -0.12) * Basis(Vector3.RIGHT, -PI / 2)
	_gauge.position = _local(CockpitFitout.top_centre()) + Basis(Vector3.RIGHT, -0.12) * Vector3(0, 0.02, 0.33)
	add_child(_gauge)
	_gauge.visible = false
	_update_gauge()
	Game.state().power_restored_changed.connect(func(_on: bool) -> void: _update_gauge())


func _build_hud() -> void:
	var vp := SubViewport.new()
	vp.size = HUD_PX
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	view = (load("res://ui/windshield_view.gd") as GDScript).new()
	view.size = Vector2(HUD_PX)
	vp.add_child(view)
	var n := Vector3.RIGHT.cross(GLASS_UP)
	var centre := GLASS_BASE + GLASS_UP * (0.25 + HUD_SIZE.y / 2.0)
	var basis := Basis(Vector3.RIGHT, GLASS_UP, n)
	# Darkening film on the glass behind the projection.
	var tint := MeshInstance3D.new()
	var tq := QuadMesh.new()
	tq.size = HUD_SIZE + Vector2(0.1, 0.1)
	tint.mesh = tq
	_tint = StandardMaterial3D.new()
	_tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tint.albedo_color = Color(0.0, 0.02, 0.01, 0.0)
	tint.material_override = _tint
	tint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tint.transform = Transform3D(basis, centre + n * 0.02)
	add_child(tint)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = HUD_SIZE
	quad.mesh = qm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://ship/holo_screen.gdshader")
	mat.set_shader_parameter("screen", vp.get_texture())
	mat.set_shader_parameter("tint", Color(0.45, 1.0, 0.55))
	mat.set_shader_parameter("strength", 1.6)
	mat.set_shader_parameter("jitter", 0.0)
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Floats just inside the window frames so the centre pillar doesn't cut it.
	quad.transform = Transform3D(basis, centre + n * 0.2)
	add_child(quad)


## Where the panel camera sits and looks (used by the pilot seat).
## (The panel moves up with the flight deck: ship/kestrel_exterior.gd.)
func view_eye() -> Vector3:
	return to_global(_local(Vector3(3.62, 1.3, -11.55)))


func view_target() -> Vector3:
	return to_global(_local(CockpitFitout.top_centre() + Vector3(0, 0.0, -0.02)))


# ---------- state ----------

func _is_on(i: int) -> bool:
	return Game.state().has_flag("switch_%d" % i)


func _all_on() -> bool:
	for i in SWITCHES.size():
		if not _is_on(i):
			return false
	return true


func _update_gauge() -> void:
	if Game.state().power_restored:
		_gauge.text = "REACTOR 41%  //  REQ 40%"
		_gauge.modulate = Color(0.45, 1.0, 0.55)
	else:
		_gauge.text = "REACTOR 12%  //  REQ 40%"
		_gauge.modulate = Color(1.0, 0.45, 0.25)


## Ship space (cockpit_fitout.gd) -> this node's frame: the panel moves
## forward with the cockpit (kestrel_exterior.gd), the fitout is built
## where the cockpit ends up.
func _local(p: Vector3) -> Vector3:
	return p - Vector3(0, 0, KestrelExterior.COCKPIT_SHIFT)


func _lever_xf(i: int, t: float) -> Transform3D:
	var xf := CockpitFitout.lever_transform(i, t)
	xf.origin = _local(xf.origin)
	return xf


## Slide lever i to t (-1 back, toward the seats = off; 1 forward = on).
func _slide(i: int, t: float, secs: float) -> void:
	var to := _lever_xf(i, t).origin
	if secs <= 0.0:
		_levers[i].position = to
	else:
		create_tween().tween_property(_levers[i], "position", to, secs)


func _set_lever(i: int, down: bool, animate := true) -> void:
	_slide(i, 1.0 if down else -1.0, 0.16 if animate else 0.0)
	_lamps[i].emission = Color(0.3, 1.0, 0.4) if down else Color.BLACK
	_lamps[i].emission_energy_multiplier = 2.0


func _play(path: String, pitch := 1.0) -> void:
	_sfx.stream = load(path)
	_sfx.pitch_scale = pitch
	_sfx.play()


func _hud() -> Node:
	return get_tree().get_first_node_in_group("hud")


# ---------- seat ----------

## Where console lever i is (world), for the pilot seat's look-at checks:
## the console model's own levers (0 the throttle's grip, which moves; 1
## and 2 the systems levers' heads), else the hidden switch levers.
func lever_point(i: int) -> Vector3:
	if i == 0:
		var t := throttle()
		if t:
			return (t.get_node("Grip") as Node3D).global_position
	else:
		var heads := get_tree().get_nodes_in_group("system_lever")
		if heads.size() >= i:
			return (heads[i - 1] as Node3D).global_position
	return _levers[i].global_position


## The console's throttle pivot (ship/cockpit_fitout.gd): rotation.x from
## CockpitFitout.THROTTLE_REST (back) to THROTTLE_FULL (pushed up).
func throttle() -> Node3D:
	return get_tree().get_first_node_in_group("throttle_lever") as Node3D


func systems_on() -> bool:
	return _all_on()


## Everything on at once: the three switches latch and the HUD boots.
func power_up() -> void:
	var gs := Game.state()
	for i in SWITCHES.size():
		if not _is_on(i):
			gs.set_flag("switch_%d" % i)
			_set_lever(i, true)
			_play("res://audio/sfx/power_on.ogg", 1.1 + i * 0.15)
			await get_tree().create_timer(0.35).timeout
	await get_tree().create_timer(0.3).timeout
	view.boot()
