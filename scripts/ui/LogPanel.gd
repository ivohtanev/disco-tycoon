class_name LogPanel
extends Control

## Decision/event log viewer with category and entity filters. Rendering is
## throttled and only the tail of the filtered log is formatted.

const REFRESH_INTERVAL := 0.3
const MAX_VISIBLE_ENTRIES := 250

const CATEGORY_COLORS := {
	"arrival": "#7dd3fc",
	"guest": "#c4f07a",
	"seating": "#f7b267",
	"service": "#a7f3d0",
	"orders": "#fca5a5",
	"bar": "#93c5fd",
	"economy": "#fde68a",
	"popularity": "#f0abfc",
	"dj": "#c4b5fd",
	"simulation": "#e2e8f0",
	"config": "#94a3b8",
	"pathfinding": "#fdba74",
}

var controller: Node
var category_option: OptionButton
var entity_spin: SpinBox
var autoscroll_check: CheckBox
var text_label: RichTextLabel
var refresh_timer: Timer

var _known_categories: Array[String] = []


func _ready() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 6)
	vbox.add_child(filter_row)

	var category_label := Label.new()
	category_label.text = "Category"
	category_label.add_theme_font_size_override("font_size", 11)
	filter_row.add_child(category_label)

	category_option = OptionButton.new()
	category_option.add_item("All")
	category_option.custom_minimum_size = Vector2(140, 0)
	category_option.item_selected.connect(func(_index: int) -> void: _refresh_log())
	filter_row.add_child(category_option)

	var entity_label := Label.new()
	entity_label.text = "Entity ID"
	entity_label.add_theme_font_size_override("font_size", 11)
	filter_row.add_child(entity_label)

	entity_spin = SpinBox.new()
	entity_spin.min_value = -1
	entity_spin.max_value = 999999
	entity_spin.step = 1
	entity_spin.value = -1
	entity_spin.tooltip_text = "-1 shows every entity."
	entity_spin.custom_minimum_size = Vector2(84, 0)
	entity_spin.value_changed.connect(func(_value: float) -> void: _refresh_log())
	filter_row.add_child(entity_spin)

	autoscroll_check = CheckBox.new()
	autoscroll_check.text = "Follow newest"
	autoscroll_check.button_pressed = true
	autoscroll_check.add_theme_font_size_override("font_size", 11)
	autoscroll_check.toggled.connect(func(pressed: bool) -> void:
		if text_label != null:
			text_label.scroll_following = pressed
	)
	filter_row.add_child(autoscroll_check)

	var count_label := Label.new()
	count_label.text = "Decision log is capped by the debug settings."
	count_label.add_theme_font_size_override("font_size", 10)
	count_label.modulate = Color(0.65, 0.7, 0.8)
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filter_row.add_child(count_label)

	text_label = RichTextLabel.new()
	text_label.bbcode_enabled = true
	text_label.scroll_following = true
	text_label.selection_enabled = true
	text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_label.add_theme_font_size_override("normal_font_size", 11)
	vbox.add_child(text_label)

	refresh_timer = Timer.new()
	refresh_timer.wait_time = REFRESH_INTERVAL
	refresh_timer.one_shot = true
	refresh_timer.timeout.connect(_refresh_log)
	add_child(refresh_timer)


func setup(developer_controller: Node) -> void:
	controller = developer_controller
	var simulation: SimulationController = controller.get_simulation() if controller != null else null
	if simulation != null and simulation.logger != null:
		if not simulation.logger.entry_added.is_connected(_on_log_entry):
			simulation.logger.entry_added.connect(_on_log_entry)
		if not simulation.logger.log_reset.is_connected(_on_log_reset):
			simulation.logger.log_reset.connect(_on_log_reset)
	_refresh_log()


func _on_log_entry(_entry: Dictionary) -> void:
	if refresh_timer.is_stopped():
		refresh_timer.start()


func _on_log_reset() -> void:
	_refresh_log()


func _refresh_log() -> void:
	if controller == null or text_label == null:
		return
	var simulation: SimulationController = controller.get_simulation()
	if simulation == null:
		return
	var logger: DecisionLogger = simulation.logger
	_update_categories(logger.get_categories())
	var category := ""
	if category_option.selected > 0:
		category = category_option.get_item_text(category_option.selected)
	var entity_id := int(entity_spin.value)
	var filtered := logger.get_entries(category, entity_id)
	var start := maxi(0, filtered.size() - MAX_VISIBLE_ENTRIES)
	var lines: Array[String] = []
	for i in range(start, filtered.size()):
		var entry: Dictionary = filtered[i]
		var category_name := str(entry["category"])
		var color := str(CATEGORY_COLORS.get(category_name, "#cbd5e1"))
		var data: Dictionary = entry["data"]
		var data_text := ""
		if not data.is_empty():
			data_text = "  [color=#94a3b8]%s[/color]" % _format_data(data)
		lines.append("[color=#64748b]%s[/color] [color=%s]%-11s[/color] [color=#e2e8f0]%s #%d[/color] %s%s" % [
			logger.format_time(float(entry["time"])),
			color,
			category_name,
			str(entry["entity_type"]),
			int(entry["entity_id"]),
			str(entry["message"]),
			data_text,
		])
	if lines.is_empty():
		text_label.text = "[color=#94a3b8]No matching log entries yet.[/color]"
	else:
		text_label.text = "\n".join(lines)
	text_label.scroll_following = autoscroll_check.button_pressed


func _update_categories(categories: Array[String]) -> void:
	if categories == _known_categories:
		return
	var selected := category_option.get_item_text(category_option.selected) if category_option.selected >= 0 else "All"
	_known_categories = categories
	category_option.clear()
	category_option.add_item("All")
	for category in categories:
		category_option.add_item(category)
	for i in category_option.item_count:
		if category_option.get_item_text(i) == selected:
			category_option.select(i)
			return
	category_option.select(0)


func _format_data(data: Dictionary) -> String:
	var parts: Array[String] = []
	for key in data.keys():
		var value: Variant = data[key]
		if value is float:
			parts.append("%s=%.2f" % [str(key), value])
		elif value is Array:
			parts.append("%s=[%d items]" % [str(key), (value as Array).size()])
		elif value is Dictionary:
			parts.append("%s={%d fields}" % [str(key), (value as Dictionary).size()])
		else:
			parts.append("%s=%s" % [str(key), str(value)])
	return ", ".join(parts)
