class_name Hud
extends CanvasLayer
## In-match overlay: health and stamina for both players, rounds won,
## banners ("Round 1", "Fight!"), combo callouts, flashes and short notices.

var _fighters: Array[Fighter] = []
var _health_bars: Array[ProgressBar] = []
var _stamina_bars: Array[ProgressBar] = []
var _exhausted_labels: Array[Label] = []
var _round_labels: Array[Label] = []
var _callouts: Array[Label] = []
var _callout_tweens: Array[Tween] = [null, null]
var _banner: Label
var _banner_tween: Tween
var _flash: ColorRect
var _flash_tween: Tween
var _toast: Label
var _toast_tween: Tween


## [param titles] name each player's panel. [param split_screen] lays the
## callouts out over each player's half of the screen; [param show_rounds]
## adds the rounds-won counters (not in training).
func setup(fighters: Array[Fighter], titles: Array[String], split_screen: bool, show_rounds: bool) -> void:
	layer = 1
	_fighters = fighters
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	root.add_child(_flash)

	for i in fighters.size():
		root.add_child(_build_player_panel(i, titles[i], show_rounds))
		root.add_child(_build_callout(i, split_screen))
	set_round_wins(0, 0)

	_banner = UiStyle.title("", 64, UiStyle.TEXT)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.anchor_left = 0.0
	_banner.anchor_right = 1.0
	_banner.offset_top = 150
	_banner.modulate.a = 0.0
	root.add_child(_banner)

	_toast = UiStyle.label("", 22, UiStyle.TEXT)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_top = -70
	_toast.modulate.a = 0.0
	root.add_child(_toast)

	if split_screen:
		var divider := ColorRect.new()
		divider.color = Color(0, 0, 0, 1)
		divider.anchor_left = 0.5
		divider.anchor_right = 0.5
		divider.anchor_bottom = 1.0
		divider.offset_left = -2
		divider.offset_right = 2
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(divider)


func _process(_delta: float) -> void:
	for i in _fighters.size():
		var f := _fighters[i]
		_health_bars[i].max_value = f.profile.max_health
		_health_bars[i].value = f.health
		_stamina_bars[i].max_value = f.tuning.max_stamina
		_stamina_bars[i].value = f.stamina
		_exhausted_labels[i].visible = f.is_exhausted()


func set_round_wins(p1: int, p2: int) -> void:
	var wins := [p1, p2]
	for i in _round_labels.size():
		_round_labels[i].text = "Rounds won: %d" % wins[i]


func show_banner(text: String, seconds: float) -> void:
	_banner.text = text
	_banner.modulate.a = 1.0
	if _banner_tween:
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_interval(seconds)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.3)


## Big text over one player's half of the screen, e.g. a combo name.
func show_callout(player_index: int, text: String) -> void:
	var callout := _callouts[player_index]
	callout.text = text
	callout.modulate.a = 1.0
	if _callout_tweens[player_index]:
		_callout_tweens[player_index].kill()
	var tween := create_tween()
	tween.tween_interval(0.9)
	tween.tween_property(callout, "modulate:a", 0.0, 0.4)
	_callout_tweens[player_index] = tween


func flash(color: Color, seconds: float) -> void:
	_flash.color = color
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash, "color:a", 0.0, seconds)


func toast(text: String, seconds: float) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(seconds)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


func _build_player_panel(index: int, title: String, show_rounds: bool) -> Control:
	var panel := UiStyle.panel(Color(0, 0, 0, 0.45), 12)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	panel.add_child(box)

	box.add_child(UiStyle.heading(title, 20, UiStyle.TEXT))
	var health := UiStyle.bar(UiStyle.HEALTH, 380, 22)
	box.add_child(health)
	_health_bars.append(health)
	var stamina := UiStyle.bar(UiStyle.STAMINA, 380, 10)
	box.add_child(stamina)
	_stamina_bars.append(stamina)

	var row := HBoxContainer.new()
	box.add_child(row)
	var rounds := UiStyle.label("", 16, UiStyle.MUTED)
	rounds.visible = show_rounds
	rounds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rounds)
	_round_labels.append(rounds)
	var exhausted := UiStyle.label("EXHAUSTED", 16, UiStyle.STAMINA)
	exhausted.visible = false
	row.add_child(exhausted)
	_exhausted_labels.append(exhausted)

	var preset := Control.PRESET_TOP_LEFT if index == 0 else Control.PRESET_TOP_RIGHT
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 20)
	if index == 1:
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	return panel


func _build_callout(index: int, split_screen: bool) -> Label:
	var callout := UiStyle.heading("", 44, UiStyle.ACCENT)
	callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if split_screen:
		callout.anchor_left = 0.5 * index
		callout.anchor_right = 0.5 * index + 0.5
		callout.anchor_top = 0.3
	else:
		callout.anchor_left = 0.0
		callout.anchor_right = 1.0
		callout.anchor_top = 0.3 if index == 0 else 0.4
	callout.anchor_bottom = callout.anchor_top
	callout.modulate.a = 0.0
	_callouts.append(callout)
	return callout
