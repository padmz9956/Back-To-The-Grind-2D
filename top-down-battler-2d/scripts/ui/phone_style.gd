extends RefCounted

## Accent styles shared by the phone's app pages and the GPS map. Each takes the
## colour of the app it belongs to, so rows and cards carry that colour while
## the text stays light on a dark background.

const DEFAULT_ACCENT := Color(0.56, 0.49, 0.9)
const ROW_DARK := Color(0.1, 0.09, 0.19)
const PANEL_DARK := Color(0.15, 0.13, 0.28, 0.9)

static func apply_row(button: Button, colour: Color) -> void:
	button.add_theme_stylebox_override("normal", row_style(colour, false))
	var active := row_style(colour, true)
	for state in [&"hover", &"pressed", &"focus"]:
		button.add_theme_stylebox_override(state, active)

static func row_style(colour: Color, active: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = ROW_DARK.lerp(colour, 0.28 if active else 0.14)
	style.border_color = colour.lightened(0.25) if active else Color(colour, 0.5)
	style.set_border_width_all(2 if active else 1)
	style.border_width_left = 4 if active else 3
	style.set_corner_radius_all(9)
	return style

static func card_style(colour: Color) -> StyleBoxFlat:
	var style := _box()
	style.bg_color = PANEL_DARK.lerp(colour, 0.2)
	style.border_color = Color(colour, 0.7)
	style.set_border_width_all(1)
	style.border_width_left = 3
	style.set_corner_radius_all(12)
	return style

static func field_style(colour: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.content_margin_left = 7.0
	style.content_margin_top = 1.0
	style.content_margin_right = 7.0
	style.content_margin_bottom = 1.0
	style.bg_color = ROW_DARK.lerp(colour, 0.14)
	style.border_color = Color(colour, 0.6)
	style.set_border_width_all(1)
	style.set_corner_radius_all(11)
	return style

static func banner_style(colour: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.content_margin_left = 8.0
	style.content_margin_top = 6.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 6.0
	style.bg_color = PANEL_DARK.lerp(colour, 0.3)
	style.border_color = Color(colour, 0.85)
	style.set_border_width_all(1)
	style.border_width_left = 4
	style.set_corner_radius_all(12)
	return style

static func bubble_style(colour: Color, mine: bool) -> StyleBoxFlat:
	var style := _box()
	style.set_corner_radius_all(10)
	if mine:
		style.bg_color = colour.darkened(0.32)
		style.corner_radius_top_right = 4
	else:
		style.bg_color = PANEL_DARK.lerp(colour, 0.15)
		style.border_color = Color(colour, 0.5)
		style.set_border_width_all(1)
		style.corner_radius_top_left = 4
	return style

static func _box() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.content_margin_left = 8.0
	style.content_margin_top = 5.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 5.0
	return style
