class_name StatusPill
extends HBoxContainer

## One icon + value pair in a status bar.

var value_label: Label


func _init(icon_id: String, color: Color, font_size: int = 15) -> void:
	add_theme_constant_override("separation", 5)
	add_child(UiIcons.make_icon(icon_id, 17.0, color))
	value_label = Label.new()
	value_label.add_theme_color_override("font_color", color)
	value_label.add_theme_font_size_override("font_size", font_size)
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(value_label)


func set_value(text: String) -> void:
	value_label.text = text
