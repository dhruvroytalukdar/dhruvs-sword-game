extends Node
## Watches raw input for the whole game:
## - registers the default control bindings at startup;
## - remembers which kinds of device have ever been used, so the game can
##   suggest the training arena the first time a keyboard or gamepad is used;
## - collects mouse movement for the mouse-flick guard control;
## - knows the last device kind used, for showing the right button hints;
## - ignores stuck controller axes (see [method pad_axis]).

## A device kind was used for the very first time.
signal device_first_used(kind: StringName)
signal last_kind_changed(kind: StringName)

var last_kind: StringName = Bindings.KEYBOARD
## First uses that the main menu has not prompted about yet.
var pending_first_uses: Array[StringName] = []

## A controller axis whose first reading is at least this far from centre
## is treated as stuck until it moves.
const STUCK_AXIS_MIN := 0.3
## How far a stuck axis must move away from its first reading to count.
const AXIS_MOVED := 0.3

var _mouse_motion := Vector2.ZERO
## Vector2i(device, axis) -> the first value that axis reported.
var _first_axis := {}
## Vector2i(device, axis) -> true once the axis is known to work.
var _trusted_axes := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Bindings.register_defaults()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_motion += event.relative
		return
	if event is InputEventJoypadMotion:
		_note_axis(event)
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


## A controller axis, -1..1, or 0 while the axis looks stuck.
##
## Some devices show up as controllers with an axis pinned away from centre
## (gaming keyboards and mice, wheels and pedals, virtual or duplicate
## controllers). Online and in training every controller drives your
## fighter, so such an axis would walk it on its own. An axis whose first
## reading is far from centre is ignored until it moves.
func pad_axis(device: int, axis: JoyAxis) -> float:
	var key := Vector2i(device, axis)
	if _first_axis.has(key) and not _trusted_axes.has(key):
		return 0.0
	return Input.get_joy_axis(device, axis)


## True if [param axis] of [param device] is being ignored as stuck.
func is_axis_stuck(device: int, axis: JoyAxis) -> bool:
	var key := Vector2i(device, axis)
	return _first_axis.has(key) and not _trusted_axes.has(key)


## One line per connected controller with its live stick and trigger values,
## for the Settings screen (handy when a controller misbehaves).
func pad_report() -> String:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return "No controller connected."
	var lines := PackedStringArray()
	for device in pads:
		var parts := PackedStringArray()
		for item: Array in [["Left stick", JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y],
				["Right stick", JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]]:
			parts.append("%s %+.2f %+.2f" % [item[0],
					Input.get_joy_axis(device, item[1]), Input.get_joy_axis(device, item[2])])
		parts.append("Triggers %.2f %.2f" % [Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT),
				Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT)])
		var stuck := 0
		for axis in JOY_AXIS_SDL_MAX:
			if is_axis_stuck(device, axis):
				stuck += 1
		var line := "%d. %s\n    %s" % [device + 1, Input.get_joy_name(device), "\n    ".join(parts)]
		if stuck > 0:
			line += "\n    (%d stuck %s ignored)" % [stuck, "axis" if stuck == 1 else "axes"]
		lines.append(line)
	return "\n".join(lines)


func _note_axis(event: InputEventJoypadMotion) -> void:
	var key := Vector2i(event.device, event.axis)
	if _trusted_axes.has(key):
		return
	if not _first_axis.has(key):
		_first_axis[key] = event.axis_value
		if absf(event.axis_value) < STUCK_AXIS_MIN:
			_trusted_axes[key] = true
	elif absf(event.axis_value - _first_axis[key]) > AXIS_MOVED:
		_trusted_axes[key] = true


func _on_joy_connection_changed(device: int, _connected: bool) -> void:
	# Device numbers are reused, so a new controller starts with a clean slate.
	for table: Dictionary in [_first_axis, _trusted_axes]:
		for key: Vector2i in table.keys():
			if key.x == device:
				table.erase(key)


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
