extends Node
## Watches raw input for the whole game:
## - registers the default control bindings at startup;
## - remembers which kinds of device have ever been used, so the game can
##   suggest the training arena the first time a keyboard or gamepad is used;
## - collects mouse movement for the mouse-flick guard control;
## - knows the last device kind used, for showing the right button hints.

## A device kind was used for the very first time.
signal device_first_used(kind: StringName)
signal last_kind_changed(kind: StringName)

var last_kind: StringName = Bindings.KEYBOARD
## First uses that the main menu has not prompted about yet.
var pending_first_uses: Array[StringName] = []

var _mouse_motion := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Bindings.register_defaults()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_motion += event.relative
		return
	var kind := kind_of(event)
	if kind == &"":
		return
	if kind != last_kind:
		last_kind = kind
		last_kind_changed.emit(kind)
	if not Settings.has_used_device(kind):
		Settings.mark_device_used(kind)
		pending_first_uses.append(kind)
		device_first_used.emit(kind)


## Mouse movement since the last call.
func take_mouse_motion() -> Vector2:
	var motion := _mouse_motion
	_mouse_motion = Vector2.ZERO
	return motion


func connected_gamepads() -> Array[int]:
	return Input.get_connected_joypads()


## Which kind of device produced an event: keyboard (incl. mouse buttons),
## gamepad, or &"" for events that do not count (releases, tiny stick drift).
static func kind_of(event: InputEvent) -> StringName:
	if (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		return Bindings.KEYBOARD
	if event is InputEventJoypadButton and event.pressed:
		return Bindings.GAMEPAD
	if event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		return Bindings.GAMEPAD
	return &""


static func device_label(kind: StringName) -> String:
	return "keyboard and mouse" if kind == Bindings.KEYBOARD else "controller"
