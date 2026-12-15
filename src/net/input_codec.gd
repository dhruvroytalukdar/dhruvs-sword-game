class_name InputCodec
## Packs a [FighterIntent] into one integer for sending over the network.
##
## Movement is rounded to steps of 0.01, so both computers simulate with
## exactly the same numbers. The local player's intent goes through the same
## rounding before it is simulated.
##
## Layout (25 bits): move x (8), move y (8), guard held (1), guard direction
## (2: 0 keeps the current one), then one bit per button press (6).

const _MOVE_STEPS := 100
const _MOVE_OFFSET := 128
const _GUARD_HELD := 1 << 16
const _GUARD_DIR_SHIFT := 17
const _PRESS_SHIFT := 19
const _PRESSES: Array[StringName] = [&"light", &"heavy", &"parry", &"guard_break", &"dodge", &"feint"]
## Code of an intent that does nothing.
const NEUTRAL := _MOVE_OFFSET | (_MOVE_OFFSET << 8)


static func encode(intent: FighterIntent) -> int:
	var x := clampi(roundi(intent.move.x * _MOVE_STEPS), -_MOVE_STEPS, _MOVE_STEPS) + _MOVE_OFFSET
	var y := clampi(roundi(intent.move.y * _MOVE_STEPS), -_MOVE_STEPS, _MOVE_STEPS) + _MOVE_OFFSET
	var code := x | (y << 8)
	if intent.guard_held:
		code |= _GUARD_HELD
	code |= (intent.guard_dir + 1) << _GUARD_DIR_SHIFT
	for i in _PRESSES.size():
		if intent.get(_PRESSES[i]):
			code |= 1 << (_PRESS_SHIFT + i)
	return code


static func decode(code: int) -> FighterIntent:
	var intent := FighterIntent.new()
	intent.move = Vector2(
		float((code & 0xFF) - _MOVE_OFFSET) / _MOVE_STEPS,
		float(((code >> 8) & 0xFF) - _MOVE_OFFSET) / _MOVE_STEPS)
	intent.guard_held = code & _GUARD_HELD != 0
	intent.guard_dir = ((code >> _GUARD_DIR_SHIFT) & 0b11) - 1
	for i in _PRESSES.size():
		intent.set(_PRESSES[i], code & (1 << (_PRESS_SHIFT + i)) != 0)
	return intent


## The best guess for a player's next input when it has not arrived yet:
## they keep moving and guarding the same way, and press nothing new.
static func predict(last_code: int) -> int:
	return last_code & (0xFFFF | _GUARD_HELD)
