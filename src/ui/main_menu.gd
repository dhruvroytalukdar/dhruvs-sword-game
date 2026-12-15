extends Control
## Title screen: local duel, training arena, settings and quit.
##
## Also suggests the training arena on first launch and the first time a
## keyboard or controller is used (see InputHub and Settings).

const VERSION_TEXT := "Prototype · step 1 of 4"

var _first_button: Button
var _menu: Control
var _settings: Control
var _prompt: Control
var _prompt_label: Label
var _prompt_go: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build()
	InputHub.device_first_used.connect(_on_device_first_used)
	if not Settings.launched_before:
		Settings.mark_launched()
		InputHub.pending_first_uses.clear()
		_show_prompt("Welcome! Before your first duel, learn blocking, parrying " +
				"and combos against a practice dummy in the training arena.")
	elif not InputHub.pending_first_uses.is_empty():
		var kind: StringName = InputHub.pending_first_uses.back()
		InputHub.pending_first_uses.clear()
		_show_prompt(_device_prompt_text(kind))
	else:
		_first_button.grab_focus.call_deferred()


func _on_device_first_used(kind: StringName) -> void:
	InputHub.pending_first_uses.erase(kind)
	if _prompt.visible:
		return  # Already suggesting training.
	_show_prompt(_device_prompt_text(kind))


func _device_prompt_text(kind: StringName) -> String:
	return "First time playing with %s? The controls are different, so try them out in the training arena." \
			% InputHub.device_label(kind)


func _show_prompt(text: String) -> void:
	_prompt_label.text = text
	_prompt.visible = true
	_menu.visible = false
	_settings.visible = false
	_prompt_go.grab_focus.call_deferred()


func _close_prompt() -> void:
	_prompt.visible = false
	_menu.visible = true
	_first_button.grab_focus.call_deferred()


func _open_settings() -> void:
	_menu.visible = false
	_settings.visible = true
	(_settings.find_child("Volume", true, false) as Control).grab_focus.call_deferred()


func _close_settings() -> void:
	_settings.visible = false
	_menu.visible = true
	_first_button.grab_focus.call_deferred()


# --- Building the screen -----------------------------------------------------

func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color(0.07, 0.06, 0.07)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var glow := ColorRect.new()
	glow.color = Color(0.55, 0.25, 0.1, 0.12)
	glow.anchor_top = 0.55
	glow.anchor_right = 1.0
	glow.anchor_bottom = 1.0
	add_child(glow)

	var center := UiStyle.centered()
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 18)
	center.add_child(column)

	var title := UiStyle.label("DHRUV'S SWORD GAME", 72, UiStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var subtitle := UiStyle.label("Read the blade. Parry. Strike back.", 22, UiStyle.ACCENT)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(subtitle)
	column.add_child(Control.new())

	_menu = _build_menu()
	column.add_child(_menu)
	_settings = _build_settings()
	column.add_child(_settings)
	_prompt = _build_prompt()
	column.add_child(_prompt)

	var version := UiStyle.label(VERSION_TEXT, 14, UiStyle.MUTED)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	add_child(version)


func _build_menu() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	box.alignment = BoxContainer.ALIGNMENT_CENTER

	var online := UiStyle.button("Play online (coming in step 2)", func() -> void: pass)
	online.disabled = true
	online.focus_mode = Control.FOCUS_NONE
	_first_button = UiStyle.button("Local duel (split screen)", Router.start_local_duel)

	for button: Button in [
		online,
		_first_button,
		UiStyle.button("Training arena", Router.start_training),
		UiStyle.button("Settings", _open_settings),
		UiStyle.button("Quit", Router.quit_game),
	]:
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.custom_minimum_size.x = 420
		box.add_child(button)
	return box


func _build_settings() -> Control:
	var panel := UiStyle.panel()
	panel.visible = false
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	panel.add_child(box)
	box.add_child(UiStyle.label("Settings", 32))

	box.add_child(UiStyle.label("Volume", 18, UiStyle.MUTED))
	var volume := HSlider.new()
	volume.name = "Volume"
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = Settings.master_volume
	volume.custom_minimum_size.x = 420
	volume.value_changed.connect(func(value: float) -> void:
		Settings.master_volume = value
		Settings.apply()
		Settings.save())
	box.add_child(volume)

	box.add_child(UiStyle.label("Mouse flick needed to change guard (smaller = more sensitive)", 18, UiStyle.MUTED))
	var flick := HSlider.new()
	flick.min_value = 10.0
	flick.max_value = 80.0
	flick.step = 2.0
	flick.value = Settings.mouse_flick_pixels
	flick.value_changed.connect(func(value: float) -> void:
		Settings.mouse_flick_pixels = value
		Settings.save())
	box.add_child(flick)

	var fullscreen := CheckButton.new()
	fullscreen.text = "Fullscreen"
	fullscreen.add_theme_font_size_override(&"font_size", 20)
	fullscreen.button_pressed = Settings.fullscreen
	fullscreen.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply()
		Settings.save())
	box.add_child(fullscreen)

	box.add_child(UiStyle.button("Show first-time tips again", func() -> void:
		Settings.reset_first_time_prompts()))
	box.add_child(UiStyle.button("Back", _close_settings))
	return panel


func _build_prompt() -> Control:
	var panel := UiStyle.panel(UiStyle.PANEL, 28)
	panel.visible = false
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 16)
	panel.add_child(box)
	box.add_child(UiStyle.label("Try the training arena?", 30, UiStyle.ACCENT))
	_prompt_label = UiStyle.label("", 20)
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt_label.custom_minimum_size.x = 560
	box.add_child(_prompt_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	box.add_child(row)
	_prompt_go = UiStyle.button("Go to training", Router.start_training)
	row.add_child(_prompt_go)
	row.add_child(UiStyle.button("Not now", _close_prompt))
	return panel
