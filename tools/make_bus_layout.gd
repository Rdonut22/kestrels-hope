extends SceneTree

## Writes res://default_bus_layout.tres, the game's audio buses (see
## audio/audio_manager.gd and .claude/rules/godot-audio.md):
##
##   Master
##     Music      the score (AudioManager, AmbientMusic); a low-pass filter,
##                open at 20 kHz, closes to 900 Hz when the music is ducked
##     SFX        footsteps, doors, machines, the bike...
##     Ambience   wind, creaks, the waterfall, the ship's hum, the radio
##     UI         menus, terminals, typing blips
##     Dialogue   the dialogue box
##
## Every bus at 0 dB, so the mix sounds as it did with everything on Master.
##   godot --headless --path . --script tools/make_bus_layout.gd

const BUSES := ["Music", "SFX", "Ambience", "UI", "Dialogue"]


func _initialize() -> void:
	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(AudioServer.bus_count - 1)
	for name in BUSES:
		var i := AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, name)
		AudioServer.set_bus_send(i, &"Master")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Music"), lp)
	var err := ResourceSaver.save(AudioServer.generate_bus_layout(), "res://default_bus_layout.tres")
	print("default_bus_layout.tres: ", "saved" if err == OK else "error %d" % err)
	quit(0 if err == OK else 1)
