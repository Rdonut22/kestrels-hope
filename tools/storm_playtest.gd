extends SceneTree

## The storm after the crash (world/storm/storm.gd): it comes in with the
## wake-up, rains all night (rain, windows, sound, Gana's breath), eases off
## before dawn and is over for good once the sun's up. Runs headless: what
## it checks is the logic, not how it looks.

var fails := 0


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
	gs.flags.erase(Storm.STORM_FLAG)
	gs.flags.erase(Storm.OVER_FLAG)
	var clock: Node = current_scene.get_node("DayNight")
	var storm: Storm = current_scene.find_child("Storm", true, false) as Storm
	_check(storm != null, "the crash site has a storm")
	if storm == null:
		quit(1)
		return
	clock.set_hour(18.0)
	await _frames(30)
	_check(storm.strength() == 0.0, "no storm without the wake-up (flag \"storm\")")
	_check(float(storm.glass_wet) == 0.0, "dry windows")
	# The wake-up sets the flag; the storm comes in over a few seconds.
	gs.set_flag(Storm.STORM_FLAG)
	await create_timer(7.5).timeout
	_check(storm.strength() > 0.95, "after the wake-up it's a full storm (%.2f)" % storm.strength())
	var rain := storm.get_node("Rain") as MeshInstance3D
	_check(rain.visible, "rain is falling")
	_check(float(storm.glass_wet) > 0.9, "the windows are streaming")
	var out := storm.get_node("RainOutside") as AudioStreamPlayer
	var inside := storm.get_node("RainInside") as AudioStreamPlayer
	_check(out.stream != null and inside.stream != null, "the thunderstorm recording is loaded (outside and muffled)")
	_check(out.playing and inside.playing, "the storm can be heard")
	_check(out.bus == &"Ambience" and inside.bus == &"Ambience", "on the Ambience bus")
	var clouds: Node = current_scene.find_child("SkyClouds", true, false)
	if clouds:
		_check(float(clouds.get("coverage")) > 0.95, "the sky's closed in (coverage %.2f)" % float(clouds.get("coverage")))
	var player: Node3D = current_scene.get_node("Player")
	var breath: Node = player.get_node_or_null("Breath")
	_check(breath != null and storm.cold() > 0.9, "it's cold: Gana's breath steams (cold %.2f)" % storm.cold())
	var env: Environment = (current_scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	_check(env.fog_depth_begin < 6.0, "the haze closes in (%.1f m)" % env.fog_depth_begin)
	# Lightning: a strike lights things up, then dies away.
	storm.call("_strike", 1.0)
	await _frames(2)
	var bolt := storm.get_node("Lightning") as DirectionalLight3D
	_check(bolt.visible and bolt.light_energy > 0.5, "lightning flashes")
	await create_timer(1.5).timeout
	_check(not bolt.visible, "and it's dark again")
	# Midnight: still pouring. Before dawn it eases; after sunrise it's over.
	clock.set_hour(1.0)
	await create_timer(1.0).timeout
	_check(storm.strength() > 0.95, "still raining at 01:00")
	clock.set_hour(6.2)
	await create_timer(7.0).timeout
	_check(storm.strength() < 0.5 and storm.strength() > 0.0, "easing off as the sun comes up (%.2f)" % storm.strength())
	clock.set_hour(7.0)
	await create_timer(7.0).timeout
	_check(gs.has_flag(Storm.OVER_FLAG), "the storm's over (flag \"storm_over\")")
	_check(storm.strength() == 0.0 and not rain.visible and not out.playing, "no rain, no sound")
	_check(float(storm.glass_wet) == 0.0, "the windows are dry")
	_check(storm.cold() > 0.0, "still a chill in the early morning (%.2f)" % storm.cold())
	clock.set_hour(10.0)
	await create_timer(7.0).timeout
	_check(storm.cold() < 0.05, "warm by mid-morning")
	clock.set_hour(19.0)
	await create_timer(7.5).timeout
	_check(storm.strength() == 0.0, "it doesn't come back the next night")
	print("FAILS: %d" % fails)
	quit(1 if fails else 0)
