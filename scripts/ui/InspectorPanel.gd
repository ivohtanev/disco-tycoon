class_name InspectorPanel
extends Control

## Object inspector for guests, tables, orders and waitresses, including
## the last algorithm decision and its score components.

var controller: Node
var text_label: RichTextLabel
var order_option: OptionButton
var refresh_timer: Timer
const REFRESH_INTERVAL := 0.3
const ORDER_LIST_LIMIT := 40

var _order_ids: Array[int] = []
var _order_ui_updating := false


func _ready() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	var order_row := HBoxContainer.new()
	order_row.add_theme_constant_override("separation", 6)
	vbox.add_child(order_row)

	var order_label := Label.new()
	order_label.text = "Inspect order"
	order_label.add_theme_font_size_override("font_size", 11)
	order_row.add_child(order_label)

	order_option = OptionButton.new()
	order_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order_option.custom_minimum_size = Vector2(260, 0)
	order_option.tooltip_text = "Pick an order to inspect. Shows the most recent orders."
	order_option.item_selected.connect(_on_order_selected)
	order_row.add_child(order_option)

	text_label = RichTextLabel.new()
	text_label.bbcode_enabled = true
	text_label.selection_enabled = true
	text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_label.add_theme_font_size_override("normal_font_size", 12)
	vbox.add_child(text_label)

	refresh_timer = Timer.new()
	refresh_timer.wait_time = REFRESH_INTERVAL
	refresh_timer.timeout.connect(refill)
	add_child(refresh_timer)
	refresh_timer.start()


func setup(developer_controller: Node) -> void:
	controller = developer_controller


func refill() -> void:
	if controller == null:
		return
	var simulation: SimulationController = controller.get_simulation()
	var selection: Dictionary = controller.get_selection()
	_refresh_order_options(simulation, selection)
	var lines: Array[String] = []
	if selection.is_empty():
		lines.append("[b]INSPECTOR[/b]")
		lines.append("Select a guest group, table, order or waitress in the venue (Select tool).")
		lines.append("")
		lines.append("[b]VENUE[/b]")
		lines.append("Bar: %s   tables: %d   VIP: %d   DJ zone: %s" % [
			"yes" if simulation.layout.has_bar() else "MISSING",
			simulation.layout.objects_of_type(VenueObject.Type.TABLE).size(),
			simulation.layout.objects_of_type(VenueObject.Type.VIP).size(),
			"yes" if simulation.layout.has_dj_zone() else "no"])
		lines.append("Entrance: (%d,%d)   grid: %dx%d, cell %dpx" % [
			simulation.layout.entrance.x, simulation.layout.entrance.y,
			simulation.layout.width, simulation.layout.height,
			simulation.layout.cell_size_px])
		lines.append("Active groups: %d   orders: %d   waitresses: %d" % [
			simulation.state.active_groups().size(), simulation.state.orders.size(),
			simulation.state.waitresses.size()])
		text_label.text = "\n".join(lines)
		return

	var entity_type := str(selection.get("type", ""))
	var entity_id := int(selection.get("id", -1))
	match entity_type:
		"group":
			_refill_group(simulation, entity_id, lines)
		"waitress":
			_refill_waitress(simulation, entity_id, lines)
		"order":
			_refill_order(simulation, entity_id, lines)
		"object":
			_refill_object(simulation, entity_id, lines)
		_:
			lines.append("Unknown selection.")
	text_label.text = "\n".join(lines)


func _refill_group(simulation: SimulationController, group_id: int, lines: Array[String]) -> void:
	var group: GuestGroup = simulation.state.groups.get(group_id)
	if group == null:
		lines.append("[b]GROUP #%d[/b] (departed or missing)" % group_id)
		_append_recent_log(simulation, "group", group_id, lines)
		return
	lines.append("[b]GROUP #%d[/b]  state: [color=#7dd3fc]%s[/color]" % [group.id, group.state_name()])
	lines.append("Segment: %s%s   size: %d   special: %s" % [
		group.segment_id, " (special)" if group.special else "", group.size, str(group.special)])
	lines.append("Budget/person: $%.2f   remaining: $%.2f   wealth: %.2f" % [
		group.budget_per_person, group.remaining_budget, group.wealth_norm])
	lines.append("Preferences: bar %.2f, table %.2f, VIP %.2f   share willing: %s" % [
		float(group.preferences.get("bar", 0.0)), float(group.preferences.get("table", 0.0)),
		float(group.preferences.get("vip", 0.0)), str(group.share_willing)])
	lines.append("Satisfaction: %.2f   patience: %.0f / %.0f s   stay: %.0f / %.0f s" % [
		group.satisfaction, group.patience_remaining, group.patience_total,
		group.stay_remaining, group.stay_total])
	lines.append("Seat: %s #%d   shared table: %s   total wait: %.0f s" % [
		group.seat_kind if not group.seat_kind.is_empty() else "none",
		group.seat_object_id, str(group.is_shared_table), group.total_wait_time])
	lines.append("Position: (%.1f, %.1f)   path left: %d   speed %.2f cells/s" % [
		group.position.x, group.position.y,
		maxi(0, group.path.size() - group.path_index), group.speed_cells_per_sec])
	lines.append("Times ordered: %d   next order in: %.0f s   active orders: %s" % [
		group.times_ordered, group.next_order_in, str(group.active_orders)])
	if not group.last_decision.is_empty():
		lines.append("")
		lines.append("[b]LAST DECISION[/b]")
		lines.append(_format_dictionary(group.last_decision))
	lines.append("")
	lines.append("[b]ACTIVE ORDERS[/b]")
	var found_orders := false
	for order_id in group.active_orders:
		if not simulation.state.orders.has(order_id):
			continue
		found_orders = true
		var order: Order = simulation.state.orders[order_id]
		lines.append("Order #%d  %s  $%.2f  source %s  wait %.0f s" % [
			order.id, order.state_name(), order.value, order.source,
			simulation.state.sim_time - order.created_at])
	if not found_orders:
		lines.append("none")
	_append_recent_log(simulation, "group", group_id, lines)


func _refill_waitress(simulation: SimulationController, waitress_id: int, lines: Array[String]) -> void:
	var waitress: Waitress = simulation.state.waitresses.get(waitress_id)
	if waitress == null:
		lines.append("[b]WAITRESS #%d[/b] (not active)" % waitress_id)
		return
	lines.append("[b]WAITRESS #%d[/b]  state: [color=#7dd3fc]%s[/color]" % [waitress.id, waitress.state_name()])
	lines.append("Position: (%.1f, %.1f)   path left: %d   speed %.2f cells/s   timer %.2f s" % [
		waitress.position.x, waitress.position.y,
		maxi(0, waitress.path.size() - waitress.path_index), waitress.speed_cells_per_sec, waitress.timer])
	lines.append("Carrying (delivery batch): %s   collecting: %s   waiting ready: %s" % [
		str(waitress.carrying), str(waitress.collecting_orders), str(waitress.waiting_order_ids)])
	lines.append("Target: object #%d, order #%d, bar mode '%s'" % [
		waitress.target_object_id, waitress.target_order_id, waitress.bar_task_mode])
	lines.append("Upgrades: pickup capacity %d, delivery capacity %d, level %d" % [
		simulation.config.get_int("pickup_capacity"),
		simulation.config.get_int("delivery_capacity"),
		simulation.config.get_int("service_experience_level")])
	if not waitress.blocked_reason.is_empty():
		lines.append("Blocked: %s" % waitress.blocked_reason)
	lines.append("")
	lines.append("[b]LAST TASK CANDIDATES[/b]")
	if waitress.last_task_scores.is_empty():
		lines.append("none")
	for candidate in waitress.last_task_scores:
		lines.append("%s order #%d: final %.3f (det %.3f, random %.3f)" % [
			str(candidate.get("type", "?")), int(candidate.get("order", -1)),
			float(candidate.get("score", 0.0)), float(candidate.get("deterministic", 0.0)),
			float(candidate.get("random", 0.0))])
	_append_recent_log(simulation, "waitress", waitress_id, lines)


func _refill_order(simulation: SimulationController, order_id: int, lines: Array[String]) -> void:
	var order: Order = simulation.state.orders.get(order_id)
	if order == null:
		lines.append("[b]ORDER #%d[/b] (missing)" % order_id)
		return
	lines.append("[b]ORDER #%d[/b]  state: %s" % [order.id, order.state_name()])
	lines.append("Group: %d   table/object: %d   source: %s   value: $%.2f" % [
		order.group_id, order.object_id, order.source, order.value])
	lines.append("Created at %.1f s   waited %.0f s   prep %.1f / %.1f s" % [
		order.created_at, simulation.state.sim_time - order.created_at,
		order.prep_remaining, order.prep_time])
	lines.append("Waitress: %d   bar slot: %d   ready at: %.1f" % [
		order.waitress_id, order.bar_slot, order.ready_at])
	_append_recent_log(simulation, "order", order_id, lines)


func _refill_object(simulation: SimulationController, object_id: int, lines: Array[String]) -> void:
	var venue_object: VenueObject = simulation.layout.find_object(object_id)
	if venue_object == null:
		lines.append("[b]OBJECT #%d[/b] (missing)" % object_id)
		return
	lines.append("[b]%s #%d[/b]" % [venue_object.type_name().to_upper(), venue_object.id])
	lines.append("Cell: (%d,%d)   footprint: %dx%d   capacity: %d   occupied: %d   free: %d" % [
		venue_object.cell.x, venue_object.cell.y,
		venue_object.footprint.x, venue_object.footprint.y,
		venue_object.capacity, venue_object.occupied_persons, venue_object.free_capacity()])
	lines.append("Groups: %s   shared assignments: %d" % [
		str(venue_object.group_ids), venue_object.shared_assignments])
	lines.append("Access points: %s" % str(venue_object.access_points))
	lines.append("")
	lines.append("[b]GROUPS AT THIS OBJECT[/b]")
	var found := false
	for group_id in venue_object.group_ids:
		var group: GuestGroup = simulation.state.groups.get(group_id)
		if group == null:
			continue
		found = true
		lines.append("Group #%d  %s  %d ppl  satisfaction %.2f  stay %.0f s left" % [
			group.id, group.state_name(), group.size, group.satisfaction, group.stay_remaining])
	if not found:
		lines.append("none")
	_append_recent_log(simulation, "group", venue_object.group_ids[0] if not venue_object.group_ids.is_empty() else -1, lines)


func _append_recent_log(simulation: SimulationController, entity_type: String, entity_id: int, lines: Array[String]) -> void:
	if entity_id < 0:
		return
	lines.append("")
	lines.append("[b]RECENT DECISIONS[/b]")
	var matching: Array[Dictionary] = []
	for entry in simulation.logger.entries:
		if str(entry["entity_type"]) == entity_type and int(entry["entity_id"]) == entity_id:
			matching.append(entry)
	if matching.is_empty():
		lines.append("none")
		return
	var start := maxi(0, matching.size() - 8)
	for i in range(start, matching.size()):
		var entry: Dictionary = matching[i]
		lines.append("[%s] %s  %s" % [
			simulation.logger.format_time(float(entry["time"])),
			str(entry["category"]), str(entry["message"])])
		var data: Dictionary = entry["data"]
		if not data.is_empty():
			lines.append("   " + _format_dictionary(data))


func _format_dictionary(data: Dictionary) -> String:
	var parts: Array[String] = []
	for key in data.keys():
		parts.append("%s=%s" % [str(key), str(data[key])])
	return ", ".join(parts)


func _refresh_order_options(simulation: SimulationController, selection: Dictionary) -> void:
	if order_option == null or order_option.get_popup().visible:
		return
	var selected_order := -1
	if str(selection.get("type", "")) == "order":
		selected_order = int(selection.get("id", -1))
	var ids: Array[int] = []
	for order_id in simulation.state.orders.keys():
		ids.append(int(order_id))
	ids.sort()
	ids.reverse()
	var limited: Array[int] = []
	for i in mini(ids.size(), ORDER_LIST_LIMIT):
		limited.append(ids[i])
	_order_ids = limited

	_order_ui_updating = true
	order_option.clear()
	for order_id in _order_ids:
		var order: Order = simulation.state.orders[order_id]
		order_option.add_item("#%d  %s  $%.2f" % [order.id, order.state_name(), order.value])
		order_option.set_item_metadata(order_option.item_count - 1, order_id)
		if order_id == selected_order:
			order_option.select(order_option.item_count - 1)
	if _order_ids.is_empty():
		order_option.add_item("No orders yet")
		order_option.set_item_metadata(0, -1)
		order_option.select(0)
		order_option.disabled = true
	else:
		order_option.disabled = false
		if selected_order < 0:
			order_option.select(-1)
	_order_ui_updating = false


func _on_order_selected(index: int) -> void:
	if _order_ui_updating or controller == null:
		return
	var order_id := int(order_option.get_item_metadata(index))
	if order_id < 0:
		return
	controller.set_selection("order", order_id)
	refill()
