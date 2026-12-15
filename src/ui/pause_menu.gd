class_name PauseMenu
extends CanvasLayer
## Esc / Menu button: pauses the match and offers resume, controls and quit.

var _root: Control
var _controls_box: VBoxContainer
var _resume_button: Button


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"pause"):
		return
	if _root.visible:
		resume()
	elif _can_pause():
		_open()
	get_viewport().set_input_as_handled()


func resume() -> void:
	_root.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open() -> void:
	_root.visible = true
	_controls_box.visible = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume_button.grab_focus()


func _can_pause() -> bool:
	var duel := get_parent() as DuelMatch
	return duel == null or duel.phase != DuelMatch.Phase.MATCH_OVER


func _build() -> void:
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0, 0, 0, 0.6)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var center := UiStyle.centered()
	_root.add_child(center)
	var panel := UiStyle.panel()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	panel.add_child(box)

	var title := UiStyle.label("Paused", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_resume_button = UiStyle.button("Resume", resume)
	box.add_child(_resume_button)
	box.add_child(UiStyle.button("Controls", func() -> void:
		_controls_box.visible = not _controls_box.visible))
	box.add_child(UiStyle.button("Restart match", Router.restart_match))
	box.add_child(UiStyle.button("Main menu", Router.go_to_main_menu))

	_controls_box = VBoxContainer.new()
	_controls_box.add_child(UiStyle.label("Keyboard and mouse", 18, UiStyle.ACCENT))
	_controls_box.add_child(UiStyle.table(Bindings.controls_help(Bindings.KEYBOARD), 16))
	_controls_box.add_child(UiStyle.label("Controller", 18, UiStyle.ACCENT))
	_controls_box.add_child(UiStyle.table(Bindings.controls_help(Bindings.GAMEPAD), 16))
	box.add_child(_controls_box)
