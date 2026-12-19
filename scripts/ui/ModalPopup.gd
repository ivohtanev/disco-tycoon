class_name ModalPopup
extends PopupPanel

## Reusable large modal built on Godot's PopupPanel (an embedded Window).
## It provides a title row with an icon and a close button, and hosts any
## Control as its body. Panels inside get the more readable default font.

var body: Control
var _title_label: Label


func _init() -> void:
	exclusive = true
	transient = true
	min_size = Vector2i(560, 380)
	var modal_theme := Theme.new()
	modal_theme.default_font = ThemeDB.fallback_font
	modal_theme.default_font_size = 15
	theme = modal_theme
	add_theme_stylebox_override("panel", _panel_style())
	close_requested.connect(hide)


func configure(title: String, icon_id: String, content: Control) -> ModalPopup:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	box.add_child(header)
	header.add_child(UiIcons.make_icon(icon_id, 24.0, NeonTheme.CYAN))

	_title_label = Label.new()
	_title_label.text = title
	_title_label.add_theme_font_override("font", NeonTheme.font())
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", NeonTheme.CYAN)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)

	var close := Button.new()
	close.icon = UiIcons.get_icon("close")
	close.flat = true
	close.expand_icon = true
	close.custom_minimum_size = Vector2(36, 32)
	close.tooltip_text = "Close"
	close.pressed.connect(hide)
	header.add_child(close)

	body = content
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	return self


func open(ratio: float = 0.82) -> void:
	popup_centered_ratio(ratio)


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.03, 0.055, 0.98)
	style.border_color = Color(0.16, 0.22, 0.34, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	style.shadow_size = 24
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style
