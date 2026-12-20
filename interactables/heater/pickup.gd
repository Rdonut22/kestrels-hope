extends Interactable

## Something Gana can pick up and keep (an inventory item, game_state.gd):
## its model is this node's children; taking it hides them for good (a
## flag remembers it). Used for the heater repair's parts: the ratchet on
## the workbench pegboard and the copper coil in the junk pile outside.
##
## Until `needs_flag` is set (empty: always) it can't be taken; Gana just
## looks at it.

@export var item := ""
## Set once it's taken; it stays gone after that.
@export var taken_flag := ""
@export var needs_flag := ""
@export var take_line := ""
@export var look_line := ""


func _ready() -> void:
	if taken_flag != "" and Game.state().has_flag(taken_flag):
		queue_free()


func get_prompt() -> String:
	return prompt


func interact(_player: Node) -> void:
	var gs := Game.state()
	if needs_flag != "" and not gs.has_flag(needs_flag):
		if look_line != "":
			hud().think([look_line], "", true, true)
		return
	gs.add_item(item)
	if taken_flag != "":
		gs.set_flag(taken_flag)
	_play("res://audio/sfx/click.ogg")
	set_highlighted(false)
	if take_line != "":
		hud().think([take_line], "", true, true)
	else:
		hud().show_message("Took the %s." % gs.item(item).name.to_lower())
	queue_free()


func _play(path: String) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.bus = AudioHub.BUS_SFX
	p.unit_size = 2.0
	get_parent().add_child(p)
	p.global_position = global_position
	p.play()
	p.finished.connect(p.queue_free)
