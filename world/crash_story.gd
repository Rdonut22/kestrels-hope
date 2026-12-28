extends Node

## The crashed ship right after the landing (crash_site.tscn), for the new
## act one opening. Added at runtime by world/wake_up.gd, so the generated
## scenes stay untouched. Only for a game that landed this way (flag
## "meki_down", set by interactables/pilot_seat.gd); older saves are left as
## they were.
##
## - Meki: dark on the cockpit floor ("meki_down") -> carried to the
##   engineering workbench ("meki_on_bench") -> repaired there
##   (interactables/meki_repair, Meki.wake_up) -> awake ("meki_repaired").
## - Until he's repaired the ship runs on red backup lighting: the normal
##   lights go out, the emergency lights pulse, wires hang sparking and
##   fluids leak.
## - In the lounge the bookcase lies tipped over, and Hale's note is on the
##   floor in front of it. Once it's been read the bookcase can be stood
##   back up (so its books can be read again).
##
## Positions are in the ship's frame (ShipInterior: forward -Z, floor y 0).

const MEKI_FLOOR := Vector3(3.75, 0.16, -10.95)
## On the repair bench's work mat, resting on his side (workbench.gd MAT).
const MEKI_BENCH := Vector3(-5.454, 1.125, 1.023)
## Hanging wires: [top, length]. The end sparks now and then.
const WIRES := [[Vector3(4.55, 2.62, -9.2), 1.05], [Vector3(0.45, 2.78, -2.6), 0.9], [Vector3(-3.7, 2.7, 0.2), 0.8]]
## Leaks: [puddle centre, radius, colour]. A drip falls into each.
const LEAKS := [[Vector3(3.7, 0.065, -9.0), 0.45, Color(0.08, 0.12, 0.07)],
	[Vector3(0.6, 0.065, -2.2), 0.6, Color(0.05, 0.05, 0.06)],
	[Vector3(-3.9, 0.065, 0.6), 0.5, Color(0.1, 0.07, 0.04)]]
## The bookcase (CSG, against the lounge wall at x 2.4, z 3.55..4.85,
## facing +X): it pivots on its front bottom edge.
const SHELF_PIVOT := Vector3(2.78, 0.0, 4.2)
const SHELF_TIP := -1.36   # radians about Z: falls forward onto the floor
const LETTER_AT := Vector3(4.2, 0.07, 2.85)

var _ship: Node3D
var _meki: Node3D
var _lights := {}   # Light3D -> [energy, colour]
## The ceiling lights on backup power (until Meki's repaired).
const BACKUP_AMBER := Color(1.0, 0.42, 0.08)
const BACKUP_ENERGY := 0.22
## The ceiling lights once the heater's panel is fixed: a little brighter
## and warmer-white than on backup.
const RESTORED_AMBER := Color(1.0, 0.56, 0.24)
const RESTORED_ENERGY := 0.42
## "backup", "off" (the heater panel's lever pulled down) or "restored".
var power_mode := "backup"
var _stuttering := false
var _emergency: Array[Light3D] = []
var _red: Array[OmniLight3D] = []
var _damage: Node3D
var _shelf_pivot: Node3D
var _shelf_use: Node
var _right_hook: Node3D
## The emergency lights' flickers: seconds to the next, and the one going on.
var _flicker_wait := 3.0
var _flicker_left := 0.0
var _flicker_snd: AudioStreamPlayer3D

## A failing light flickering: a real recording, if it's been added (see
## audio/README.md); without it the lights flicker silently.
const FLICKER_SOUND := "res://audio/wreck/light_flicker.wav"


func _enter_tree() -> void:
	add_to_group("crash_story")


func _ready() -> void:
	_setup.call_deferred()


func _setup() -> void:
	_ship = get_tree().current_scene.get_node_or_null("Ship/ShipInterior") as Node3D
	var gs := Game.state()
	if _ship == null or not gs.has_flag("meki_down"):
		return
	_setup_meki()
	# The ship stays on its backup cell until Gana fixes the heater's panel
	# (interactables/heater/): then the lights come up a little.
	_backup_lighting(true)
	if gs.has_flag("heater_fixed"):
		set_power_mode("restored")
	if not gs.has_flag("meki_repaired"):
		_add_damage()
	gs.flag_set.connect(_on_flag)
	if not gs.has_flag("bookcase_righted"):
		_tip_bookcase()
	_add_letter()
	_add_heater()


func _on_flag(flag: String) -> void:
	if flag == "meki_repaired":
		# Meki's awake (the ship stays on backup power: the heater comes next).
		if _damage:
			_damage.queue_free()


# ---------- Meki ----------

func _setup_meki() -> void:
	var gs := Game.state()
	_meki = CharacterBody3D.new()
	_meki.name = "Meki"
	_meki.set_script(load("res://characters/meki/meki.gd"))
	get_tree().current_scene.add_child(_meki)
	if gs.meki_online:
		# Repaired: floating about near Gana.
		var player := get_tree().current_scene.get_node_or_null("Player") as Node3D
		if player:
			_meki.global_position = player.global_position + Vector3(0.6, 0.8, 0.0)
		return
	if gs.has_flag("meki_on_bench"):
		_meki.global_position = _ship.to_global(MEKI_BENCH)
		return
	_meki.global_position = _ship.to_global(MEKI_FLOOR)
	_meki.call("knock_out")
	var carry := Node3D.new()
	carry.set_script(load("res://interactables/meki_carry.gd"))
	carry.set("interact_range", 1.6)
	_meki.add_child(carry)
	carry.connect("carried", func() -> void:
		Game.state().set_flag("meki_on_bench")
		_meki.global_position = _ship.to_global(MEKI_BENCH)
		# Slumped on the bench, as the repair expects.
		var model: Node3D = _meki.get("_model")
		model.rotation = Vector3(0.35, 0.4, 0.75)
		carry.remove_from_group("interactables")
		carry.set_process(false)
		get_tree().create_timer(3.0).timeout.connect(carry.queue_free))


## Where Meki lies (the wake-up looks at him).
func meki_floor() -> Vector3:
	return _ship.to_global(MEKI_FLOOR) if _ship else Vector3.ZERO


# ---------- red backup lighting ----------

func _backup_lighting(on: bool) -> void:
	if on:
		for l: Light3D in _ship.find_children("*", "Light3D", true, false):
			if l.name.begins_with("Emergency"):
				_emergency.append(l)
				l.light_energy = 1.1
				continue
			_lights[l] = [l.light_energy, l.light_color]
			l.light_energy = 0.0
			# Ceiling lights stay on, on backup power: a low amber glow from
			# each bulb (its fixture follows it, ship/ceiling_light.gd).
			if l.get_node_or_null("Fixture") is CeilingLight:
				l.light_energy = BACKUP_ENERGY
				l.light_color = BACKUP_AMBER
				# The flickering one (ship/flicker_light.gd) flickers as dim.
				if l.get("base_energy") != null:
					l.set_meta("base_energy", l.get("base_energy"))
					l.set("base_energy", BACKUP_ENERGY)
		# (No extra red lights: the light comes only from fittings you can
		# see, here the emergency lamps and the ceiling lights.)
		return
	for l: Light3D in _lights:
		if is_instance_valid(l):
			l.light_energy = _lights[l][0]
			l.light_color = _lights[l][1]
			if l.has_meta("base_energy"):
				l.set("base_energy", l.get_meta("base_energy"))
				l.remove_meta("base_energy")
	_lights.clear()
	for l in _emergency:
		if is_instance_valid(l):
			l.light_energy = 0.7
	_emergency.clear()
	for r in _red:
		r.queue_free()
	_red.clear()


## The ship's lights for a power state: "backup" (amber ceiling lights,
## pulsing emergency lamps), "off" (everything dark: the heater panel's
## lever is down) or "restored" (the heater's fixed: brighter, steady).
func set_power_mode(mode: String) -> void:
	power_mode = mode
	_light_for(mode)


func _light_for(mode: String) -> void:
	for l: Light3D in _lights:
		if not is_instance_valid(l):
			continue
		var ceiling := l.get_node_or_null("Fixture") is CeilingLight
		var e := 0.0
		if ceiling and mode == "backup":
			e = BACKUP_ENERGY
			l.light_color = BACKUP_AMBER
		elif ceiling and mode == "restored":
			e = RESTORED_ENERGY
			l.light_color = RESTORED_AMBER
		l.light_energy = e
		if l.has_meta("base_energy"):
			l.set("base_energy", e)
	for l in _emergency:
		if is_instance_valid(l):
			l.light_energy = 0.0 if mode == "off" else (0.35 if mode == "restored" else 1.1)


## The lights stuttering (a bad load on the circuit), then back as they
## were. It stops as soon as the power is switched (the lever).
func stutter(seconds := 1.2) -> void:
	var mode := power_mode
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	_stuttering = true
	while Time.get_ticks_msec() < end and power_mode == mode:
		_light_for("off")
		await get_tree().create_timer(randf_range(0.03, 0.09)).timeout
		if power_mode != mode:
			_stuttering = false
			return
		_light_for(mode)
		await get_tree().create_timer(randf_range(0.05, 0.25)).timeout
	_stuttering = false
	_light_for(power_mode)


func _process(delta: float) -> void:
	if _stuttering or power_mode != "backup" or (_emergency.is_empty() and _red.is_empty()):
		return
	# A slow pulse, and now and then a flicker at irregular times, with its
	# sound from the light nearest Gana.
	var t := Time.get_ticks_msec() * 0.001
	var k := 0.75 + 0.25 * sin(t * 1.6)
	_flicker_wait -= delta
	if _flicker_wait <= 0.0:
		_flicker_wait = randf_range(5.0, 16.0)
		_flicker_left = randf_range(0.25, 0.9)
		_flicker_sound()
	if _flicker_left > 0.0:
		_flicker_left -= delta
		# Chopping on and off, fast and uneven.
		k *= 0.15 if fmod(t * 23.0, 1.0) < 0.45 else 0.8
	for l in _emergency:
		l.light_energy = 1.1 * k
	for r in _red:
		r.light_energy = 0.8 * k


func _flicker_sound() -> void:
	if not ResourceLoader.exists(FLICKER_SOUND):
		return
	var player := get_tree().current_scene.get_node_or_null("Player") as Node3D
	if player == null:
		return
	var nearest: Node3D = null
	for l in _emergency + _red:
		if nearest == null or l.global_position.distance_to(player.global_position) < nearest.global_position.distance_to(player.global_position):
			nearest = l
	if nearest == null:
		return
	if _flicker_snd == null:
		_flicker_snd = AudioStreamPlayer3D.new()
		_flicker_snd.stream = load(FLICKER_SOUND)
		_flicker_snd.unit_size = 3.0
		_flicker_snd.volume_db = -14.0
		_flicker_snd.bus = AudioHub.BUS_AMBIENCE
		_ship.add_child(_flicker_snd)
	_flicker_snd.global_position = nearest.global_position
	_flicker_snd.pitch_scale = randf_range(0.92, 1.08)
	_flicker_snd.play()


# ---------- wires and leaks ----------

func _add_damage() -> void:
	_damage = Node3D.new()
	_damage.name = "CrashDamage"
	_ship.add_child(_damage)
	var cable := StandardMaterial3D.new()
	cable.albedo_color = Color(0.05, 0.05, 0.05)
	cable.roughness = 0.6
	var copper := StandardMaterial3D.new()
	copper.albedo_color = Color(0.7, 0.4, 0.2)
	copper.metallic = 0.9
	copper.roughness = 0.35
	var colours := [Color(0.6, 0.1, 0.08), Color(0.75, 0.6, 0.1), Color(0.1, 0.25, 0.6)]
	for w in WIRES:
		var top: Vector3 = w[0]
		var length: float = w[1]
		for i in 3:
			var m := cable.duplicate() as StandardMaterial3D
			m.albedo_color = colours[i] * 0.6
			var off := Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * 0.025
			var len_i := length * (0.85 + 0.1 * i)
			var tube := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.011
			cm.bottom_radius = 0.011
			cm.height = len_i
			cm.radial_segments = 5
			cm.rings = 1
			tube.mesh = cm
			tube.material_override = m
			tube.position = top + off + Vector3(0, -len_i / 2.0, 0)
			tube.rotation = Vector3(0.12 * (i - 1), 0, 0.1 * (1 - i))
			_damage.add_child(tube)
			var tip := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = 0.006
			tm.bottom_radius = 0.004
			tm.height = 0.04
			tm.radial_segments = 4
			tip.mesh = tm
			tip.material_override = copper
			tip.position = tube.position + tube.basis * Vector3(0, -len_i / 2.0 - 0.02, 0)
			_damage.add_child(tip)
		_add_sparks(top + Vector3(0, -length, 0))
	for l in LEAKS:
		_add_leak(l[0], l[1], l[2])


func _add_sparks(at: Vector3) -> void:
	var sparks := CPUParticles3D.new()
	sparks.amount = 14
	sparks.lifetime = 0.5
	sparks.explosiveness = 0.95
	sparks.direction = Vector3.DOWN
	sparks.spread = 60.0
	sparks.initial_velocity_min = 0.6
	sparks.initial_velocity_max = 1.6
	sparks.gravity = Vector3(0, -6, 0)
	sparks.scale_amount_min = 0.008
	sparks.scale_amount_max = 0.016
	var dot := SphereMesh.new()
	dot.radius = 0.5
	dot.height = 1.0
	dot.radial_segments = 4
	dot.rings = 2
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(1.0, 0.8, 0.4)
	dot.material = hot
	sparks.mesh = dot
	sparks.position = at
	sparks.emitting = false
	_damage.add_child(sparks)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.7, 0.85, 1.0)
	flash.omni_range = 1.8
	flash.light_energy = 0.0
	flash.position = at
	_damage.add_child(flash)
	var snd := AudioStreamPlayer3D.new()
	snd.stream = load("res://audio/sfx/spark.ogg")
	snd.unit_size = 2.0
	snd.volume_db = -10.0
	snd.position = at
	_damage.add_child(snd)
	_spark_loop(sparks, flash, snd)


func _spark_loop(sparks: CPUParticles3D, flash: OmniLight3D, snd: AudioStreamPlayer3D) -> void:
	while is_instance_valid(sparks):
		await get_tree().create_timer(randf_range(3.0, 10.0)).timeout
		if not is_instance_valid(sparks):
			return
		sparks.restart()
		sparks.emitting = true
		snd.pitch_scale = randf_range(0.9, 1.2)
		snd.play()
		for k in 4:
			if not is_instance_valid(flash):
				return
			flash.light_energy = randf_range(0.8, 2.2)
			await get_tree().create_timer(0.05).timeout
		if is_instance_valid(flash):
			flash.light_energy = 0.0


func _add_leak(at: Vector3, radius: float, colour: Color) -> void:
	var puddle := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = radius
	pm.bottom_radius = radius
	pm.height = 0.004
	pm.radial_segments = 10
	pm.rings = 1
	puddle.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.metallic = 0.3
	m.roughness = 0.05
	puddle.material_override = m
	puddle.position = at
	puddle.scale = Vector3(1.0, 1.0, 0.65)
	puddle.rotation.y = at.x * 1.7
	puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_damage.add_child(puddle)
	var drip := CPUParticles3D.new()
	drip.amount = 3
	drip.lifetime = 0.9
	drip.direction = Vector3.DOWN
	drip.spread = 0.0
	drip.initial_velocity_min = 0.0
	drip.initial_velocity_max = 0.0
	drip.gravity = Vector3(0, -4.0, 0)
	drip.scale_amount_min = 0.012
	drip.scale_amount_max = 0.016
	var dm := SphereMesh.new()
	dm.radius = 0.5
	dm.height = 1.0
	dm.radial_segments = 4
	dm.rings = 2
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = colour.lightened(0.2)
	dmat.roughness = 0.05
	dm.material = dmat
	drip.mesh = dm
	drip.position = at + Vector3(0.05, 1.7, 0.0)
	_damage.add_child(drip)


# ---------- the bookcase and Hale's note ----------

func _tip_bookcase() -> void:
	var shelf := _ship.get_node_or_null("Bookshelf") as Node3D
	if not shelf:
		return
	_shelf_pivot = Node3D.new()
	_shelf_pivot.name = "BookshelfTipped"
	_ship.add_child(_shelf_pivot)
	_shelf_pivot.position = SHELF_PIVOT
	shelf.reparent(_shelf_pivot, true)
	# Its books go down with it.
	for n in ["ShelfBooks", "Book_time_machine", "Book_secret_garden"]:
		var b := _ship.get_node_or_null(n) as Node3D
		if b:
			b.reparent(_shelf_pivot, true)
	_shelf_pivot.rotation.z = SHELF_TIP
	# Its books can't be read lying on its face.
	_shelf_use = _ship.get_node_or_null("BookshelfUse")
	if _shelf_use:
		_shelf_use.remove_from_group("interactables")
		_shelf_use.set_process(false)
	if Game.state().has_flag("read_hale_letter"):
		_add_right_hook()
	else:
		Game.state().flag_set.connect(func(f: String) -> void:
			if f == "read_hale_letter" and not _right_hook:
				_add_right_hook())


func _add_right_hook() -> void:
	_right_hook = Node3D.new()
	_right_hook.set_script(load("res://interactables/cockpit_hook.gd"))
	_right_hook.name = "StandBookcaseUp"
	_right_hook.set("hook_id", "bookcase")
	_right_hook.set("prompt", "Stand the bookcase back up")
	_right_hook.set("interact_range", 1.6)
	_right_hook.position = SHELF_PIVOT + Vector3(0.9, 0.5, 0.0)
	_ship.add_child(_right_hook)
	_right_hook.set("enabled", true)
	_right_hook.connect("used", func(_id: String, _p: Node) -> void: _right_bookcase())


func _right_bookcase() -> void:
	_right_hook.queue_free()
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(_shelf_pivot, "rotation:z", 0.0, 1.2)
	await tw.finished
	Game.state().set_flag("bookcase_righted")
	if _shelf_use:
		_shelf_use.add_to_group("interactables")
		_shelf_use.set_process(true)


func _add_letter() -> void:
	var letter := Node3D.new()
	letter.name = "HaleLetter"
	letter.set_script(load("res://interactables/hale_letter.gd"))
	letter.set("interact_range", 1.5)
	_ship.add_child(letter)
	letter.position = LETTER_AT
	letter.rotation.y = 0.35
	# The note, handwritten in Hale's notebook lying open on the floor
	# (ship/hale_notebook.gd, the user's model).
	var book := HaleNotebook.new()
	book.name = "Notebook"
	# The notebook's underside on the floor (the node sits at the old
	# paper's height, a few millimetres up).
	book.position = Vector3(0, -0.005, 0)
	letter.add_child(book)


# ---------- the heater ----------

## The heater's electrical panel on the corridor face of engineering's wall,
## left of its doorway (seen from the corridor), and the heater itself on the
## same wall beside it, past the rib post (interactables/heater/).
## (Measured, December 2026: the corridor wall is clear between the doorway
## trim, z 2.64 at panel height, and a rib post at z 3.06; past the post
## it's bare from z 3.40 to 4.25 between 1.15 m and the exhaust duct at
## 1.86 m, where the heater goes, beside the panel.)
const HEATER_PANEL_AT := Vector3(-2.30, 1.47, 2.922)
const HEATER_UNIT_AT := Vector3(-2.30, 1.475, 3.80)

func _add_heater() -> void:
	var unit := Node3D.new()
	unit.name = "Heater"
	unit.set_script(load("res://interactables/heater/heater_unit.gd"))
	unit.position = HEATER_UNIT_AT
	unit.rotation.y = PI / 2        # facing into the corridor (+X), by the panel
	_ship.add_child(unit)
	var panel := Node3D.new()
	panel.name = "HeaterPanel"
	panel.set_script(load("res://interactables/heater/heater_panel.gd"))
	panel.position = HEATER_PANEL_AT
	panel.rotation.y = PI / 2        # facing into the corridor (+X)
	panel.set("heater", unit)
	_ship.add_child(panel)
	_add_ratchet()
	_add_coil.call_deferred()


## Gana's ratchet, hung by its eye on a peg in the bench pegboard's gap
## right of the round tool (the repair bench model's own pegboard: model
## x 0.235..0.314, y 0.26..0.45 is bare board, its face at model z -0.431).
const PEG_AT := Vector3(0.276, 0.43, -0.431)

func _add_ratchet() -> void:
	if Game.state().has_flag("ratchet_taken") or Game.state().has_item("ratchet"):
		return
	var bench := _ship.find_child("RepairBench", true, false)
	var bm: Node3D = bench.get_node_or_null("Model") if bench else null
	if bm == null:
		return
	var out := bm.global_basis.z.normalized()
	var up := bm.global_basis.y.normalized()
	var hole := bm.to_global(PEG_AT)
	# The peg: a bent steel wire out of the board, the ratchet hung on it.
	var wire := Hardware.metal("satin")
	var peg_pts := HeaterPanelModel._bezier(hole, hole + out * 0.03, hole + out * 0.05, hole + out * 0.052 + up * 0.012, 10)
	var peg := HeaterPanelModel._part(bench, "RatchetPeg", HeaterPanelModel._tube(peg_pts, 0.0024, 10), wire, Vector3.ZERO, Vector3.ZERO)
	peg.transform = bench.global_transform.affine_inverse()
	var pick := Node3D.new()
	pick.name = "RatchetPickup"
	pick.set_script(load("res://interactables/heater/pickup.gd"))
	pick.set("prompt", "Take the ratchet")
	pick.set("item", "ratchet")
	pick.set("taken_flag", "ratchet_taken")
	pick.set("interact_range", 2.2)
	bench.add_child(pick)
	var r := RatchetModel.new()
	pick.add_child(r)
	# Hanging from the peg's top through its eye: handle up, drive to the
	# board, the head swinging just clear of it.
	var z := out
	var y := -up
	var x := y.cross(z)
	var eye_top := hole + up * 0.0021 + out * 0.024
	var b := Basis(x, y, z)
	pick.global_transform = Transform3D(b, eye_top - b * RatchetModel.HOLE)


## The new heater coil: the user's copper coil, lying on the big junk
## pile out past the breach (JunkPile), on its side facing the wreck.
func _add_coil() -> void:
	if Game.state().has_flag("coil_taken") or Game.state().has_flag("heater_coil_in"):
		return
	var pile := get_tree().current_scene.get_node_or_null("JunkPile") as Node3D if get_tree().current_scene else null
	if pile == null:
		return
	for i in 4:
		await get_tree().physics_frame
	var to_ship := _ship.global_position - pile.global_position
	to_ship.y = 0.0
	var dir := to_ship.normalized()
	var space := pile.get_world_3d().direct_space_state
	var spot := pile.global_position + dir * 1.35
	var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 4.0, spot + Vector3.DOWN * 3.0)
	var hit := space.intersect_ray(q)
	var at: Vector3 = hit.position if hit else spot
	var nrm: Vector3 = hit.normal if hit else Vector3.UP
	var pick := Node3D.new()
	pick.name = "CoilPickup"
	pick.set_script(load("res://interactables/heater/pickup.gd"))
	pick.set("prompt", "Take the copper coil")
	pick.set("item", "coil")
	pick.set("taken_flag", "coil_taken")
	pick.set("interact_range", 2.0)
	pick.set("take_line", "A copper coil. Not a mark on it... that'll do for the heater.")
	get_tree().current_scene.add_child(pick)
	var coil: Node3D = (load(HeaterPanelModel.COIL) as PackedScene).instantiate()
	coil.scale = Vector3.ONE * 0.15
	pick.add_child(coil)
	# Lying on its side across the slope, settled a little into the junk.
	var side := dir.cross(nrm).normalized()
	var fwd := nrm.cross(side).normalized()
	var b := Basis(side, nrm, -fwd).orthonormalized()
	b = b * Basis(Vector3.UP, 0.4)
	pick.global_transform = Transform3D(b, at + nrm * 0.02)
