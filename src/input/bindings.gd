class_name Bindings
## Default controls for keyboard/mouse and gamepad.
##
## They are registered into Godot's InputMap at startup (so menus and a future
## rebinding screen can use them), and read per device by the input sources so
## two players can share one PC.

const KEYBOARD := &"keyboard"
const GAMEPAD := &"gamepad"

## action -> where it is bound. "keys" are physical key codes, "mouse" mouse
## buttons, "pad_buttons" joypad buttons, "pad_axes" [axis, direction] pairs.
const DEFAULTS := {
	&"move_forward": {"keys": [KEY_W], "pad_axes": [[JOY_AXIS_LEFT_Y, -1.0]]},
	&"move_back": {"keys": [KEY_S], "pad_axes": [[JOY_AXIS_LEFT_Y, 1.0]]},
	&"move_left": {"keys": [KEY_A], "pad_axes": [[JOY_AXIS_LEFT_X, -1.0]]},
	&"move_right": {"keys": [KEY_D], "pad_axes": [[JOY_AXIS_LEFT_X, 1.0]]},
	&"guard": {"mouse": [MOUSE_BUTTON_RIGHT], "pad_axes": [[JOY_AXIS_TRIGGER_LEFT, 1.0]]},
	&"light": {"mouse": [MOUSE_BUTTON_LEFT], "pad_buttons": [JOY_BUTTON_RIGHT_SHOULDER]},
	# On keyboard and mouse a heavy is Shift + left mouse.
	&"heavy": {"pad_axes": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]]},
	&"heavy_modifier": {"keys": [KEY_SHIFT]},
	&"parry": {"keys": [KEY_Q], "pad_buttons": [JOY_BUTTON_LEFT_SHOULDER]},
	&"guard_break": {"keys": [KEY_E], "pad_buttons": [JOY_BUTTON_X]},
	&"dodge": {"keys": [KEY_SPACE], "pad_buttons": [JOY_BUTTON_A]},
	&"feint": {"keys": [KEY_F], "pad_buttons": [JOY_BUTTON_B]},
	&"guard_left": {"keys": [KEY_LEFT], "pad_buttons": [JOY_BUTTON_DPAD_LEFT]},
	&"guard_top": {"keys": [KEY_UP], "pad_buttons": [JOY_BUTTON_DPAD_UP]},
	&"guard_right": {"keys": [KEY_RIGHT], "pad_buttons": [JOY_BUTTON_DPAD_RIGHT]},
	&"pause": {"keys": [KEY_ESCAPE], "pad_buttons": [JOY_BUTTON_START]},
	&"training_next_mode": {"keys": [KEY_TAB], "pad_buttons": [JOY_BUTTON_Y]},
	&"training_toggle_help": {"keys": [KEY_H], "pad_buttons": [JOY_BUTTON_BACK]},
}

const PAD_BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_UP: "D-pad up",
	JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
const PAD_AXIS_NAMES := {
	JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT",
	JOY_AXIS_LEFT_X: "Left stick", JOY_AXIS_LEFT_Y: "Left stick",
}
const MOUSE_NAMES := {MOUSE_BUTTON_LEFT: "Left mouse", MOUSE_BUTTON_RIGHT: "Right mouse"}


static func register_defaults() -> void:
	for action: StringName in DEFAULTS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, 0.3)
		var binding: Dictionary = DEFAULTS[action]
		for key: Key in binding.get("keys", []):
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		for button: MouseButton in binding.get("mouse", []):
			var ev := InputEventMouseButton.new()
			ev.button_index = button
			InputMap.action_add_event(action, ev)
		for button: JoyButton in binding.get("pad_buttons", []):
			var ev := InputEventJoypadButton.new()
			ev.button_index = button
			ev.device = -1
			InputMap.action_add_event(action, ev)
		for pair: Array in binding.get("pad_axes", []):
			var ev := InputEventJoypadMotion.new()
			ev.axis = pair[0]
			ev.axis_value = pair[1]
			ev.device = -1
			InputMap.action_add_event(action, ev)


## True while a keyboard key or mouse button bound to [param action] is held.
static func keyboard_pressed(action: StringName) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and Input.is_physical_key_pressed(ev.physical_keycode):
			return true
		if ev is InputEventMouseButton and Input.is_mouse_button_pressed(ev.button_index):
			return true
	return false


## 0..1 strength of [param action] on one gamepad.
static func pad_strength(action: StringName, device: int) -> float:
	var strength := 0.0
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and Input.is_joy_button_pressed(device, ev.button_index):
			strength = 1.0
		elif ev is InputEventJoypadMotion:
			strength = maxf(strength, Input.get_joy_axis(device, ev.axis) * signf(ev.axis_value))
	return strength


static func pad_pressed(action: StringName, device: int) -> bool:
	return pad_strength(action, device) > 0.5


## Human-readable name of the first binding of [param action] for a device
## kind, e.g. "Q" or "LB".
static func describe(action: StringName, kind: StringName) -> String:
	for ev in InputMap.action_get_events(action):
		if kind == KEYBOARD:
			if ev is InputEventKey:
				return OS.get_keycode_string(ev.physical_keycode)
			if ev is InputEventMouseButton:
				return MOUSE_NAMES.get(ev.button_index, "Mouse %d" % ev.button_index)
		else:
			if ev is InputEventJoypadButton:
				return PAD_BUTTON_NAMES.get(ev.button_index, "Button %d" % ev.button_index)
			if ev is InputEventJoypadMotion:
				return PAD_AXIS_NAMES.get(ev.axis, "Axis %d" % ev.axis)
	return "-"


## Rows for the controls card: [action label, button for this device].
static func controls_help(kind: StringName) -> Array:
	var kb := kind == KEYBOARD
	return [
		["Move", "WASD" if kb else "Left stick"],
		["Guard (hold)", describe(&"guard", kind)],
		["Guard direction", "Flick mouse or arrow keys" if kb else "Right stick or D-pad"],
		["Light attack", describe(&"light", kind)],
		["Heavy attack", "Shift + Left mouse" if kb else describe(&"heavy", kind)],
		["Parry", describe(&"parry", kind)],
		["Guard break", describe(&"guard_break", kind)],
		["Dodge", describe(&"dodge", kind) + " + direction"],
		["Feint a heavy", describe(&"feint", kind)],
		["Pause", describe(&"pause", kind)],
	]
