extends SceneTree

## Gana in the cold (character/cold/, world/temperature/), at the crash
## site in the storm. Headless, so it checks behaviour and geometry, not
## looks: how cold he gets where, breath only on the out-breath, shivers in
## bursts, each warming gesture's hands where they should be (bone lengths
## kept, feet planted), moving cutting a gesture short without slowing him,
## a flinch at thunder, and thawing out once the cabin's heated.

var fails := 0
## Bone positions as posed (Godot undoes modifiers after drawing, so they
## are read when the pose is applied: ColdPose.modification_processed).
var _posed := {}


func _initialize() -> void:
	change_scene_to_file("res://crash_site.tscn")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(c: bool, what: String) -> void:
	print(("PASS " if c else "FAIL ") + what)
	if not c:
		fails += 1


func _run() -> void:
	await _frames(30)
	var gs := Game.state()
	gs.flags.erase(Storm.OVER_FLAG)
	gs.flags.erase("meki_repaired")
	gs.set_flag(Storm.STORM_FLAG)
	var clock: Node = current_scene.get_node("DayNight")
	clock.set_hour(22.0)
	var player: CharacterBody3D = current_scene.get_node("Player")
	var ship: Node3D = current_scene.get_node("Ship")
	var body: ColdBody = get_first_node_in_group("cold_body") as ColdBody
	_check(body != null and body.pose != null and body.vapor != null, "Gana has a cold body (pose, breath vapor)")
	if body == null:
		quit(1)
		return
	_check(body._voice_streams.size() == 3, "his shiver sounds are loaded (%d)" % body._voice_streams.size())
	_check(ResourceLoader.exists("res://audio/wreck/light_flicker.wav"), "the lights' flicker sound is there")
	var temp := body.temp
	temp.chill_seconds = 2.0
	temp.warm_seconds = 3.0
	# Outside in the storm.
	var outside := ship.to_global(Vector3(14, 3, 0))
	player.global_position = outside
	await create_timer(7.0).timeout
	_check(temp.state() == BodyTemperature.State.FREEZING, "outside in the storm he's freezing (felt %.1f C, level %.2f)" % [temp.felt(), temp.level()])
	_check(temp.breath() > 0.6, "his breath shows (%.2f)" % temp.breath())
	# Breathing: vapor only while breathing out, not all the time.
	var out_frames := 0
	var all_frames := 0
	var p: CPUParticles3D = body.vapor.get_node("Vapor")
	var shiver_hi := 0.0
	var shiver_lo := 1.0
	var t := 0.0
	while t < 12.0:
		await process_frame
		t += 1.0 / 60.0
		all_frames += 1
		if p.emitting:
			out_frames += 1
		shiver_hi = maxf(shiver_hi, body.pose.shiver)
		shiver_lo = minf(shiver_lo, body.pose.shiver)
	var share := float(out_frames) / float(all_frames)
	_check(share > 0.15 and share < 0.75, "vapor only on the out-breath (%.0f%% of the time)" % (share * 100.0))
	_check(shiver_hi > 0.4 and shiver_hi - shiver_lo > 0.25, "shivering comes in bursts (%.2f..%.2f)" % [shiver_lo, shiver_hi])
	# The mouth: in front of his head, at head height.
	var head_h := body.vapor.global_position.y - (player.get("mesh") as Node3D).global_position.y
	_check(head_h > 1.35 and head_h < 1.7, "the breath leaves from his mouth (%.2f m up)" % head_h)

	# Each gesture, held (the cold body paused, the pose driven directly).
	body.set_process(false)
	var pose := body.pose
	var sk := pose.get_skeleton()
	pose.modification_processed.connect(func() -> void:
		for n in ["LeftHand", "RightHand", "LeftArm", "RightArm", "LeftForeArm", "Hips", "LeftFoot"]:
			_posed[n] = sk.get_bone_global_pose(sk.find_bone("mixamorig_" + n)).origin)
	var rest_upper := _len(sk, "LeftArm", "LeftForeArm", true)
	var rest_fore := _len(sk, "LeftForeArm", "LeftHand", true)
	pose.posture = 0.0
	pose.shiver = 0.0
	pose.gesture = ""
	pose.gesture_weight = 0.0
	pose.daze = 0.0
	pose.flinch = 0.0
	pose.chest = 0.0
	pose.moving = 0.0
	await _frames(5)
	var feet0 := _pos(sk, "LeftFoot")
	pose.posture = 1.0
	await _frames(5)
	var feet1 := _pos(sk, "LeftFoot")
	_check(feet0.distance_to(feet1) < 1.5, "hunched with soft knees, his feet stay planted (%.1f cm)" % feet0.distance_to(feet1))
	var hips := _pos(sk, "Hips")
	pose.posture = 0.0
	await _frames(5)
	_check(_pos(sk, "Hips").y > hips.y + 1.0, "...and his hips lower a little (%.1f cm)" % (_pos(sk, "Hips").y - hips.y))
	for g in ["rub_arms", "rub_hands", "blow_hands", "curl"]:
		pose.gesture = g
		pose.gesture_weight = 1.0
		pose.time = 0.0
		await _frames(4)
		var lh := _pos(sk, "LeftHand")
		var rh := _pos(sk, "RightHand")
		var ok := true
		var what := ""
		match g:
			"rub_arms", "curl":
				var ra := _pos(sk, "RightArm")
				var la := _pos(sk, "LeftArm")
				ok = lh.distance_to(ra + Vector3(-1, -12, 10)) < 6.0 and rh.distance_to(la + Vector3(1, -9, 12.5)) < 6.0
				what = "hands on the opposite upper arms (%.1f, %.1f cm off)" % [lh.distance_to(ra + Vector3(-1, -12, 10)), rh.distance_to(la + Vector3(1, -9, 12.5))]
			"rub_hands":
				ok = lh.distance_to(rh) < 9.0 and lh.z > 15.0
				what = "hands together in front of him (%.1f cm apart, %.0f cm out)" % [lh.distance_to(rh), lh.z]
			"blow_hands":
				var m := pose.mouth
				ok = lh.distance_to(rh) < 11.0 and (lh + rh).distance_to(m * 2.0) * 0.5 < 22.0 and lh.y < m.y
				what = "wrists just under his chin, hands rising to his mouth (%.1f cm from it)" % ((lh + rh) * 0.5).distance_to(m)
		_check(ok, g + ": " + what)
		var lu := _len(sk, "LeftArm", "LeftForeArm", false)
		var lf := _len(sk, "LeftForeArm", "LeftHand", false)
		_check(absf(lu - rest_upper) < 0.5 and absf(lf - rest_fore) < 0.5, g + ": arm bones keep their length")
	pose.gesture = ""
	pose.gesture_weight = 0.0
	body.set_process(true)

	# He does them on his own, standing still in the cold.
	body.idle_interval = Vector2(0.3, 0.6)
	var seen := {}
	t = 0.0
	while t < 30.0 and seen.size() < 2:
		await create_timer(0.2).timeout
		t += 0.2
		if body.pose.gesture != "" and body.pose.gesture_weight > 0.9:
			seen[body.pose.gesture] = true
	_check(seen.size() >= 2, "standing still, he does things to keep warm (%s)" % ", ".join(seen.keys()))
	# Moving cuts it short at once, and he moves as fast as ever.
	t = 0.0
	while body.pose.gesture == "" and t < 15.0:
		await create_timer(0.1).timeout
		t += 0.1
	var cold_walk := await _walk(player, body, true)
	_check(body.pose.posture > 0.6, "still hunched with the cold as he walks (%.2f)" % body.pose.posture)
	# Thunder.
	var storm: Storm = current_scene.find_child("Storm", true, false) as Storm
	storm.thunder.emit(1.0)
	await _frames(2)
	_check(body.pose.flinch > 0.5, "a crack of thunder makes him flinch")
	# Inside the wreck: less cold. Then the heating comes on and he thaws.
	player.global_position = ship.to_global(Vector3(0, 1.2, -3))
	await create_timer(4.0).timeout
	_check(temp.sheltered() and temp.state() == BodyTemperature.State.COLD, "inside the unheated wreck he's cold, not freezing (felt %.1f C)" % temp.felt())
	var zone: TemperatureZone = ship.get_node("CabinAir") as TemperatureZone
	zone.warm_up_seconds = 3.0
	gs.set_flag("meki_repaired")
	await create_timer(1.5).timeout
	_check(temp.level() > 0.15, "the warmth takes a while to reach him (%.2f)" % temp.level())
	await create_timer(9.0).timeout
	_check(temp.state() == BodyTemperature.State.COMFORTABLE, "with the heating on he warms right up (felt %.1f C)" % temp.felt())
	_check(temp.breath() < 0.05 and body.pose.shiver < 0.05, "no breath, no shivers")
	await create_timer(3.0).timeout
	_check(body.pose.posture < 0.1, "and his body relaxes (%.2f)" % body.pose.posture)
	player.global_position = outside
	gs.set_flag(Storm.OVER_FLAG)
	clock.set_hour(13.0)
	await create_timer(8.0).timeout
	var warm_walk := await _walk(player, body, false)
	_check(cold_walk > warm_walk * 0.95, "cold, he moves as fast as when he's warm (%.2f m vs %.2f m)" % [cold_walk, warm_walk])
	print("FAILS: %d" % fails)
	quit(1 if fails else 0)


## Walk forward for a second and a half; how far he got.
func _walk(player: CharacterBody3D, body: ColdBody, gesture_check: bool) -> float:
	var from := player.global_position
	Input.action_press("move_forward")
	await create_timer(0.4).timeout
	if gesture_check:
		_check(body.pose.gesture_weight < 0.05, "walking off stops what he's doing straight away")
	await create_timer(1.1).timeout
	Input.action_release("move_forward")
	var d := player.global_position - from
	d.y = 0.0
	await create_timer(0.5).timeout
	return d.length()


func _pos(_sk: Skeleton3D, bone: String) -> Vector3:
	return _posed.get(bone, Vector3.INF)


func _len(sk: Skeleton3D, a: String, b: String, rest: bool) -> float:
	var ia := sk.find_bone("mixamorig_" + a)
	var ib := sk.find_bone("mixamorig_" + b)
	if rest:
		return sk.get_bone_global_rest(ia).origin.distance_to(sk.get_bone_global_rest(ib).origin)
	return _pos(sk, a).distance_to(_pos(sk, b))
