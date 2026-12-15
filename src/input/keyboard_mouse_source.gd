class_name KeyboardMouseSource
extends InputSource
## Keyboard and mouse controls. Guard direction is set by flicking the mouse
## left, up or right (or with the arrow keys).

## How quickly old mouse movement is forgotten, per tick.
const FLICK_DECAY := 0.8

var _flick := Vector2.ZERO


func _read(intent: FighterIntent) -> void:
	intent.move = Vector2(
		_axis(&"move_left", &"move_right"),
		_axis(&"move_back", &"move_forward"))
	intent.guard_held = Bindings.keyboard_pressed(&"guard")

	if _edge(&"light", Bindings.keyboard_pressed(&"light")):
		if Bindings.keyboard_pressed(&"heavy_modifier"):
			intent.heavy = true
		else:
			intent.light = true
	intent.parry = _edge(&"parry", Bindings.keyboard_pressed(&"parry"))
	intent.guard_break = _edge(&"guard_break", Bindings.keyboard_pressed(&"guard_break"))
	intent.dodge = _edge(&"dodge", Bindings.keyboard_pressed(&"dodge"))
	intent.feint = _edge(&"feint", Bindings.keyboard_pressed(&"feint"))
	intent.guard_dir = _read_guard_dir()


func _read_guard_dir() -> int:
	var arrows := {
		&"guard_left": Combat.Dir.LEFT,
		&"guard_top": Combat.Dir.TOP,
		&"guard_right": Combat.Dir.RIGHT,
	}
	var chosen := -1
	for action: StringName in arrows:
		if _edge(action, Bindings.keyboard_pressed(action)):
			chosen = arrows[action]

	_flick = _flick * FLICK_DECAY + InputHub.take_mouse_motion()
	var flicked := Combat.dir_from_vector(_flick, Settings.mouse_flick_pixels)
	if flicked != -1:
		_flick = Vector2.ZERO
		chosen = flicked
	return chosen


func _axis(negative: StringName, positive: StringName) -> float:
	return float(Bindings.keyboard_pressed(positive)) - float(Bindings.keyboard_pressed(negative))
