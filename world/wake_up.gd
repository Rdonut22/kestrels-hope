extends Node

## The crash site's side of the landing (crash_site.tscn's WakeUp node).
##
## Always: adds world/crash_story.gd (Meki, backup lighting, the bookcase
## and Hale's note), which only acts on a game that landed in the new
## opening.
##
## Straight after the landing (interactables/pilot_seat.gd sets the flags):
##   "crash_cinematic"  far, wide shot of the forest: a tiny speck of a
##                      ship falls out of the sky trailing smoke, and hits.
##   "wake_after_crash" black and ringing ears; Gana comes to from a
##                      concussion in the pilot seat at dusk, Meki dark on
##                      the floor beside him; then he gets up. A storm is
##                      raging (world/storm/storm.gd) until sunrise.
## Starting the crash site any other way (e.g. a save) skips both.

const FLAG := "wake_after_crash"
const CINEMATIC := "crash_cinematic"
const FALL_HOUR := 15.5
const WAKE_HOUR := 18.0
## The fall, in crash-site coordinates: seen from the meadow out toward the
## Gusts (the camera of tools/gusts_site_shots.gd "into_gusts"), the ship
## crosses the sky far off and goes down behind the hills.
const FALL_FROM := Vector3(260.0, 420.0, 1250.0)
const FALL_MID := Vector3(20.0, 230.0, 980.0)
const FALL_TO := Vector3(-240.0, 10.0, 780.0)
const FALL_SECS := 7.5
const WIDE_EYE := Vector3(0.0, 4.0, 70.0)
const WIDE_LOOK := Vector3(-30.0, 60.0, 260.0)
## Gana in the crashed pilot seat (ship frame; the seat is at 3.3, -11.8).
const SEAT_EYE := Vector3(3.3, 1.15, -11.75)
const SEAT_LOOK := Vector3(3.5, 1.0, -13.4)
const SLUMP_LOOK := Vector3(3.7, 0.35, -12.5)
## Up out of the seat, behind the chairs: Meki is on the floor right there.
const STAND_AT := Vector3(4.25, 1.0, -10.2)

var _story: Node


func _ready() -> void:
	_story = Node.new()
	_story.name = "CrashStory"
	_story.set_script(load("res://world/crash_story.gd"))
	add_child(_story)
	# The storm Gana wakes up to (world/storm/storm.gd): it rains from the
	# wake-up until the sun comes up, and only acts once flag "storm" is set.
	var storm := Storm.new()
	storm.name = "Storm"
	add_child(storm)
	_add_cabin_air.call_deferred()
	var gs := Game.state()
	if not gs.has_flag(FLAG):
		return
	gs.set_flag(Storm.STORM_FLAG)
	gs.flags.erase(FLAG)
	var cine: bool = gs.has_flag(CINEMATIC)
	gs.flags.erase(CINEMATIC)
	_run.call_deferred(cine)


func _run(cine: bool) -> void:
	var scene := get_tree().current_scene
	var player := scene.get_node("Player") as Node3D
	var hud: Node = get_tree().get_first_node_in_group("hud")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	hud.visible = false
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	layer.add_child(black)
	if cine:
		await _fall(black)
	await _wake(black)
	layer.queue_free()
	hud.visible = true
	player.process_mode = Node.PROCESS_MODE_INHERIT
	# Concussed and frozen: slumped, unsteady and breathing hard at first
	# (character/cold/cold_body.gd), easing off over a minute and a half.
	var body := get_tree().get_first_node_in_group("cold_body")
	if body:
		body.call("daze", 90.0)


## The wreck's cabin air (world/temperature/temperature_zone.gd): out of
## the wind, a few degrees above the air outside, and unheated until Meki's
## repair brings the backup power on ("meki_repaired"); then it warms up
## over a few minutes. The box is the hull (as world/outdoor_music.gd).
func _add_cabin_air() -> void:
	var ship := get_tree().current_scene.get_node_or_null("Ship") as Node3D
	if ship == null:
		return
	var zone := TemperatureZone.new()
	zone.name = "CabinAir"
	zone.size = Storm.SHIP_MAX - Storm.SHIP_MIN
	zone.center = (Storm.SHIP_MAX + Storm.SHIP_MIN) * 0.5
	zone.offset_from_outside = 4.0
	zone.wind_through = 0.05
	zone.heated_flag = "meki_repaired"
	zone.heated_celsius = 19.5
	zone.warm_up_seconds = 240.0
	ship.add_child(zone)


func _clock() -> Node:
	return get_tree().get_first_node_in_group("day_night")


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


func _sound(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	p.volume_db = db
	add_child(p)
	return p


# ---------- the fall ----------

func _fall(black: ColorRect) -> void:
	var scene := get_tree().current_scene
	var clock := _clock()
	if clock:
		clock.call("set_hour", FALL_HOUR)
	var wreck := scene.get_node_or_null("Ship") as Node3D
	if wreck:
		wreck.visible = false
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 6000.0
	scene.add_child(cam)
	cam.global_position = WIDE_EYE
	cam.look_at(WIDE_LOOK, Vector3.UP)
	cam.make_current()
	# The ship: a dark sliver with a burning nose, far too small to make out.
	var speck := Node3D.new()
	scene.add_child(speck)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(5.0, 2.5, 16.0)
	body.mesh = bm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.11, 0.1)
	dark.disable_fog = true
	body.material_override = dark
	speck.add_child(body)
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.55, 0.2)
	fire.light_energy = 6.0
	fire.omni_range = 40.0
	fire.position = Vector3(0, 0, -12)
	speck.add_child(fire)
	var glow := MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 6.0
	gm.height = 12.0
	glow.mesh = gm
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(1.0, 0.75, 0.4)
	hot.disable_fog = true
	glow.material_override = hot
	glow.position = Vector3(0, 0, -11)
	speck.add_child(glow)
	var smoke := _smoke_trail()
	scene.add_child(smoke)
	var roar := _sound("res://audio/sfx/engine_rumble.ogg", -24.0)
	if roar.stream is AudioStreamOggVorbis:
		(roar.stream as AudioStreamOggVorbis).loop = true
	roar.pitch_scale = 0.6
	roar.play()
	var tw := create_tween()
	tw.tween_property(black, "color:a", 0.0, 1.2)
	var t := 0.0
	while t < FALL_SECS:
		var k := t / FALL_SECS
		var p := _fall_point(k)
		var ahead := _fall_point(minf(1.0, k + 0.01))
		speck.global_position = p
		if ahead.distance_to(p) > 0.01:
			speck.look_at(ahead, Vector3.UP)
		smoke.global_position = p
		roar.volume_db = lerpf(-24.0, -10.0, k)
		await get_tree().process_frame
		t += get_process_delta_time()
	# Impact: a flash and a burst of dirt behind the trees, then black.
	speck.visible = false
	smoke.emitting = false
	roar.stop()
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.7, 0.35)
	flash.light_energy = 16.0
	flash.omni_range = 120.0
	scene.add_child(flash)
	flash.global_position = FALL_TO + Vector3(0, 30, 0)
	var dust := _dust_burst()
	scene.add_child(dust)
	dust.global_position = FALL_TO + Vector3(0, 10, 0)
	dust.emitting = true
	var boom := _sound("res://audio/sfx/crash_impact.ogg", -2.0)
	boom.play()
	var f := create_tween()
	f.tween_property(flash, "light_energy", 0.0, 1.4)
	await _wait(1.6)
	var out := create_tween()
	out.tween_property(black, "color:a", 1.0, 1.2)
	await out.finished
	await _wait(1.5)
	for n: Node in [speck, smoke, flash, dust, cam]:
		n.queue_free()
	if wreck:
		wreck.visible = true


## Along a curve from high in the sky down behind the hills.
func _fall_point(k: float) -> Vector3:
	var a := FALL_FROM.lerp(FALL_MID, k)
	var b := FALL_MID.lerp(FALL_TO, k)
	return a.lerp(b, k)


func _smoke_trail() -> CPUParticles3D:
	var s := CPUParticles3D.new()
	s.amount = 160
	s.lifetime = 5.0
	s.local_coords = false
	s.direction = Vector3.UP
	s.spread = 20.0
	s.initial_velocity_min = 0.5
	s.initial_velocity_max = 2.0
	s.gravity = Vector3(0, 0.6, 0)
	s.scale_amount_min = 12.0
	s.scale_amount_max = 24.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.6))
	s.scale_amount_curve = curve
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 6
	puff.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	puff.material = m
	s.mesh = puff
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.18, 0.16, 0.15, 0.9))
	ramp.set_color(1, Color(0.42, 0.42, 0.44, 0.0))
	s.color_ramp = ramp
	s.emitting = true
	return s


func _dust_burst() -> CPUParticles3D:
	var d := CPUParticles3D.new()
	d.amount = 60
	d.lifetime = 3.0
	d.one_shot = true
	d.explosiveness = 0.9
	d.local_coords = false
	d.direction = Vector3.UP
	d.spread = 50.0
	d.initial_velocity_min = 20.0
	d.initial_velocity_max = 50.0
	d.gravity = Vector3(0, -6, 0)
	d.scale_amount_min = 14.0
	d.scale_amount_max = 28.0
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 6
	puff.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.26, 0.22, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	puff.material = m
	d.mesh = puff
	d.amount = 90
	d.lifetime = 4.0
	return d


# ---------- coming to in the pilot seat ----------

func _wake(black: ColorRect) -> void:
	var scene := get_tree().current_scene
	var player := scene.get_node("Player") as Node3D
	var hud: Node = get_tree().get_first_node_in_group("hud")
	var ship := scene.get_node("Ship/ShipInterior") as Node3D
	var clock := _clock()
	if clock:
		clock.call("set_hour", WAKE_HOUR)
	# Screen effects over everything.
	var fx := ColorRect.new()
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://ui/screen_fx.gdshader")
	mat.set_shader_parameter("dark", 1.0)
	mat.set_shader_parameter("blur", 4.5)
	mat.set_shader_parameter("vignette", 0.9)
	fx.material = mat
	black.get_parent().add_child(fx)
	var ring := AudioStreamPlayer.new()
	ring.set_script(load("res://ui/ear_ring.gd"))
	add_child(ring)
	ring.set("level", 1.0)
	# Slumped in the seat, head down toward the console.
	var cam := Camera3D.new()
	cam.fov = 70
	cam.near = 0.05
	scene.add_child(cam)
	var eye := ship.to_global(SEAT_EYE)
	var meki_at: Vector3 = _story.call("meki_floor")
	if meki_at == Vector3.ZERO:
		meki_at = ship.to_global(Vector3(3.75, 0.16, -10.95))
	var low := eye + Vector3(0, -0.2, 0)
	var slump := Transform3D(Basis.looking_at(ship.to_global(SLUMP_LOOK) - low, Vector3.UP), low)
	slump = slump.rotated_local(Vector3.BACK, deg_to_rad(-24.0))
	var up := Transform3D(Basis.looking_at(ship.to_global(SEAT_LOOK) - eye, Vector3.UP), eye)
	cam.global_transform = slump
	cam.make_current()
	black.color.a = 0.0
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_method(func(v: float) -> void:
		mat.set_shader_parameter("dark", 1.0 - v)
		ring.set("level", 1.0 - v * 0.6), 0.0, 1.0, 2.6)
	await tw.finished
	hud.visible = true
	await hud.think(["...Ugh."])
	for k in 2:
		var b := create_tween()
		b.tween_method(func(v: float) -> void: mat.set_shader_parameter("dark", v), 0.0, 0.85, 0.12)
		b.tween_method(func(v: float) -> void: mat.set_shader_parameter("dark", v), 0.85, 0.0, 0.3)
		await b.finished
		await _wait(0.5)
	await hud.think(["Meki?"])
	# Head up: out through the canopy, the forest at dusk.
	var rise := create_tween().set_parallel()
	rise.tween_method(func(v: float) -> void:
		cam.global_transform = slump.interpolate_with(up, smoothstep(0.0, 1.0, v))
		mat.set_shader_parameter("blur", lerpf(4.5, 0.6, v))
		mat.set_shader_parameter("vignette", lerpf(0.9, 0.35, v))
		ring.set("level", lerpf(0.4, 0.1, v)), 0.0, 1.0, 3.8)
	await rise.finished
	await _wait(1.5)
	# Up out of the seat, behind the chairs, facing Meki.
	var out := create_tween()
	out.tween_property(black, "color:a", 1.0, 0.6)
	await out.finished
	player.global_position = ship.to_global(STAND_AT)
	if player.has_method("_jumped"):
		player.call("_jumped")
	var face := meki_at - player.global_position
	var yaw := atan2(-face.x, -face.z)
	(player.get("pivot") as Node3D).rotation = Vector3(-0.35, yaw, 0)
	(player.get("mesh") as Node3D).rotation.y = yaw
	(player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D).make_current()
	cam.queue_free()
	var back := create_tween()
	back.tween_property(black, "color:a", 0.0, 0.8)
	back.parallel().tween_method(func(v: float) -> void:
		mat.set_shader_parameter("blur", lerpf(0.6, 0.0, v))
		mat.set_shader_parameter("vignette", lerpf(0.35, 0.0, v))
		ring.set("level", lerpf(0.1, 0.0, v)), 0.0, 1.0, 1.6)
	await back.finished
	fx.queue_free()
	ring.queue_free()
