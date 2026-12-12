extends Interactable

## Meki lying dark on the crashed ship's floor (world/crash_story.gd puts
## this on him). E carries him to the engineering workbench, where the
## repair (interactables/workbench.gd) can start.

signal carried


func get_prompt() -> String:
	return "Carry Meki to the workbench"


func interact(_player: Node) -> void:
	var fade: ColorRect = hud().get("fade")
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.8)
	await tw.finished
	carried.emit()
	await get_tree().create_timer(0.6).timeout
	tw = create_tween()
	tw.tween_property(fade, "color:a", 0.0, 1.0)
