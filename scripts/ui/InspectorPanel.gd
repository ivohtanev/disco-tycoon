class_name InspectorPanel
extends Control

## Object inspector for guest groups and venue objects, including the last
## algorithm decision and its score components.

var controller: Node
var text_label: RichTextLabel
var refresh_timer: Timer
const REFRESH_INTERVAL := 0.3


func _ready() -> void:
	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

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
	var lines: Array[String] = []
	if selection.is_empty():
		lines.append("[b]INSPECTOR[/b]")
		lines.append("Select a guest group or venue object in the venue (Select tool).")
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
		lines.append("Active groups: %d" % simulation.state.active_groups().size())
		text_label.text = "\n".join(lines)
		return

	var entity_type := str(selection.get("type", ""))
	var entity_id := int(selection.get("id", -1))
	match entity_type:
		"group":
			_refill_group(simulation, entity_id, lines)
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
	var paying := 0
	var budget_left := 0.0
	for member in group.members:
		budget_left += member.remaining_budget
		if member.remaining_budget > 0.0:
			paying += 1
	lines.append("Payers: %d/%d   budget left: $%.2f   paid: $%.2f   interval: %.1f s" % [
		paying, group.members.size(), budget_left, group.paid_total,
		simulation.config.get_float("payment_interval_sec")])
	if not group.last_decision.is_empty():
		lines.append("")
		lines.append("[b]LAST DECISION[/b]")
		lines.append(_format_dictionary(group.last_decision))
	_append_recent_log(simulation, "group", group_id, lines)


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


