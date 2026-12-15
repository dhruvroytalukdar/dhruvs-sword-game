class_name ResultsScreen
extends CanvasLayer
## Shown when a match ends: the winner, both players' stats, and buttons to
## play again or go back to the main menu.

var _root: Control
var _content: VBoxContainer


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = ColorRect.new()
	(_root as ColorRect).color = Color(0, 0, 0, 0.55)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var center := UiStyle.centered()
	_root.add_child(center)
	var panel := UiStyle.panel()
	center.add_child(panel)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override(&"separation", 16)
	panel.add_child(_content)


func show_results(winner: int, stats: Array[MatchStats], fighters: Array[Fighter]) -> void:
	for child in _content.get_children():
		child.queue_free()

	var title := UiStyle.label("Player %d wins!" % (winner + 1), 48, UiStyle.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(title)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override(&"separation", 60)
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_child(columns)
	for i in stats.size():
		var column := VBoxContainer.new()
		column.add_child(UiStyle.label("Player %d · %s" % [i + 1, fighters[i].profile.display_name], 22))
		column.add_child(UiStyle.table(stats[i].rows()))
		columns.add_child(column)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override(&"separation", 20)
	_content.add_child(buttons)
	var rematch := UiStyle.button("Rematch", Router.restart_match)
	buttons.add_child(rematch)
	buttons.add_child(UiStyle.button("Main menu", Router.go_to_main_menu))

	_root.visible = true
	rematch.grab_focus.call_deferred()
