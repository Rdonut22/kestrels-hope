extends Interactable

## Hale's note on the lounge floor of the crashed ship, knocked out from
## behind the bookcase by the crash (world/crash_story.gd places it).
## E reads it (ui/letter_view.gd); sets "read_hale_letter".


func get_prompt() -> String:
	return "Read the letter"


func interact(_player: Node) -> void:
	var view: Control = (load("res://ui/letter_view.gd") as GDScript).new()
	hud().add_overlay(view)
	view.open()
	await view.closed
	view.queue_free()
	Game.state().set_flag("read_hale_letter")
