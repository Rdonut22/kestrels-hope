class_name Gamepad
extends RefCounted

## Controller support: the buttons and sticks for each input action, right
## stick camera look, and the button names to show (the keycaps over things
## you can use) for the controller in hand. Buttons are by position, the
## same on every pad: "south" is A on Xbox, Cross on PlayStation and B on a
## Switch Pro Controller.
##
##   left stick     move (on the bike: steer and throttle)
##   right stick    look
##   south          jump / stand up / start the bike
##   west           use, talk, advance dialogue
##   east           back, close; brake on the bike
##   north          the discoveries panel
##   L3             run (boost on the bike)
##   right trigger  hold the cockpit throttle (flick the left stick up to push it)
##   right bumper   grab (hold it and move the left stick: the heater panel)
##   d-pad          up read, down drink, left vitals, right headlight
##   Start          pause      Back / Select  wrist terminal
##   in menus       d-pad or left stick to move, south to choose, east back
##
## player.gd calls bind_all() once; panels that make their own actions
## call bind(action) after making them. Nothing here removes a key.

const DEADZONE := 0.2
## Right stick look speed at full tilt (radians a second).
const LOOK_SPEED := Vector2(2.6, 1.7)

const BUTTONS := {
	"jump": [JOY_BUTTON_A],
	"interact": [JOY_BUTTON_X],
	"brake": [JOY_BUTTON_B],
	"discoveries": [JOY_BUTTON_Y],
	"run": [JOY_BUTTON_LEFT_STICK],
	"walk": [JOY_BUTTON_LEFT_STICK],
	"read": [JOY_BUTTON_DPAD_UP],
	"drink": [JOY_BUTTON_DPAD_DOWN],
	"toggle_vitals": [JOY_BUTTON_DPAD_LEFT],
	"headlight": [JOY_BUTTON_DPAD_RIGHT],
	"wrist_terminal": [JOY_BUTTON_BACK],
	"grab": [JOY_BUTTON_RIGHT_SHOULDER],
	"ui_cancel": [JOY_BUTTON_START, JOY_BUTTON_B],
	"ui_accept": [JOY_BUTTON_A],
	"ui_up": [JOY_BUTTON_DPAD_UP],
	"ui_down": [JOY_BUTTON_DPAD_DOWN],
	"ui_left": [JOY_BUTTON_DPAD_LEFT],
	"ui_right": [JOY_BUTTON_DPAD_RIGHT],
}
## [axis, direction] pairs.
const AXES := {
	"move_left": [[JOY_AXIS_LEFT_X, -1.0]],
	"move_right": [[JOY_AXIS_LEFT_X, 1.0]],
	"move_forward": [[JOY_AXIS_LEFT_Y, -1.0]],
	"move_back": [[JOY_AXIS_LEFT_Y, 1.0]],
	"look_left": [[JOY_AXIS_RIGHT_X, -1.0]],
	"look_right": [[JOY_AXIS_RIGHT_X, 1.0]],
	"look_up": [[JOY_AXIS_RIGHT_Y, -1.0]],
	"look_down": [[JOY_AXIS_RIGHT_Y, 1.0]],
	"grip": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	"ui_up": [[JOY_AXIS_LEFT_Y, -1.0]],
	"ui_down": [[JOY_AXIS_LEFT_Y, 1.0]],
	"ui_left": [[JOY_AXIS_LEFT_X, -1.0]],
	"ui_right": [[JOY_AXIS_LEFT_X, 1.0]],
}

## Whether the last thing pressed or moved was a controller (player.gd
## keeps it up to date), so keycaps show its buttons.
static var using_pad := false


## Controller events on every action in the tables (making the look and
## grip actions, which have no keys).
static func bind_all() -> void:
	for a in ["look_left", "look_right", "look_up", "look_down", "grip"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a, DEADZONE)
	for a in BUTTONS.keys() + AXES.keys():
		bind(a)


## Controller events on one action, if it exists and hasn't got them yet.
static func bind(action: String) -> void:
	if not InputMap.has_action(action):
		return
	for b in BUTTONS.get(action, []):
		if not _has_button(action, b):
			var ev := InputEventJoypadButton.new()
			ev.button_index = b
			ev.device = -1
			InputMap.action_add_event(action, ev)
	for pair in AXES.get(action, []):
		if not _has_axis(action, pair[0], pair[1]):
			var ev := InputEventJoypadMotion.new()
			ev.axis = pair[0]
			ev.axis_value = pair[1]
			ev.device = -1
			InputMap.action_add_event(action, ev)
	InputMap.action_set_deadzone(action, maxf(InputMap.action_get_deadzone(action), DEADZONE))


static func _has_button(action: String, b: int) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == b:
			return true
	return false


static func _has_axis(action: String, axis: int, dir: float) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion and (ev as InputEventJoypadMotion).axis == axis \
				and signf((ev as InputEventJoypadMotion).axis_value) == signf(dir):
			return true
	return false


## How far to turn the view this frame from the right stick: x yaw left,
## y pitch up (radians), eased so small tilts aim finely.
static func look(delta: float) -> Vector2:
	if not InputMap.has_action("look_left"):
		return Vector2.ZERO
	var v := Input.get_vector("look_right", "look_left", "look_down", "look_up")
	v = v * v.length()
	return Vector2(v.x * LOOK_SPEED.x, v.y * LOOK_SPEED.y) * delta


## Keep using_pad current: call with every input event.
static func note(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		using_pad = true
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.5:
			using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		using_pad = false
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 4.0:
		using_pad = false


## What a keycap shows for `action`: its key, or with a controller in hand
## that controller's name for the button.
static func label(action: String, key: String) -> String:
	if not using_pad:
		return key
	var b: Array = BUTTONS.get(action, [])
	if b.is_empty():
		return key
	return button_name(b[0])


static func button_name(b: int) -> String:
	var pad := Input.get_joy_name(Input.get_connected_joypads()[0]).to_lower() if Input.get_connected_joypads().size() > 0 else ""
	var face := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y"}
	if pad.contains("nintendo") or pad.contains("switch") or pad.contains("joy-con"):
		face = {JOY_BUTTON_A: "B", JOY_BUTTON_B: "A", JOY_BUTTON_X: "Y", JOY_BUTTON_Y: "X"}
	elif pad.contains("playstation") or pad.contains("ps4") or pad.contains("ps5") or pad.contains("dualsense") or pad.contains("dualshock") or pad.contains("sony"):
		face = {JOY_BUTTON_A: "×", JOY_BUTTON_B: "○", JOY_BUTTON_X: "□", JOY_BUTTON_Y: "△"}
	if face.has(b):
		return face[b]
	match b:
		JOY_BUTTON_LEFT_STICK:
			return "L3"
		JOY_BUTTON_START:
			return "+" if pad.contains("nintendo") else "Start"
		JOY_BUTTON_BACK:
			return "−" if pad.contains("nintendo") else "Back"
		JOY_BUTTON_RIGHT_SHOULDER:
			if pad.contains("playstation") or pad.contains("ps4") or pad.contains("ps5") or pad.contains("dualsense") or pad.contains("dualshock") or pad.contains("sony"):
				return "R1"
			return "R" if pad.contains("nintendo") else "RB"
		JOY_BUTTON_DPAD_UP:
			return "↑"
		JOY_BUTTON_DPAD_DOWN:
			return "↓"
		JOY_BUTTON_DPAD_LEFT:
			return "←"
		JOY_BUTTON_DPAD_RIGHT:
			return "→"
	return "?"
