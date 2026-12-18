extends Interactable

## Talking to Meki (a child of the drone, so it floats along with him).
##
## In space (the opening, before the landing) there's no menu: Meki says one
## line, the same one every time, about what Gana has to do next, until Gana
## has done it (the user's call, December 2026). On the ground he opens the
## ship-link screen with things you can ask; the status answer is read live
## from the ship computer.

var _talking := false


func get_prompt() -> String:
	return "Talk to Meki"


func interact(_player: Node) -> void:
	get_parent().call("_play", "res://audio/sfx/beep.ogg")
	var landed: bool = Game.state().has_flag("landing_started")
	if not landed:
		_say_hint()
		return
	hud().open_screen("MEKI  //  SHIP LINK", [
		{"title": "How are you feeling?", "body": _feeling()},
		{"title": "Ship status", "body": _status()},
		{"title": "What happened to us?", "body": "Pirates, off our mining course near Aphelion. Forty-three days ago now.\n\nThe beacon's been calling ever since. Nobody's answered."},
		{"title": "Where are we?", "body": "On the surface of the moon. The one that was sending that signal." if landed else "In orbit over a moon that isn't on any chart I have. I picked up a signal from it and parked us here."},
		{"title": "What should I do now?", "body": _next_step()},
		{"title": "Tell me about yourself", "body": "Meki. Maintenance, Engineering and Kinetic Interface. Hale said it stood for something sillier.\n\nI'm the ship's hands and its voice. If the Kestrel needs telling something, I'm the one who tells it."},
	])


func _feeling() -> String:
	if Game.state().has_flag("meki_repaired"):
		return "New capacitor, warm seams. I feel... [i]welded[/i].\n\nThank you, Gana."
	return "Running. Which, out here, counts as a good day."


func _status() -> String:
	var pc := get_tree().current_scene.find_child("ShipComputer", true, false)
	var power: int = pc.get("power") if pc else 31
	var hull: int = pc.get("hull") if pc else 87
	var oxygen: int = pc.get("oxygen") if pc else 96
	var fuel: int = pc.get("fuel") if pc else 34
	return ("[b]Power[/b]   %d%%   reactor's limping; I've routed it to life support, lights and the galley.\n" +
		"[b]Hull[/b]    %d%%   some scarring aft, nothing venting.\n" +
		"[b]Oxygen[/b]  %d%%   scrubbers are happy.\n" +
		"[b]Fuel[/b]    %d%%   enough to steer, not enough to go home.\n\n" +
		"Days adrift: 43.") % [power, hull, oxygen, fuel]


func _next_step() -> String:
	var gs := Game.state()
	if gs.has_flag("landing_started"):
		return "We're down, and we're breathing. One thing at a time."
	if not gs.has_flag("cockpit_briefed"):
		return "The cockpit. We need to talk about where we go from here."
	if not gs.power_restored:
		if gs.has_flag("meki_waiting"):
			return "Engineering. I'll jack into the power junction and you route the backup cell around the damage."
		return "Take the pilot seat and try the throttle."
	return "Back in the cockpit: turn everything on, then the throttle. I'll be right behind you."


## The one line for where Gana is in the opening. Once it's said, talking
## again while it's still on screen does nothing.
func _say_hint() -> void:
	if _talking:
		return
	_talking = true
	await hud().dialogue().show_line("meki", space_hint(), {"hold": 1.2})
	_talking = false


## What Meki tells Gana in space, by how far the opening has got.
func space_hint() -> String:
	var gs := Game.state()
	if gs.opening_locked():
		return "Check the beacon on your desk, Gana. Maybe someone's finally answered."
	if not gs.has_flag("cockpit_briefed"):
		return "Meet me in the cockpit. We need to talk about where we go from here."
	if not gs.power_restored:
		if gs.has_flag("meki_waiting"):
			return "Engineering. I'll jack into the power junction and you route the backup cell around the damage."
		return "Take the pilot seat and try the throttle."
	var panel := get_tree().current_scene.find_child("CockpitPanel", true, false) if get_tree().current_scene else null
	if panel and panel.has_method("systems_on") and panel.call("systems_on"):
		return "Ease the throttle up, Gana. I'll be right behind you."
	return "Back in the cockpit: turn everything on, then the throttle."
