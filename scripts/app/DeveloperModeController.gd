class_name DeveloperModeController
extends Control

## Developer Mode application controller. It owns the ConfigManager and
## LayoutManager, builds the toolbar and the layout editor, wires the UI
## panels to the simulation and forwards user actions. No simulation
## decisions happen here.

const DEFAULT_STATUS := "New run: one centered bar. Press Start, earn cash at the bar and buy tables, VIP booths or the DJ booth from Upgrades."

@onready var canvas: VenueCanvas = $VenueCanvas
@onready var ui_root: Control = $UiRoot

var toolbar_row: HBoxContainer
var editor_row: HBoxContainer
var left_stack: VBoxContainer
var settings_panel: SettingsPanel
var upgrades_panel: UpgradesPanel
var stats_panel: StatsPanel
var log_panel: LogPanel
var inspector_panel: InspectorPanel
var status_label: Label

var settings_modal: ModalPopup
var upgrades_modal: ModalPopup
var stats_modal: ModalPopup
var log_modal: ModalPopup
var inspector_modal: ModalPopup
var pause_button: Button

var config: ConfigManager
var layout: LayoutManager
var simulation: SimulationController

var editor_tool: String = "select"
var selection: Dictionary = {}
var selected_object_id: int = -1
var move_source_id: int = -1

var time_label: Label
var money_label: Label
var popularity_label: Label
var guests_label: Label
var fps_label: Label
var run_label: Label
var seed_spin: SpinBox
var speed_spin: SpinBox
var footprint_width: SpinBox
var footprint_height: SpinBox
var resize_button: Button
var status_summary_label: Label


func _ready() -> void:
	config = ConfigManager.new()
	layout = LayoutManager.new(config)
	_load_initial_layout()
	simulation = SimulationController.new(config, layout)
	simulation.progression.sync_from_layout()
	simulation.run_state_changed.connect(_on_run_state_changed)
	simulation.reset_completed.connect(_on_simulation_reset)

	canvas.setup(config, layout, simulation)
	canvas.cell_clicked.connect(_on_cell_clicked)
	_build_ui()
	config.config_reloaded.connect(_sync_layout_snapshot)
	_set_status(DEFAULT_STATUS)
	_refresh_toolbar()
	_set_tool("select")


func _load_initial_layout() -> void:
	var snapshot := config.get_layout_snapshot()
	if snapshot.is_empty():
		layout.with_starting_layout()
		config.set_layout_snapshot(layout.to_dict())
		return
	var result := layout.from_dict(snapshot)
	if not (result.get("warnings", []) as Array).is_empty():
		push_warning("Layout loaded with warnings: %s" % str(result["warnings"]))
	config.set_layout_snapshot(layout.to_dict())


func _process(delta: float) -> void:
	if simulation != null:
		simulation.advance(delta)
	_refresh_toolbar()


func get_simulation() -> SimulationController:
	return simulation


func get_selection() -> Dictionary:
	return selection


# --- UI shell --------------------------------------------------------------

func _build_ui() -> void:
	left_stack = VBoxContainer.new()
	left_stack.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	left_stack.offset_bottom = -34.0
	left_stack.add_theme_constant_override("separation", 4)
	ui_root.add_child(left_stack)
	_build_toolbar()
	_build_editor_bar()
	_build_status_bar()
	_build_menu_buttons()
	_build_status_label()
	_build_modals()


func _build_status_bar() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = 8
	row.offset_bottom = 44
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(row)

	var time_pill := StatusPill.new("clock", NeonTheme.MUTED, 14)
	time_label = time_pill.value_label
	row.add_child(time_pill)
	var money_pill := StatusPill.new("cash", NeonTheme.GOLD, 15)
	money_label = money_pill.value_label
	row.add_child(money_pill)
	var fame_pill := StatusPill.new("fame", NeonTheme.MAGENTA, 14)
	popularity_label = fame_pill.value_label
	row.add_child(fame_pill)
	var guests_pill := StatusPill.new("guests", NeonTheme.TEXT, 14)
	guests_label = guests_pill.value_label
	row.add_child(guests_pill)
	var fps_pill := StatusPill.new("fps", NeonTheme.MUTED, 12)
	fps_label = fps_pill.value_label
	row.add_child(fps_pill)


func _build_menu_buttons() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	ui_root.add_child(row)
	row.add_child(UiIcons.make_button("shop", "Upgrades", _on_upgrades_pressed,
		20, NeonTheme.CYAN))
	row.add_child(UiIcons.make_button("settings", "Simulation parameters", _on_settings_pressed,
		20, NeonTheme.MAGENTA))
	row.add_child(UiIcons.make_button("stats", "Live statistics", _on_stats_pressed,
		20, NeonTheme.LIME))
	row.add_child(UiIcons.make_button("log", "Decision log", _on_log_pressed,
		20, NeonTheme.TEXT))
	row.add_child(UiIcons.make_button("inspector", "Inspector", _on_inspector_pressed,
		20, NeonTheme.TEXT))
	row.add_child(UiIcons.make_button("menu", "Main menu", _on_main_menu,
		20, NeonTheme.MUTED))
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)


func _build_status_label() -> void:
	status_label = Label.new()
	status_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	status_label.offset_top = -30
	status_label.offset_bottom = -6
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", NeonTheme.MUTED)
	status_label.text = DEFAULT_STATUS
	ui_root.add_child(status_label)


func _build_modals() -> void:
	settings_panel = SettingsPanel.new()
	settings_modal = _make_modal("SIMULATION PARAMETERS", "settings", settings_panel)
	settings_panel.setup(config, self)

	upgrades_panel = UpgradesPanel.new()
	upgrades_modal = _make_modal("UPGRADES", "shop", upgrades_panel)
	upgrades_panel.setup(self)

	stats_panel = StatsPanel.new()
	stats_modal = _make_modal("LIVE STATISTICS", "stats", stats_panel)
	stats_panel.setup(self)

	log_panel = LogPanel.new()
	log_modal = _make_modal("DECISION LOG", "log", log_panel)
	log_panel.setup(self)

	inspector_panel = InspectorPanel.new()
	inspector_modal = _make_modal("INSPECTOR", "inspector", inspector_panel)
	inspector_panel.setup(self)


func _make_modal(title: String, icon_id: String, content: Control) -> ModalPopup:
	var modal := ModalPopup.new()
	ui_root.add_child(modal)
	modal.configure(title, icon_id, content)
	return modal


func _on_settings_pressed() -> void:
	settings_modal.open(0.9)


func _on_upgrades_pressed() -> void:
	upgrades_panel.refresh()
	upgrades_modal.open(0.78)


func _on_stats_pressed() -> void:
	stats_panel.refill()
	stats_modal.open(0.82)


func _on_log_pressed() -> void:
	log_panel._refresh_log()
	log_modal.open(0.82)


func _on_inspector_pressed() -> void:
	inspector_panel.refill()
	inspector_modal.open(0.82)


# --- Toolbar ----------------------------------------------------------------

func _build_toolbar() -> void:
	var panel := PanelContainer.new()
	left_stack.add_child(panel)
	toolbar_row = HBoxContainer.new()
	panel.add_child(toolbar_row)
	toolbar_row.add_theme_constant_override("separation", 4)
	toolbar_row.add_child(_make_button("Start", "Start or resume the simulation.", _on_start))
	toolbar_row.add_child(_make_button("Pause", "Pause the simulation.", _on_pause))
	toolbar_row.add_child(_make_button("Step", "Advance exactly one simulation tick.", _on_step))
	toolbar_row.add_child(_make_button("Reset", "Reset the simulation and reseed the RNG.", _on_reset))
	toolbar_row.add_child(_make_button("New Run", "Start over with a single centered bar and no upgrades.", _on_new_run))
	toolbar_row.add_child(_separator())

	toolbar_row.add_child(_make_label("Speed"))
	speed_spin = SpinBox.new()
	speed_spin.min_value = 0.25
	speed_spin.max_value = 8.0
	speed_spin.step = 0.25
	speed_spin.value = config.get_float("sim_speed")
	speed_spin.tooltip_text = "Simulation speed multiplier (live)."
	speed_spin.custom_minimum_size = Vector2(72, 0)
	speed_spin.value_changed.connect(func(value: float) -> void:
		config.set_value("sim_speed", value)
	)
	toolbar_row.add_child(speed_spin)

	toolbar_row.add_child(_make_label("Seed"))
	seed_spin = SpinBox.new()
	seed_spin.min_value = 0
	seed_spin.max_value = 2147483647
	seed_spin.step = 1
	seed_spin.value = config.get_int("random_seed")
	seed_spin.tooltip_text = "Random seed. Applied on Reset."
	seed_spin.custom_minimum_size = Vector2(110, 0)
	seed_spin.value_changed.connect(func(value: float) -> void:
		config.set_value("random_seed", int(value))
	)
	toolbar_row.add_child(seed_spin)
	toolbar_row.add_child(_make_button("New Seed", "Pick a new random seed; applied on Reset.", _on_new_seed))
	toolbar_row.add_child(_separator())

	run_label = _make_label("PAUSED")
	run_label.custom_minimum_size = Vector2(64, 0)
	toolbar_row.add_child(run_label)


func _make_button(text: String, tooltip: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.add_theme_font_size_override("font_size", 11)
	button.pressed.connect(callback)
	return button


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 11)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _separator() -> VSeparator:
	return VSeparator.new()


func _refresh_toolbar() -> void:
	if simulation == null:
		return
	var running := simulation.is_running()
	run_label.text = "RUNNING" if running else "PAUSED"
	run_label.modulate = Color(0.55, 1.0, 0.65) if running else Color(1.0, 0.8, 0.45)
	time_label.text = SimulationClock.format_clock(simulation.state.sim_time)
	money_label.text = "$%.2f" % simulation.state.money
	popularity_label.text = "FAME %.2f" % simulation.state.popularity
	guests_label.text = "%d grp / %d ppl" % [
		simulation.state.active_groups().size(), simulation.state.active_persons()]
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()


func _on_start() -> void:
	if simulation == null:
		return
	var result := simulation.start()
	if result.get("ok", false):
		_set_status("Simulation running.")
		_refresh_lock_state()
	else:
		_set_status(str(result.get("error", "Could not start.")))


func _on_pause() -> void:
	if simulation == null:
		return
	simulation.pause()
	_set_status("Simulation paused. Layout edits remain locked until all guests have left.")
	_refresh_lock_state()


func _on_step() -> void:
	if simulation == null:
		return
	var result := simulation.step()
	if result.get("ok", false):
		_set_status("Stepped one tick.")
	else:
		_set_status(str(result.get("error", "Could not step.")))


func _on_reset() -> void:
	if simulation == null:
		return
	simulation.reset()
	_clear_selection()
	_set_status("Simulation reset (seed %d). Upgrades and layout are kept." % config.get_int("random_seed"))


func _on_new_run() -> void:
	if simulation == null:
		return
	simulation.start_new_run()
	config.set_layout_snapshot(layout.to_dict())
	_clear_selection()
	_refresh_lock_state()
	_refresh_resize_button()
	if upgrades_panel != null:
		upgrades_panel.refresh()
	if canvas != null:
		canvas.queue_redraw()
	_set_status("New run: one centered bar, no upgrades. Earn cash and buy upgrades.")


func _on_new_seed() -> void:
	var new_seed := int(Time.get_unix_time_from_system() * 1000.0) % 2147483647
	if new_seed == config.get_int("random_seed"):
		new_seed = (new_seed + 7919) % 2147483647
	seed_spin.set_value_no_signal(new_seed)
	config.set_value("random_seed", new_seed)
	_set_status("New seed %d. Press Reset to apply." % new_seed)


# --- Layout editor toolbar ---------------------------------------------------

func _build_editor_bar() -> void:
	var panel := PanelContainer.new()
	left_stack.add_child(panel)
	editor_row = HBoxContainer.new()
	panel.add_child(editor_row)
	editor_row.add_theme_constant_override("separation", 3)
	editor_row.add_child(_make_label("Layout:"))
	editor_row.add_child(_make_tool_button("Select", "select"))
	editor_row.add_child(_make_tool_button("Bar", "place_bar"))
	editor_row.add_child(_make_tool_button("Table", "place_table"))
	editor_row.add_child(_make_tool_button("VIP", "place_vip"))
	editor_row.add_child(_make_tool_button("DJ", "place_dj"))
	editor_row.add_child(_make_tool_button("Move", "move"))
	editor_row.add_child(_make_tool_button("Delete", "delete"))
	editor_row.add_child(_make_tool_button("Entrance", "entrance"))
	editor_row.add_child(_separator())

	editor_row.add_child(_make_label("W"))
	footprint_width = SpinBox.new()
	footprint_width.min_value = 1
	footprint_width.max_value = 12
	footprint_width.step = 1
	footprint_width.value = 2
	footprint_width.custom_minimum_size = Vector2(52, 0)
	footprint_width.tooltip_text = "Footprint width used for placement and resizing."
	footprint_width.value_changed.connect(func(_value: float) -> void: _refresh_resize_button())
	editor_row.add_child(footprint_width)
	editor_row.add_child(_make_label("H"))
	footprint_height = SpinBox.new()
	footprint_height.min_value = 1
	footprint_height.max_value = 12
	footprint_height.step = 1
	footprint_height.value = 2
	footprint_height.custom_minimum_size = Vector2(52, 0)
	footprint_height.tooltip_text = "Footprint height used for placement and resizing."
	footprint_height.value_changed.connect(func(_value: float) -> void: _refresh_resize_button())
	editor_row.add_child(footprint_height)
	resize_button = _make_button("Resize Selected", "Apply the W/H footprint to the selected object.", _on_resize_selected)
	editor_row.add_child(resize_button)
	editor_row.add_child(_separator())

	editor_row.add_child(_make_button("Demo Layout", "Restore the demo venue layout.", _on_demo_layout))
	editor_row.add_child(_make_button("Clear Layout", "Remove every object.", _on_clear_layout))
	editor_row.add_child(_make_button("Main Menu", "Return to the main menu.", _on_main_menu))
	status_summary_label = _make_label("")
	status_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_summary_label.modulate = Color(0.75, 0.82, 0.9)
	editor_row.add_child(status_summary_label)


func _make_tool_button(text: String, tool_id: String) -> Button:
	var button := _make_button(text, "Layout editor tool: %s" % tool_id, func() -> void: _set_tool(tool_id))
	button.toggle_mode = true
	button.button_group = _tool_group
	button.set_meta("tool_id", tool_id)
	return button


var _tool_group := ButtonGroup.new()


func _set_tool(tool_id: String) -> void:
	editor_tool = tool_id
	move_source_id = -1
	for child in editor_row.get_children():
		if child is Button and child.has_meta("tool_id"):
			(child as Button).set_pressed_no_signal(str(child.get_meta("tool_id")) == tool_id)
	if tool_id.begins_with("place_"):
		var object_type := _tool_to_type(tool_id)
		var footprint := layout.default_footprint(object_type)
		footprint_width.set_value_no_signal(footprint.x)
		footprint_height.set_value_no_signal(footprint.y)
	canvas.set_editor_state(tool_id, selected_object_id, _pending_footprint())
	_refresh_resize_button()
	_refresh_lock_state()


func _tool_to_type(tool_id: String) -> int:
	match tool_id:
		"place_bar":
			return VenueObject.Type.BAR
		"place_table":
			return VenueObject.Type.TABLE
		"place_vip":
			return VenueObject.Type.VIP
		"place_dj":
			return VenueObject.Type.DJ
	return VenueObject.Type.TABLE


func _pending_footprint() -> Vector2i:
	return Vector2i(int(footprint_width.value), int(footprint_height.value))


func _refresh_resize_button() -> void:
	if resize_button == null:
		return
	resize_button.disabled = selected_object_id < 0


func _layout_locked() -> bool:
	if simulation == null:
		return false
	if simulation.is_running():
		return true
	return not simulation.state.active_groups().is_empty()


func _refresh_lock_state() -> void:
	if simulation == null:
		return
	var locked := _layout_locked()
	var color := Color(1.0, 0.7, 0.4) if locked else Color(0.7, 0.85, 0.75)
	status_summary_label.modulate = color
	status_summary_label.text = "Layout locked" if locked else "Layout editable"


# --- Canvas interaction ------------------------------------------------------

func _on_cell_clicked(cell: Vector2i, button: int) -> void:
	if button == 2:
		move_source_id = -1
		_set_tool("select")
		_clear_selection()
		return
	if editor_tool == "select":
		_select_at(cell)
		return
	if _layout_locked():
		_set_status("Layout is locked while the simulation runs or guests are inside. Pause and let guests leave first.")
		return
	match editor_tool:
		"place_bar", "place_table", "place_vip", "place_dj":
			_place_object(_tool_to_type(editor_tool), cell)
		"move":
			_move_object(cell)
		"delete":
			_delete_object(cell)
		"entrance":
			_set_entrance(cell)


func _place_object(object_type: int, cell: Vector2i) -> void:
	var result := layout.add_object(object_type, cell, _pending_footprint())
	if result.get("ok", false):
		var venue_object: VenueObject = result["object"]
		select_object(venue_object.id)
		_set_status("Placed %s #%d at (%d,%d)." % [
			venue_object.type_name(), venue_object.id, cell.x, cell.y])
		_on_layout_committed()
	else:
		_set_status("Placement rejected: %s" % str(result.get("error", "invalid position")))


func _move_object(cell: Vector2i) -> void:
	if move_source_id >= 0:
		var result := layout.move_object(move_source_id, cell)
		if result.get("ok", false):
			_set_status("Moved %s #%d to (%d,%d)." % [
				(result["object"] as VenueObject).type_name(), move_source_id, cell.x, cell.y])
			_on_layout_committed()
			_set_tool("select")
		else:
			_set_status("Move rejected: %s" % str(result.get("error", "invalid position")))
		move_source_id = -1
		return
	var venue_object := layout.object_at(cell)
	if venue_object == null:
		_set_status("Click an object to pick it up, then click a destination cell.")
		return
	move_source_id = venue_object.id
	select_object(venue_object.id)
	_set_status("Moving %s #%d. Click the destination cell." % [venue_object.type_name(), venue_object.id])


func _delete_object(cell: Vector2i) -> void:
	var venue_object := layout.object_at(cell)
	if venue_object == null:
		_set_status("No object under the cursor.")
		return
	var object_id := venue_object.id
	var type_name := venue_object.type_name()
	if layout.remove_object(object_id):
		if selected_object_id == object_id:
			_clear_selection()
		_set_status("Deleted %s #%d." % [type_name, object_id])
		_on_layout_committed()


func _set_entrance(cell: Vector2i) -> void:
	var result := layout.set_entrance(cell)
	if result.get("ok", false):
		_set_status("Entrance moved to (%d,%d)." % [cell.x, cell.y])
		_on_layout_committed()
	else:
		_set_status("Entrance rejected: %s" % str(result.get("error", "invalid cell")))


func _on_resize_selected() -> void:
	if selected_object_id < 0:
		_set_status("Select an object first.")
		return
	if _layout_locked():
		_set_status("Layout is locked. Pause and let guests leave first.")
		return
	var result := layout.resize_object(selected_object_id, _pending_footprint())
	if result.get("ok", false):
		_set_status("Resized %s #%d to %dx%d." % [
			(result["object"] as VenueObject).type_name(), selected_object_id,
			_pending_footprint().x, _pending_footprint().y])
		_on_layout_committed()
	else:
		_set_status("Resize rejected: %s" % str(result.get("error", "invalid footprint")))


func _on_demo_layout() -> void:
	if _layout_locked():
		_set_status("Layout is locked. Pause and let guests leave first.")
		return
	layout.with_demo_layout()
	_clear_selection()
	_on_layout_committed()
	_set_status("Demo layout restored.")


func _on_clear_layout() -> void:
	if _layout_locked():
		_set_status("Layout is locked. Pause and let guests leave first.")
		return
	layout.remove_all()
	_clear_selection()
	_on_layout_committed()
	_set_status("Layout cleared. Place a bar before starting.")


func _on_layout_committed() -> void:
	config.set_layout_snapshot(layout.to_dict())
	if simulation != null and simulation.progression != null:
		simulation.progression.sync_from_layout()
	if upgrades_panel != null:
		upgrades_panel.refresh()
	if canvas != null:
		canvas.queue_redraw()
	_refresh_lock_state()
	_refresh_resize_button()


func _sync_layout_snapshot() -> void:
	config.set_layout_snapshot(layout.to_dict())


# --- Selection ---------------------------------------------------------------

func _select_at(cell: Vector2i) -> void:
	var venue_object := layout.object_at(cell)
	if venue_object != null:
		select_object(venue_object.id)
		_set_status("Selected %s #%d." % [venue_object.type_name(), venue_object.id])
		return
	if simulation != null:
		for raw_group in simulation.state.groups.values():
			var group: GuestGroup = raw_group
			if not group.is_inside():
				continue
			if Vector2i(group.position.floor()) == cell:
				set_selection("group", group.id)
				_set_status("Selected group #%d." % group.id)
				return
	_clear_selection()


func select_object(object_id: int) -> void:
	selected_object_id = object_id
	var venue_object := layout.find_object(object_id)
	if venue_object != null:
		footprint_width.set_value_no_signal(venue_object.footprint.x)
		footprint_height.set_value_no_signal(venue_object.footprint.y)
	set_selection("object", object_id)
	canvas.set_editor_state(editor_tool, selected_object_id, _pending_footprint())
	_refresh_resize_button()


func set_selection(entity_type: String, entity_id: int) -> void:
	selection = {"type": entity_type, "id": entity_id}
	canvas.set_selection(entity_type, entity_id)


func _clear_selection() -> void:
	selection = {}
	selected_object_id = -1
	move_source_id = -1
	canvas.set_selection("", -1)
	canvas.set_editor_state(editor_tool, -1, _pending_footprint())
	_refresh_resize_button()


# --- Simulation callbacks ----------------------------------------------------

func _on_run_state_changed(_running: bool) -> void:
	_refresh_lock_state()


func _on_simulation_reset() -> void:
	_clear_selection()
	_refresh_lock_state()
	_refresh_toolbar()
	if upgrades_panel != null:
		upgrades_panel.refresh()


func buy_upgrade(upgrade_id: String) -> Dictionary:
	if simulation == null or simulation.progression == null:
		return {"ok": false, "error": "Simulation not ready."}
	var result := simulation.progression.buy(upgrade_id)
	if bool(result.get("ok", false)):
		var venue_object: VenueObject = result["object"]
		_set_status("Bought %s #%d for $%.2f. Cash left: $%.2f." % [
			venue_object.type_name(), venue_object.id, float(result["cost"]), simulation.state.money])
		_on_layout_committed()
	else:
		_set_status("Upgrade failed: %s" % str(result.get("error", "unknown error")))
	if upgrades_panel != null:
		upgrades_panel.refresh()
	return result


# --- Status ------------------------------------------------------------------

func _set_status(text: String) -> void:
	if status_label != null:
		status_label.text = text


func _on_main_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main/MainMenu.tscn")


# --- Profiles ----------------------------------------------------------------

func save_profile(profile_name: String) -> Dictionary:
	config.set_layout_snapshot(layout.to_dict())
	return config.save_profile(profile_name)


func load_profile(profile_name: String) -> Dictionary:
	var result := config.load_profile(profile_name)
	if not result.get("ok", false):
		return result
	_apply_loaded_profile()
	return result


func import_profile(path: String) -> Dictionary:
	var result := config.import_profile_from(path)
	if not result.get("ok", false):
		return result
	_apply_loaded_profile()
	return result


func export_profile(path: String) -> Dictionary:
	config.set_layout_snapshot(layout.to_dict())
	return config.export_profile_to(path)


func _apply_loaded_profile() -> void:
	var snapshot := config.get_layout_snapshot()
	if snapshot.is_empty():
		layout.rebuild()
	else:
		var layout_result := layout.from_dict(snapshot)
		if not (layout_result.get("warnings", []) as Array).is_empty():
			push_warning("Loaded layout warnings: %s" % str(layout_result["warnings"]))
	simulation.progression.sync_from_layout()
	simulation.reset()
	_clear_selection()
	_refresh_lock_state()
	_sync_seed_control()
	_sync_speed_control()
	_set_status("Profile applied; simulation reset.")
	settings_panel.refresh_all()


func _sync_seed_control() -> void:
	if seed_spin != null:
		seed_spin.set_value_no_signal(config.get_int("random_seed"))
	if speed_spin != null:
		speed_spin.set_value_no_signal(config.get_float("sim_speed"))


func _sync_speed_control() -> void:
	if speed_spin != null:
		speed_spin.set_value_no_signal(config.get_float("sim_speed"))
