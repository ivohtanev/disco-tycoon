class_name SettingsPanel
extends VBoxContainer

## Data-driven Developer Mode settings UI. Every control is generated from
## ConfigSchema; segment editors are generated from the segment array.

var config: ConfigManager
var controller: Node

var tabs: TabContainer
var controls: Dictionary = {}
var segment_container: VBoxContainer
var profile_name_edit: LineEdit
var profile_option: OptionButton
var status_label: Label
var export_dialog: FileDialog
var import_dialog: FileDialog

var _refreshing := false
var _segment_ui_updating := false
var _current_segment_panel: VBoxContainer


func _ready() -> void:
	pass


func setup(config_manager: ConfigManager, developer_controller: Node) -> void:
	config = config_manager
	controller = developer_controller
	add_theme_constant_override("separation", 6)
	_build_profile_bar()
	_build_tabs()
	config.value_changed.connect(_on_config_value_changed)
	config.segments_changed.connect(_on_segments_changed)
	_refresh_profile_list()
	refresh_all()
	_set_status("Settings ready.")


func _build_profile_bar() -> void:
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)

	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = "Profile"
	label.custom_minimum_size = Vector2(56, 0)
	row.add_child(label)
	profile_name_edit = LineEdit.new()
	profile_name_edit.text = "default"
	profile_name_edit.placeholder_text = "profile name"
	profile_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_name_edit.custom_minimum_size = Vector2(120, 0)
	row.add_child(profile_name_edit)
	row.add_child(_button("Save", _on_save_pressed))
	row.add_child(_button("Save As", _on_save_as_pressed))

	var row2 := HBoxContainer.new()
	box.add_child(row2)
	profile_option = OptionButton.new()
	profile_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_option.custom_minimum_size = Vector2(140, 0)
	row2.add_child(profile_option)
	row2.add_child(_button("Load", _on_load_pressed))
	row2.add_child(_button("Refresh", _refresh_profile_list))
	row2.add_child(_button("Export", _on_export_pressed))
	row2.add_child(_button("Import", _on_import_pressed))
	row2.add_child(_button("Reset All", _on_reset_all_pressed))

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 11)
	status_label.modulate = Color(0.75, 0.85, 0.95)
	status_label.text = ""
	box.add_child(status_label)

	export_dialog = FileDialog.new()
	export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	export_dialog.filters = PackedStringArray(["*.json ; JSON profiles"])
	export_dialog.current_dir = ProjectSettings.globalize_path("user://exports")
	export_dialog.file_selected.connect(_on_export_file_selected)
	add_child(export_dialog)

	import_dialog = FileDialog.new()
	import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	import_dialog.filters = PackedStringArray(["*.json ; JSON profiles"])
	import_dialog.current_dir = ProjectSettings.globalize_path("user://developer_profiles")
	import_dialog.file_selected.connect(_on_import_file_selected)
	add_child(import_dialog)


func _build_tabs() -> void:
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)
	for category in ConfigSchema.get_categories():
		var scroll := ScrollContainer.new()
		scroll.name = str(category["name"])
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 4)
		scroll.add_child(box)

		var header := HBoxContainer.new()
		box.add_child(header)
		var title := Label.new()
		title.text = str(category["name"])
		title.add_theme_font_size_override("font_size", 15)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(title)
		var category_id := str(category["id"])
		header.add_child(_button("Reset Section", func() -> void: _on_reset_section(category_id)))

		for param in ConfigSchema.get_category_params(category_id):
			box.add_child(_build_param_row(param))

		if category_id == "segments":
			segment_container = VBoxContainer.new()
			segment_container.add_theme_constant_override("separation", 6)
			box.add_child(segment_container)
			var add_button := _button("Add Segment", _on_add_segment)
			box.add_child(add_button)
			_rebuild_segments()


func _build_param_row(param: Dictionary) -> Control:
	var id: String = param["id"]
	var type_id: String = param["type"]
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var tooltip := "%s\n\nApply: %s" % [str(param["description"]), str(param["scope"])]

	if type_id == "bool":
		var check := CheckBox.new()
		check.text = str(param["name"])
		check.button_pressed = config.get_bool(id)
		check.tooltip_text = tooltip
		check.add_theme_font_size_override("font_size", 12)
		check.toggled.connect(func(pressed: bool) -> void:
			if _refreshing:
				return
			config.set_value(id, pressed)
		)
		row.add_child(check)
		controls[id] = {"kind": "bool", "node": check}
		return row

	var header := HBoxContainer.new()
	row.add_child(header)
	var name_label := Label.new()
	name_label.text = str(param["name"])
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 12)
	name_label.tooltip_text = tooltip
	header.add_child(name_label)
	var value_label := Label.new()
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.custom_minimum_size = Vector2(126, 0)
	value_label.add_theme_font_size_override("font_size", 11)
	value_label.modulate = Color(0.85, 0.92, 1.0)
	header.add_child(value_label)

	if type_id == "float":
		var slider := HSlider.new()
		slider.min_value = float(param["min"])
		slider.max_value = float(param["max"])
		slider.step = float(param["step"])
		slider.value = config.get_float(id)
		slider.tooltip_text = tooltip
		slider.custom_minimum_size = Vector2(80, 18)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slider)
		value_label.text = _describe_value(slider.value, param)
		slider.value_changed.connect(func(value: float) -> void:
			if _refreshing:
				return
			config.set_value(id, value)
			value_label.text = _describe_value(value, param)
		)
		controls[id] = {"kind": "float", "node": slider, "label": value_label, "param": param}
	else:
		var spin := SpinBox.new()
		spin.min_value = float(param["min"])
		spin.max_value = float(param["max"])
		spin.step = maxf(1.0, float(param["step"]))
		spin.allow_greater = false
		spin.allow_lesser = false
		spin.value = config.get_int(id)
		spin.tooltip_text = tooltip
		spin.custom_minimum_size = Vector2(130, 0)
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.remove_child(value_label)
		value_label.free()
		row.add_child(spin)
		spin.value_changed.connect(func(value: float) -> void:
			if _refreshing:
				return
			config.set_value(id, int(value))
		)
		controls[id] = {"kind": "int", "node": spin, "param": param}
	return row


func _describe_value(value: float, param: Dictionary) -> String:
	var text := ""
	var unit := str(param["unit"])
	if unit == "%":
		text = "%d%%" % roundi(value)
	elif unit.is_empty():
		text = _trim_number(value)
	else:
		text = "%s %s" % [_trim_number(value), unit]
	var bound_text := "[%s]" % _format_range(param)
	return "%s  %s" % [text, bound_text]


func _format_range(param: Dictionary) -> String:
	var min_value: Variant = param["min"]
	var max_value: Variant = param["max"]
	if str(param["unit"]) == "%":
		return "%d-%d%%" % [roundi(float(min_value)), roundi(float(max_value))]
	return "%s-%s" % [_trim_number(float(min_value)), _trim_number(float(max_value))]


func _trim_number(value: float) -> String:
	if absf(value - roundf(value)) < 0.0001:
		return str(int(roundi(value)))
	return String.num(value, 2)


func _format_seconds(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d" % [int(total / 60), total % 60]


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 11)
	button.pressed.connect(callback)
	return button


# --- Params refresh ---------------------------------------------------------

func refresh_all() -> void:
	_refresh_params()
	_rebuild_segments()
	_refresh_profile_list()


func _refresh_params() -> void:
	_refreshing = true
	for id in controls.keys():
		var entry: Dictionary = controls[id]
		var param: Dictionary = entry.get("param", config.get_param_def(id))
		match entry["kind"]:
			"bool":
				(entry["node"] as CheckBox).set_pressed_no_signal(config.get_bool(id))
			"float":
				var slider := entry["node"] as HSlider
				slider.set_value_no_signal(config.get_float(id))
				(entry["label"] as Label).text = _describe_value(config.get_float(id), param)
			"int":
				(entry["node"] as SpinBox).set_value_no_signal(config.get_int(id))
	_refreshing = false


func _on_config_value_changed(id: String, _value: Variant) -> void:
	if not controls.has(id):
		return
	_refreshing = true
	var entry: Dictionary = controls[id]
	match entry["kind"]:
		"bool":
			(entry["node"] as CheckBox).set_pressed_no_signal(config.get_bool(id))
		"float":
			var slider := entry["node"] as HSlider
			slider.set_value_no_signal(config.get_float(id))
			(entry["label"] as Label).text = _describe_value(config.get_float(id), entry["param"])
		"int":
			(entry["node"] as SpinBox).set_value_no_signal(config.get_int(id))
	_refreshing = false


func _on_reset_section(category_id: String) -> void:
	config.reset_section(category_id)
	_refresh_params()
	if category_id == "segments":
		_rebuild_segments()
	_set_status("Reset section: %s" % category_id)


func _on_reset_all_pressed() -> void:
	config.reset_all()
	refresh_all()
	_set_status("All settings reset to defaults. Simulation reset is recommended.")


# --- Segment editors --------------------------------------------------------

func _rebuild_segments() -> void:
	if segment_container == null or config == null:
		return
	_segment_ui_updating = true
	for child in segment_container.get_children():
		child.free()
	for segment in config.get_segments():
		segment_container.add_child(_build_segment_editor(segment))
	_segment_ui_updating = false


func _build_segment_editor(segment: Dictionary) -> Control:
	var segment_id := str(segment.get("id", ""))
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	panel.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	var name_edit := LineEdit.new()
	name_edit.text = str(segment.get("name", segment_id))
	name_edit.custom_minimum_size = Vector2(120, 0)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.tooltip_text = "Segment display name"
	name_edit.focus_exited.connect(func() -> void:
		if _segment_ui_updating:
			return
		_segment_ui_updating = true
		config.set_segment_value(segment_id, "name", name_edit.text)
		_segment_ui_updating = false
	)
	header.add_child(name_edit)

	var color_picker := ColorPickerButton.new()
	color_picker.color = Color(str(segment.get("color", "#94a3b8")))
	color_picker.custom_minimum_size = Vector2(52, 24)
	color_picker.tooltip_text = "Segment debug color"
	color_picker.color_changed.connect(func(color: Color) -> void:
		if _segment_ui_updating:
			return
		_segment_ui_updating = true
		config.set_segment_value(segment_id, "color", color.to_html(false))
		_segment_ui_updating = false
	)
	header.add_child(color_picker)

	var special_check := CheckBox.new()
	special_check.text = "Special"
	special_check.add_theme_font_size_override("font_size", 11)
	special_check.button_pressed = bool(segment.get("special", false))
	special_check.toggled.connect(func(pressed: bool) -> void:
		if _segment_ui_updating:
			return
		_segment_ui_updating = true
		config.set_segment_value(segment_id, "special", pressed)
		_segment_ui_updating = false
	)
	header.add_child(special_check)

	var remove_button := _button("Remove", func() -> void: _on_remove_segment(segment_id))
	header.add_child(remove_button)

	var id_label := Label.new()
	id_label.text = "id: %s" % segment_id
	id_label.add_theme_font_size_override("font_size", 10)
	id_label.modulate = Color(0.7, 0.7, 0.8)
	box.add_child(id_label)

	var grid := GridContainer.new()
	grid.columns = 4
	box.add_child(grid)
	_add_segment_spin(grid, segment, "budget_mean", "Budget mean", 1.0, 10000.0, 1.0)
	_add_segment_spin(grid, segment, "weight_low_pop", "Weight low pop", 0.0, 100.0, 1.0)
	_add_segment_spin(grid, segment, "weight_high_pop", "Weight high pop", 0.0, 100.0, 1.0)
	_add_segment_spin(grid, segment, "stay_min_min", "Stay min (min)", 0.5, 180.0, 0.5)
	_add_segment_spin(grid, segment, "stay_max_min", "Stay max (min)", 0.5, 180.0, 0.5)
	_add_segment_spin(grid, segment, "patience_min_sec", "Patience min (s)", 15.0, 1800.0, 5.0)
	_add_segment_spin(grid, segment, "patience_max_sec", "Patience max (s)", 15.0, 1800.0, 5.0)
	_add_segment_spin(grid, segment, "bar_pref", "Bar pref", 0.0, 1.0, 0.05)
	_add_segment_spin(grid, segment, "table_pref", "Table pref", 0.0, 1.0, 0.05)
	_add_segment_spin(grid, segment, "vip_pref", "VIP pref", 0.0, 1.0, 0.05)
	return panel


func _add_segment_spin(grid: GridContainer, segment: Dictionary, key: String, label_text: String,
		min_value: float, max_value: float, step: float) -> void:
	var segment_id := str(segment.get("id", ""))
	var label := Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", 11)
	grid.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = step
	spin.value = float(segment.get(key, min_value))
	spin.custom_minimum_size = Vector2(96, 0)
	spin.value_changed.connect(func(value: float) -> void:
		if _segment_ui_updating:
			return
		_segment_ui_updating = true
		config.set_segment_value(segment_id, key, value)
		_segment_ui_updating = false
	)
	grid.add_child(spin)


func _on_add_segment() -> void:
	_segment_ui_updating = true
	var new_id := config.add_segment()
	_segment_ui_updating = false
	_rebuild_segments()
	_set_status("Added segment %s" % new_id)


func _on_remove_segment(segment_id: String) -> void:
	_segment_ui_updating = true
	var result := config.remove_segment(segment_id)
	_segment_ui_updating = false
	if result:
		_rebuild_segments()
		_set_status("Removed segment %s" % segment_id)
	else:
		_set_status(config.last_error)


func _on_segments_changed() -> void:
	if _segment_ui_updating:
		return
	_rebuild_segments()


# --- Profiles ---------------------------------------------------------------

func _refresh_profile_list() -> void:
	if profile_option == null or config == null:
		return
	var selected_text := ""
	if profile_option.selected >= 0 and profile_option.selected < profile_option.item_count:
		selected_text = profile_option.get_item_text(profile_option.selected)
	profile_option.clear()
	for profile_name in config.list_profiles():
		profile_option.add_item(profile_name)
	if not selected_text.is_empty():
		for i in profile_option.item_count:
			if profile_option.get_item_text(i) == selected_text:
				profile_option.select(i)
				break


func _on_save_pressed() -> void:
	var result: Dictionary = controller.save_profile(profile_name_edit.text)
	if result.get("ok", false):
		_refresh_profile_list()
		_set_status("Saved profile: %s" % result["name"])
	else:
		_set_status(str(result.get("error", "Save failed.")))


func _on_save_as_pressed() -> void:
	var name := profile_name_edit.text.strip_edges()
	if name.is_empty():
		name = "profile"
	if config.list_profiles().has(name):
		name += "_copy"
	profile_name_edit.text = name
	_on_save_pressed()


func _on_load_pressed() -> void:
	if profile_option.item_count == 0:
		_set_status("No profiles available.")
		return
	if profile_option.selected < 0:
		_set_status("Select a profile first.")
		return
	var name := profile_option.get_item_text(profile_option.selected)
	var result: Dictionary = controller.load_profile(name)
	if result.get("ok", false):
		profile_name_edit.text = name
		refresh_all()
		var warnings: Array = result.get("warnings", [])
		_set_status("Loaded profile: %s%s" % [name, _warnings_suffix(warnings)])
	else:
		_set_status(str(result.get("error", "Load failed.")))


func _on_export_pressed() -> void:
	export_dialog.current_file = "%s.json" % config.sanitize_profile_name(profile_name_edit.text)
	export_dialog.popup_centered_ratio(0.6)


func _on_export_file_selected(path: String) -> void:
	var result: Dictionary = controller.export_profile(path)
	if result.get("ok", false):
		_set_status("Exported profile to %s" % result["path"])
	else:
		_set_status(str(result.get("error", "Export failed.")))


func _on_import_pressed() -> void:
	import_dialog.popup_centered_ratio(0.6)


func _on_import_file_selected(path: String) -> void:
	var result: Dictionary = controller.import_profile(path)
	if result.get("ok", false):
		refresh_all()
		var warnings: Array = result.get("warnings", [])
		_set_status("Imported profile from %s%s" % [path, _warnings_suffix(warnings)])
	else:
		_set_status(str(result.get("error", "Import failed.")))


func _warnings_suffix(warnings: Array) -> String:
	if warnings.is_empty():
		return ""
	return " (%d warnings: %s)" % [warnings.size(), "; ".join(warnings.slice(0, 3))]


func _set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text
