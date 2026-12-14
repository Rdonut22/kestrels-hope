extends Interactable

## The desk display in Gana's quarters: the emergency beacon. It plays the
## mayday Gana sent 43 days ago (a recording, not a conversation), then
## shows that nothing ever came back. Checking it opens the way out of the
## quarters in the opening (GameState.opening_locked, flag "beacon_checked").

const HEADER := "EMERGENCY BEACON. Sent 43 days ago."
const TRANSMISSION := [
	"Mayday, this is the Kestrel.",
	"We've been attacked by pirates off our mining course near Aphelion. Requesting extraction.",
]
const NO_REPLY := "...No reply."

var _playing := false


func _ready() -> void:
	if prompt == "Use" or prompt == "Desk display":
		prompt = "Emergency beacon"


func can_interact(_player: Node) -> bool:
	return not _playing


func interact(_player: Node) -> void:
	_playing = true
	var box: DialogueBox = hud().dialogue()
	var blip := AudioStreamPlayer.new()
	blip.stream = load("res://audio/sfx/beep.ogg")
	blip.volume_db = -14.0
	add_child(blip)
	blip.play()
	await box.show_line("beacon", HEADER, {"hold": 0.8})
	for line in TRANSMISSION:
		await box.show_line("ganna_recording", line, {"hold": 0.8})
	await box.show_line("beacon", NO_REPLY, {"hold": 1.2})
	blip.queue_free()
	Game.state().set_flag("beacon_checked")
	_playing = false
