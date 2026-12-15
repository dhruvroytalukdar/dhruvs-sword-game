class_name UiStyle
## Shared colours, fonts sizes and small helpers for building UI in code, so
## every screen looks the same.

const BACKGROUND := Color(0.06, 0.06, 0.08, 0.92)
const PANEL := Color(0.1, 0.1, 0.13, 0.88)
const TEXT := Color(0.95, 0.93, 0.88)
const MUTED := Color(0.7, 0.68, 0.64)
const ACCENT := Color(0.95, 0.65, 0.25)
const HEALTH := Color(0.85, 0.2, 0.18)
const STAMINA := Color(0.95, 0.78, 0.25)
const DONE := Color(0.45, 0.85, 0.45)


static func label(text: String, size: int = 20, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override(&"outline_size", 4 if size >= 24 else 0)
	return l


static func button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 52)
	b.add_theme_font_size_override(&"font_size", 22)
	b.pressed.connect(func() -> void:
		Sfx.play(&"ui_click", -6.0, 0.0)
		on_pressed.call())
	b.focus_entered.connect(func() -> void: Sfx.play(&"ui_move", -12.0, 0.0))
	return b


static func panel(color: Color = PANEL, padding: int = 24) -> PanelContainer:
	var p := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(10)
	style.set_content_margin_all(padding)
	p.add_theme_stylebox_override(&"panel", style)
	return p


static func bar(fill: Color, width: float, height: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(width, height)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(4)
	b.add_theme_stylebox_override(&"background", bg)
	b.add_theme_stylebox_override(&"fill", fg)
	return b


## A full-screen container that centres its child.
static func centered() -> CenterContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	return c


## A two-column table of [label, value] rows.
static func table(rows: Array, size: int = 18) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 28)
	grid.add_theme_constant_override(&"v_separation", 6)
	for row: Array in rows:
		grid.add_child(label(row[0], size, MUTED))
		grid.add_child(label(row[1], size, TEXT))
	return grid
