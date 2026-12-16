class_name TrainingPanel
extends CanvasLayer
## Training arena sidebar: what the dummy is doing, a checklist of skills and
## combos to try, and the controls for the device the player is using.

const SKILLS := [
	{"id": &"block", "label": "Block 3 attacks", "goal": 3},
	{"id": &"parry", "label": "Parry 3 attacks", "goal": 3},
	{"id": &"dodge", "label": "Dodge an attack", "goal": 1},
	{"id": &"feint", "label": "Feint a heavy attack", "goal": 1},
	{"id": &"throw", "label": "Land a guard break throw", "goal": 1},
	{"id": &"counter", "label": "Counter a guard break", "goal": 1},
]

var _player: Fighter
var _progress := {}
var _skill_labels := {}
var _combo_labels := {}
var _mode_label: Label
var _mode_keys_label: Label
var _help_box: VBoxContainer
var _controls_holder: VBoxContainer


func _ready() -> void:
	layer = 2
	_build()
	InputHub.last_kind_changed.connect(func(_kind: StringName) -> void: _show_controls())
	# The labels depend on which controller is plugged in.
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void: _show_controls())


## Starts tracking the player (and the dummy they are fighting).
func watch(player: Fighter) -> void:
	_player = player
	player.combat_event.connect(_on_combat_event)
	player.opponent.combat_event.connect(_on_combat_event)


func set_dummy_mode(text: String) -> void:
	_mode_label.text = text


func toggle_help() -> void:
	_help_box.visible = not _help_box.visible


func _on_combat_event(kind: StringName, data: Dictionary) -> void:
	var by_player: bool = data.fighter == _player
	match kind:
		&"strike":
			if data.defender == _player:
				match data.outcome:
					Combat.Outcome.BLOCKED:
						_bump(&"block")
					Combat.Outcome.PARRIED:
						_bump(&"parry")
					Combat.Outcome.DODGED:
						_bump(&"dodge")
			elif by_player and data.outcome == Combat.Outcome.HIT and data.combo != null:
				_combo_landed(data.combo)
		&"guard_break_landed":
			if by_player and data.combo != null:
				_combo_landed(data.combo)
		&"feint":
			if by_player:
				_bump(&"feint")
		&"thrown":
			if by_player:
				_bump(&"throw")
		&"guard_break_countered":
			if by_player:
				_bump(&"counter")


func _bump(id: StringName) -> void:
	_progress[id] = _progress.get(id, 0) + 1
	for skill: Dictionary in SKILLS:
		if skill.id == id:
			_set_row(_skill_labels[id], skill.label, mini(_progress[id], skill.goal), skill.goal)
			if _progress[id] == skill.goal:
				Sfx.play(&"ui_click", 0.0, 0.0)


func _combo_landed(combo: ComboData) -> void:
	var label: Label = _combo_labels.get(combo.display_name)
	if label != null and not label.has_meta(&"done"):
		label.set_meta(&"done", true)
		label.text = "[x] %s: %s" % [combo.display_name, combo.describe_sequence()]
		label.add_theme_color_override(&"font_color", UiStyle.DONE)
		Sfx.play(&"ui_click", 0.0, 0.0)


func _set_row(label: Label, text: String, count: int, goal: int) -> void:
	var done := count >= goal
	label.text = "%s %s" % ["[x]" if done else "[ ]", text]
	if goal > 1 and not done:
		label.text += "  (%d/%d)" % [count, goal]
	label.add_theme_color_override(&"font_color", UiStyle.DONE if done else UiStyle.TEXT)


func _show_controls() -> void:
	for child in _controls_holder.get_children():
		child.queue_free()
	_mode_keys_label.text = "%s / %s: change what the dummy does" % [
			Bindings.describe(&"training_next_mode", Bindings.KEYBOARD),
			Bindings.describe(&"training_next_mode", Bindings.GAMEPAD)]
	var kind := InputHub.last_kind
	var device := InputHub.device_label(kind) if kind == Bindings.KEYBOARD else Bindings.pad_display_name()
	_controls_holder.add_child(UiStyle.heading("Controls (%s)" % device, 18))
	_controls_holder.add_child(UiStyle.table(Bindings.controls_help(kind), 15))
	var hide_key := "%s / %s" % [Bindings.describe(&"training_toggle_help", Bindings.KEYBOARD),
			Bindings.describe(&"training_toggle_help", Bindings.GAMEPAD)]
	_controls_holder.add_child(UiStyle.label("%s: hide this panel" % hide_key, 14, UiStyle.MUTED))


func _build() -> void:
	var panel := UiStyle.panel(Color(0, 0, 0, 0.5), 16)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -460
	panel.offset_right = -20
	panel.offset_top = 130
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	_help_box = VBoxContainer.new()
	_help_box.add_theme_constant_override(&"separation", 6)
	panel.add_child(_help_box)

	_help_box.add_child(UiStyle.heading("Training Arena", 26))
	_mode_label = UiStyle.label("", 16)
	_mode_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_box.add_child(_mode_label)
	_mode_keys_label = UiStyle.label("", 14, UiStyle.MUTED)
	_help_box.add_child(_mode_keys_label)

	_help_box.add_child(UiStyle.heading("Skills", 20))
	for skill: Dictionary in SKILLS:
		var row := UiStyle.label("", 16)
		_help_box.add_child(row)
		_skill_labels[skill.id] = row
		_set_row(row, skill.label, 0, skill.goal)

	_help_box.add_child(UiStyle.heading("Combos", 20))
	for combo in MoveLibrary.all_combos():
		if _combo_labels.has(combo.display_name):
			continue  # Riposte Flurry has a one-hit and a two-hit version.
		var row := UiStyle.label("[ ] %s: %s" % [combo.display_name, combo.describe_sequence()], 15)
		_help_box.add_child(row)
		_combo_labels[combo.display_name] = row

	# Controls go in their own panel at the bottom left.
	var controls_panel := UiStyle.panel(Color(0, 0, 0, 0.5), 14)
	controls_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_holder = VBoxContainer.new()
	controls_panel.add_child(_controls_holder)
	add_child(controls_panel)
	_show_controls()
	controls_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	controls_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help_box.visibility_changed.connect(func() -> void: controls_panel.visible = _help_box.visible)
