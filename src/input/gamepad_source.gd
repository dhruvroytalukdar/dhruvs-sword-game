class_name GamepadSource
extends InputSource
## One specific gamepad. Guard direction comes from the right stick or D-pad.

## Stick tilt that counts as centred, so a worn stick that doesn't spring
## all the way back doesn't creep the fighter. Beyond it, movement is
## rescaled to start from zero.
const STICK_DEADZONE := 0.25
const GUARD_STICK_THRESHOLD := 0.6

var device := 0


func _init(device_id: int) -> void:
	device = device_id


func _read(intent: FighterIntent) -> void:
	var move := Vector2(
		Bindings.pad_strength(&"move_right", device) - Bindings.pad_strength(&"move_left", device),
		Bindings.pad_strength(&"move_forward", device) - Bindings.pad_strength(&"move_back", device))
	intent.move = Vector2.ZERO
	var tilt := move.length()
	if tilt > STICK_DEADZONE:
		intent.move = move / tilt * inverse_lerp(STICK_DEADZONE, 1.0, minf(tilt, 1.0))
	intent.guard_held = Bindings.pad_pressed(&"guard", device)

	intent.light = _pressed(&"light")
	intent.heavy = _pressed(&"heavy")
	intent.parry = _pressed(&"parry")
	intent.guard_break = _pressed(&"guard_break")
	intent.dodge = _pressed(&"dodge")
	intent.feint = _pressed(&"feint")

	var stick := Vector2(
		InputHub.pad_axis(device, JOY_AXIS_RIGHT_X),
		InputHub.pad_axis(device, JOY_AXIS_RIGHT_Y))
	intent.guard_dir = Combat.dir_from_vector(stick, GUARD_STICK_THRESHOLD)
	if _pressed(&"guard_left"):
		intent.guard_dir = Combat.Dir.LEFT
	elif _pressed(&"guard_top"):
		intent.guard_dir = Combat.Dir.TOP
	elif _pressed(&"guard_right"):
		intent.guard_dir = Combat.Dir.RIGHT


func _pressed(action: StringName) -> bool:
	return _edge(action, Bindings.pad_pressed(action, device))
