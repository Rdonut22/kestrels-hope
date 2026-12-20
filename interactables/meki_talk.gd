extends Interactable

## Talking to Meki (a child of the drone, so it floats along with him).
##
## No menu: Meki says one line in the green dialogue box, about what Gana
## has to do next, until Gana has done it (the user's call, December 2026:
## the ship-link screen of questions is gone, in space and on the ground).

var _talking := false


func get_prompt() -> String:
	return "Talk to Meki"


func interact(_player: Node) -> void:
	get_parent().call("_play", "res://audio/sfx/beep.ogg")
	_say_hint()


## What Meki says on the ground, in the wreck: the heater first.
func ground_hint() -> String:
	var gs := Game.state()
	if gs.has_flag("heater_fixed"):
		return "The heater's holding, Gana. Get warm. We'll work out the rest from here."
	var coil: bool = gs.has_item("coil") or gs.has_flag("heater_coil_in")
	var ratchet: bool = gs.has_item("ratchet")
	if not coil and not ratchet:
		return "The heater, Gana. We need a copper coil, there's one in the big junk pile outside, past the breach. And the ratchet off the bench pegboard."
	if not coil:
		return "Still need that copper coil. The big junk pile outside, past the breach."
	if not ratchet:
		return "Grab the ratchet off the bench pegboard. Those terminal nuts won't turn by hand."
	return "You've got everything. The panel's on the corridor wall by engineering. Kill the power before you touch anything."


## The one line for where Gana is. Once it's said, talking again while
## it's still on screen does nothing.
func _say_hint() -> void:
	if _talking:
		return
	_talking = true
	var landed: bool = Game.state().has_flag("landing_started")
	await hud().dialogue().show_line("meki", ground_hint() if landed else space_hint(), {"hold": 1.2})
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
