class_name UiStyle
## Shared colours, fonts, the game-wide theme and small helpers for building
## UI in code, so every screen looks the same.
##
## The look is "steel and parchment": dark iron panels with thin gold edges,
## Cinzel lettering (Roman inscriptions) for titles and buttons, and Alegreya
## (a calligraphic book face) for text. See assets/fonts/LICENSE.txt.

const BACKGROUND := Color(0.05, 0.04, 0.035, 0.92)
const PANEL := Color(0.07, 0.055, 0.045, 0.9)
const TEXT := Color(0.95, 0.9, 0.8)
const MUTED := Color(0.7, 0.64, 0.55)
const ACCENT := Color(0.88, 0.66, 0.32)
const ACCENT_BRIGHT := Color(1.0, 0.84, 0.52)
const BLOOD := Color(0.6, 0.11, 0.09)
const HEALTH := Color(0.85, 0.2, 0.18)
const STAMINA := Color(0.95, 0.78, 0.25)
const DONE := Color(0.45, 0.85, 0.45)

## The game's title, the big banners in a match.
static var TITLE_FONT := _font("res://assets/fonts/CinzelDecorative-Black.ttf")
## Headings and buttons.
static var HEADING_FONT := _font("res://assets/fonts/Cinzel-Variable.ttf", 700)
## Everything else.
static var BODY_FONT := _font("res://assets/fonts/Alegreya-Variable.ttf", 500)


## The game's name, from the project settings (application/config/name), so
## renaming the game is one setting.
static func game_title() -> String:
	return ProjectSettings.get_setting("application/config/name", "Bladebound")


static func label(text: String, size: int = 20, color: Color = TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override(&"outline_size", 4 if size >= 24 else 0)
	if font != null:
		l.add_theme_font_override(&"font", font)
	return l


## A label in the heading face (Cinzel).
static func heading(text: String, size: int = 28, color: Color = ACCENT) -> Label:
	return label(text, size, color, HEADING_FONT)


## A label in the title face (Cinzel Decorative), with a soft shadow.
static func title(text: String, size: int = 72, color: Color = TEXT) -> Label:
	var l := label(text, size, color, TITLE_FONT)
	l.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override(&"shadow_offset_x", 0)
	l.add_theme_constant_override(&"shadow_offset_y", 4)
	l.add_theme_constant_override(&"outline_size", 8)
	return l


static func button(text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(320, 52)
	b.add_theme_font_size_override(&"font_size", 21)
	b.pressed.connect(func() -> void:
		Sfx.play(&"ui_click", -6.0, 0.0)
		on_pressed.call())
	b.focus_entered.connect(func() -> void: Sfx.play(&"ui_move", -12.0, 0.0))
	return b


static func panel(color: Color = PANEL, padding: int = 24) -> PanelContainer:
	var p := PanelContainer.new()
	var style := _box(color, Color(ACCENT, 0.35), 1, 4)
	style.set_content_margin_all(padding)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 12
	p.add_theme_stylebox_override(&"panel", style)
	return p


## A thin gold line that fades out at both ends, to separate sections.
static func divider(width: float = 420.0) -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gradient.colors = PackedColorArray([Color(ACCENT, 0.0), Color(ACCENT, 0.9), Color(ACCENT, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 1
	var line := TextureRect.new()
	line.texture = texture
	line.stretch_mode = TextureRect.STRETCH_SCALE
	line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	line.custom_minimum_size = Vector2(width, 2)
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return line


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


## The theme every screen uses ([Router] merges it into the default theme):
## fonts, and dark iron buttons, fields and lists with gold edges.
static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = BODY_FONT
	theme.default_font_size = 20

	# Buttons: dark iron; a gold edge on the left when pointed at.
	var normal := _box(Color(0.06, 0.045, 0.035, 0.78), Color(ACCENT, 0.22), 1, 3)
	var hover := _box(Color(0.17, 0.11, 0.06, 0.88), Color(ACCENT, 0.7), 1, 3)
	hover.border_width_left = 5
	var pressed := _box(Color(0.32, 0.17, 0.07, 0.92), ACCENT, 1, 3)
	pressed.border_width_left = 5
	var focus := _box(Color(0, 0, 0, 0), ACCENT_BRIGHT, 2, 3)
	focus.border_width_left = 5
	focus.draw_center = false
	var disabled := _box(Color(0.06, 0.05, 0.045, 0.45), Color(MUTED, 0.15), 1, 3)
	for type: StringName in [&"Button", &"OptionButton"]:
		theme.set_stylebox(&"normal", type, normal)
		theme.set_stylebox(&"hover", type, hover)
		theme.set_stylebox(&"pressed", type, pressed)
		theme.set_stylebox(&"hover_pressed", type, pressed)
		theme.set_stylebox(&"focus", type, focus)
		theme.set_stylebox(&"disabled", type, disabled)
		theme.set_font(&"font", type, HEADING_FONT)
		theme.set_color(&"font_color", type, TEXT)
		theme.set_color(&"font_hover_color", type, ACCENT_BRIGHT)
		theme.set_color(&"font_focus_color", type, ACCENT_BRIGHT)
		theme.set_color(&"font_pressed_color", type, Color.WHITE)
		theme.set_color(&"font_hover_pressed_color", type, Color.WHITE)
		theme.set_color(&"font_disabled_color", type, Color(MUTED, 0.5))
	theme.set_font(&"font", &"CheckButton", BODY_FONT)
	theme.set_color(&"font_hover_color", &"CheckButton", ACCENT_BRIGHT)
	theme.set_color(&"font_focus_color", &"CheckButton", ACCENT_BRIGHT)
	for style in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		theme.set_stylebox(style, &"CheckButton", StyleBoxEmpty.new())
	theme.set_stylebox(&"focus", &"CheckButton", focus)

	# Text fields.
	var field := _box(Color(0.03, 0.025, 0.02, 0.88), Color(ACCENT, 0.3), 1, 3)
	field.set_content_margin_all(10)
	var field_focus := _box(Color(0, 0, 0, 0), ACCENT_BRIGHT, 2, 3)
	field_focus.draw_center = false
	theme.set_stylebox(&"normal", &"LineEdit", field)
	theme.set_stylebox(&"read_only", &"LineEdit", field)
	theme.set_stylebox(&"focus", &"LineEdit", field_focus)
	theme.set_color(&"font_color", &"LineEdit", TEXT)
	theme.set_color(&"font_placeholder_color", &"LineEdit", Color(MUTED, 0.65))
	theme.set_color(&"caret_color", &"LineEdit", ACCENT_BRIGHT)
	theme.set_color(&"selection_color", &"LineEdit", Color(ACCENT, 0.35))

	# Drop-down lists.
	var popup := _box(Color(0.06, 0.045, 0.035, 0.97), Color(ACCENT, 0.45), 1, 3)
	popup.set_content_margin_all(6)
	theme.set_stylebox(&"panel", &"PopupMenu", popup)
	theme.set_stylebox(&"hover", &"PopupMenu", _box(Color(ACCENT, 0.25), Color(0, 0, 0, 0), 0, 2))
	theme.set_color(&"font_color", &"PopupMenu", TEXT)
	theme.set_color(&"font_hover_color", &"PopupMenu", ACCENT_BRIGHT)
	theme.set_font(&"font", &"PopupMenu", BODY_FONT)
	theme.set_font_size(&"font_size", &"PopupMenu", 20)

	# Sliders: a gold groove.
	var groove := _box(Color(0.02, 0.015, 0.01, 0.9), Color(ACCENT, 0.3), 1, 3)
	groove.content_margin_top = 3
	groove.content_margin_bottom = 3
	var filled := _box(Color(ACCENT, 0.8), Color(0, 0, 0, 0), 0, 3)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	theme.set_stylebox(&"slider", &"HSlider", groove)
	theme.set_stylebox(&"grabber_area", &"HSlider", filled)
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", filled)

	theme.set_stylebox(&"panel", &"PanelContainer", panel().get_theme_stylebox(&"panel"))
	theme.set_color(&"font_color", &"Label", TEXT)
	return theme


static func _box(fill: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


## Loads a font, at [param weight] if it is a variable font.
static func _font(path: String, weight: int = 0) -> Font:
	var file: Font = load(path)
	if weight == 0:
		return file
	var variation := FontVariation.new()
	variation.base_font = file
	variation.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return variation
