class_name MainMenu
extends Control
## Title screen: online play, local duel, training arena, settings and quit.
##
## Also suggests the training arena on first launch and the first time a
## keyboard or controller is used (see InputHub and Settings).

const VERSION_TEXT := "Prototype v0.4.2"
const TAGLINE := "Read the blade. Parry. Strike back."

var _first_button: Button
var _menu: Control
var _settings: Control
var _prompt: Control
var _prompt_label: Label
var _prompt_go: Button
var _pad_report: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Music.play_menu()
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


func _process(_delta: float) -> void:
	if _settings.visible:
		_pad_report.text = InputHub.pad_report()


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
	add_child(MenuBackdrop.new())
	add_child(shade())

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override(&"margin_left", 96)
	margin.add_theme_constant_override(&"margin_top", 72)
	margin.add_theme_constant_override(&"margin_bottom", 56)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 14)
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(column)

	column.add_child(UiStyle.title(UiStyle.game_title().to_upper(), 92))
	column.add_child(UiStyle.divider(520))
	column.add_child(UiStyle.label(TAGLINE, 24, UiStyle.ACCENT))
	var gap := Control.new()
	gap.custom_minimum_size.y = 28
	column.add_child(gap)

	_menu = _build_menu()
	column.add_child(_menu)
	_settings = _build_settings()
	column.add_child(_settings)
	_prompt = _build_prompt()
	column.add_child(_prompt)

	var version := UiStyle.label(VERSION_TEXT, 15, UiStyle.MUTED)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	add_child(version)


## Darkens the left side of the screen so a menu reads over the scene.
static func shade() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.62])
	gradient.colors = PackedColorArray([Color(0.02, 0.015, 0.01, 0.92), Color(0.02, 0.015, 0.01, 0.75), Color(0.02, 0.015, 0.01, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 512
	texture.height = 4
	var shade := TextureRect.new()
	shade.texture = texture
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return shade


func _build_menu() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 10)

	var hint := UiStyle.label("", 19, UiStyle.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(460, 56)

	_first_button = UiStyle.button("Play online", Router.go_to_online_lobby)
	var items := [
		[_first_button, "Duel a friend on another network, with a room code or an IP address."],
		[UiStyle.button("Local duel", Router.start_local_duel), "Two players on one screen: keyboard and mouse against a controller."],
		[UiStyle.button("Training arena", Router.start_training), "Learn to block, parry and chain combos against a practice dummy."],
		[UiStyle.button("Settings", _open_settings), "Volume, music, mouse sensitivity and fullscreen."],
		[UiStyle.button("Quit", Router.quit_game), "Lay down your sword for today."],
	]
	for item: Array in items:
		var button: Button = item[0]
		var text: String = item[1]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		button.custom_minimum_size = Vector2(400, 54)
		button.add_theme_font_size_override(&"font_size", 24)
		button.focus_entered.connect(func() -> void: hint.text = text)
		button.mouse_entered.connect(func() -> void: button.grab_focus())
		box.add_child(button)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	box.add_child(hint)
	return box


func _build_settings() -> Control:
	var panel := UiStyle.panel()
	panel.visible = false
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	# Two columns: the settings on the left, controllers and credits on the right.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 40)
	panel.add_child(columns)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 12)
	columns.add_child(box)
	var side := VBoxContainer.new()
	side.add_theme_constant_override(&"separation", 10)
	side.custom_minimum_size.x = 400
	columns.add_child(side)
	box.add_child(UiStyle.heading("Settings", 32))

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

	box.add_child(UiStyle.label("Music", 18, UiStyle.MUTED))
	var music := HSlider.new()
	music.min_value = 0.0
	music.max_value = 1.0
	music.step = 0.05
	music.value = Settings.music_volume
	music.value_changed.connect(func(value: float) -> void:
		Settings.music_volume = value
		Settings.save())
	box.add_child(music)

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

	# Live readings of each controller, so a drifting stick or a device that
	# isn't really a controller is easy to spot.
	side.add_child(UiStyle.heading("Controllers", 24))
	_pad_report = UiStyle.label("", 15, UiStyle.TEXT)
	_pad_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pad_report.custom_minimum_size.x = 400
	side.add_child(_pad_report)
	var pad_hint := UiStyle.label("With the sticks and triggers let go, each value should be about 0.00.", 14, UiStyle.MUTED)
	pad_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(pad_hint)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(spacer)
	var credits := UiStyle.label(Music.CREDITS, 14, UiStyle.MUTED)
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(credits)

	box.add_child(UiStyle.button("Show first-time tips again", func() -> void:
		Settings.reset_first_time_prompts()))
	box.add_child(UiStyle.button("Back", _close_settings))
	return panel


func _build_prompt() -> Control:
	var panel := UiStyle.panel(UiStyle.PANEL, 28)
	panel.visible = false
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 16)
	panel.add_child(box)
	box.add_child(UiStyle.heading("Try the training arena?", 30))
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
