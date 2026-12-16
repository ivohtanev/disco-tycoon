class_name NeonTheme
extends RefCounted

## Neon-noir UI palette and theme builder for the player-facing mode.
## Kept in code so the prototype needs no external theme resources.

const BG := Color("#05060d")
const PANEL := Color(0.055, 0.062, 0.125, 0.94)
const PANEL_LIGHT := Color(0.085, 0.095, 0.185, 0.96)
const BORDER := Color("#2c345a")
const TEXT := Color("#eef2ff")
const MUTED := Color("#94a3b8")
const CYAN := Color("#22d3ee")
const MAGENTA := Color("#f472b6")
const LIME := Color("#a3e635")
const GOLD := Color("#facc15")
const RED := Color("#fb7185")
const FONT_PATH := "res://assets/fonts/Chewy-Regular.ttf"

static var _font: Font = null


static func font() -> Font:
	if _font != null:
		return _font
	if not ResourceLoader.exists(FONT_PATH):
		_font = ThemeDB.fallback_font
		return _font
	var base := load(FONT_PATH) as Font
	if base == null:
		_font = ThemeDB.fallback_font
		return _font
	# Chewy ships a single rounded, playful weight, so no variation is needed.
	_font = base
	return _font


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = font()
	theme.default_font_size = 15

	var panel := _panel_style(PANEL, BORDER)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "Panel", panel)

	var normal := _button_style(PANEL_LIGHT, BORDER)
	var hover := _button_style(Color("#1b1b30"), CYAN)
	var pressed := _button_style(Color("#0d2b33"), CYAN)
	var disabled := _button_style(Color("#0c0c16"), Color("#1d1d33"))
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("disabled", "Button", disabled)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", CYAN)
	theme.set_color("font_pressed_color", "Button", CYAN)
	theme.set_color("font_disabled_color", "Button", Color("#4a4f61"))
	theme.set_font_size("font_size", "Button", 13)

	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_color", "RichTextLabel", TEXT)

	var scroll_bg := StyleBoxEmpty.new()
	theme.set_stylebox("panel", "ScrollContainer", scroll_bg)
	theme.set_stylebox("panel", "TabContainer", _panel_style(PANEL, BORDER))

	return theme


static func _panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 10
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style


static func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style
