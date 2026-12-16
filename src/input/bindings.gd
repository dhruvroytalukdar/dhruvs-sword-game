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

## Controller families, which print different labels on the same buttons.
## Godot names buttons by position (JOY_BUTTON_A is always the bottom face
## button), so a PlayStation pad's A is Cross and a Nintendo pad's A is B.
enum PadFamily { XBOX, PLAYSTATION, NINTENDO }

const PAD_BUTTON_NAMES := {
	PadFamily.XBOX: {
		JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
		JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
		JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu",
	},
	PadFamily.PLAYSTATION: {
		JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle",
		JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
		JOY_BUTTON_BACK: "Share", JOY_BUTTON_START: "Options",
	},
	PadFamily.NINTENDO: {
		JOY_BUTTON_A: "B", JOY_BUTTON_B: "A", JOY_BUTTON_X: "Y", JOY_BUTTON_Y: "X",
		JOY_BUTTON_LEFT_SHOULDER: "L", JOY_BUTTON_RIGHT_SHOULDER: "R",
		JOY_BUTTON_BACK: "Minus", JOY_BUTTON_START: "Plus",
	},
}
const PAD_TRIGGER_NAMES := {
	PadFamily.XBOX: {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"},
	PadFamily.PLAYSTATION: {JOY_AXIS_TRIGGER_LEFT: "L2", JOY_AXIS_TRIGGER_RIGHT: "R2"},
	PadFamily.NINTENDO: {JOY_AXIS_TRIGGER_LEFT: "ZL", JOY_AXIS_TRIGGER_RIGHT: "ZR"},
}
const DPAD_NAMES := {
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_UP: "D-pad up",
	JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
const STICK_NAMES := {JOY_AXIS_LEFT_X: "Left stick", JOY_AXIS_LEFT_Y: "Left stick"}
## USB vendor ids, for pads whose name doesn't say what they are.
const SONY_VENDOR := 0x054C
const NINTENDO_VENDOR := 0x057E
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


## Which family [param device] belongs to, from its name or USB vendor;
## -1 means the first connected controller. Unknown pads count as Xbox-style.
static func pad_family(device: int = -1) -> PadFamily:
	if device < 0:
		var pads := Input.get_connected_joypads()
		if pads.is_empty():
			return PadFamily.XBOX
		device = pads[0]
	var name := Input.get_joy_name(device).to_lower()
	var vendor := int(Input.get_joy_info(device).get("vendor_id", 0))
	for word in ["playstation", "dualshock", "dualsense", "ps3", "ps4", "ps5", "sony"]:
		if word in name:
			return PadFamily.PLAYSTATION
	for word in ["nintendo", "switch", "joy-con", "joycon"]:
		if word in name:
			return PadFamily.NINTENDO
	if vendor == SONY_VENDOR:
		return PadFamily.PLAYSTATION
	if vendor == NINTENDO_VENDOR:
		return PadFamily.NINTENDO
	return PadFamily.XBOX


## The connected controller's name ("PS5 Controller"), or "controller".
static func pad_display_name() -> String:
	var pads := Input.get_connected_joypads()
	var name := Input.get_joy_name(pads[0]).strip_edges() if not pads.is_empty() else ""
	return name if not name.is_empty() else "controller"


## Human-readable name of the first binding of [param action] for a device
## kind, e.g. "Q" or "LB". Gamepad buttons use the labels printed on
## [param family]'s controllers (by default the connected one's).
static func describe(action: StringName, kind: StringName, family: int = -1) -> String:
	if kind != KEYBOARD and family < 0:
		family = pad_family()
	for ev in InputMap.action_get_events(action):
		if kind == KEYBOARD:
			if ev is InputEventKey:
				return OS.get_keycode_string(ev.physical_keycode)
			if ev is InputEventMouseButton:
				return MOUSE_NAMES.get(ev.button_index, "Mouse %d" % ev.button_index)
		else:
			if ev is InputEventJoypadButton:
				if DPAD_NAMES.has(ev.button_index):
					return DPAD_NAMES[ev.button_index]
				return PAD_BUTTON_NAMES[family].get(ev.button_index, "Button %d" % ev.button_index)
			if ev is InputEventJoypadMotion:
				if STICK_NAMES.has(ev.axis):
					return STICK_NAMES[ev.axis]
				return PAD_TRIGGER_NAMES[family].get(ev.axis, "Axis %d" % ev.axis)
	return "-"


## Rows for the controls card: [action label, button for this device].
## [param family] picks the controller labels (default: the connected one).
static func controls_help(kind: StringName, family: int = -1) -> Array:
	var kb := kind == KEYBOARD
	return [
		["Move", "WASD" if kb else "Left stick"],
		["Guard (hold)", describe(&"guard", kind, family)],
		["Guard direction", "Flick mouse or arrow keys" if kb else "Right stick or D-pad"],
		["Light attack", describe(&"light", kind, family)],
		["Heavy attack", "Shift + Left mouse" if kb else describe(&"heavy", kind, family)],
		["Parry", describe(&"parry", kind, family)],
		["Guard break", describe(&"guard_break", kind, family)],
		["Dodge", describe(&"dodge", kind, family) + " + direction"],
		["Feint a heavy", describe(&"feint", kind, family)],
		["Pause", describe(&"pause", kind, family)],
	]
