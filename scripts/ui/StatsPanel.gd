class_name StatsPanel
extends Control

## Live statistics view built from TelemetryCollector snapshots.

var controller: Node
var text_label: RichTextLabel
var refresh_timer: float = 0.0
const REFRESH_INTERVAL := 0.3


func _ready() -> void:
	text_label = RichTextLabel.new()
	text_label.bbcode_enabled = true
	text_label.scroll_following = false
	text_label.selection_enabled = true
	text_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text_label.add_theme_font_size_override("normal_font_size", 12)
	add_child(text_label)


func setup(developer_controller: Node) -> void:
	controller = developer_controller


func _process(delta: float) -> void:
	refresh_timer += delta
	if refresh_timer < REFRESH_INTERVAL:
		return
	refresh_timer = 0.0
	refill()


func refill() -> void:
	if controller == null:
		return
	var simulation: SimulationController = controller.get_simulation()
	var snapshot: Dictionary = simulation.state.stats_snapshot
	if snapshot.is_empty():
		simulation.telemetry.update(simulation.state.sim_time, true)
		snapshot = simulation.state.stats_snapshot
	if snapshot.is_empty():
		return
	var lines: Array[String] = []
	var visits: Dictionary = snapshot.get("visits", {})
	var state_counts: Dictionary = visits.get("state_counts", {})
	lines.append("[b]VISITS[/b]")
	lines.append("Potential groups: %d   visit accepted: %d   refused: %d" % [
		int(visits.get("potential_groups", 0)), int(visits.get("visit_accepted", 0)), int(visits.get("visit_refused", 0))])
	lines.append("Arrivals: %d   refused at door: %d (special %d, capacity %d)" % [
		int(visits.get("arrivals", 0)), int(visits.get("refused_at_door", 0)),
		int(visits.get("special_refused", 0)), int(visits.get("capacity_refusals", 0))])
	lines.append("No seat: %d   impatient: %d   active: %d groups / %d persons   arrivals/min: %.2f" % [
		int(visits.get("left_no_capacity", 0)), int(visits.get("left_impatient", 0)),
		int(visits.get("active_groups", 0)), int(visits.get("active_persons", 0)),
		float(visits.get("arrivals_per_min", 0.0))])
	lines.append("Inside: waiting %d, seated %d, at bar %d, walking %d, leaving %d" % [
		int(state_counts.get("waiting", 0)), int(state_counts.get("seated", 0)),
		int(state_counts.get("standing_at_bar", 0)), int(state_counts.get("walking", 0)),
		int(state_counts.get("leaving", 0))])

	var departures: Dictionary = snapshot.get("departures", {})
	lines.append("")
	lines.append("[b]GUESTS BY SEGMENT[/b]  happy departures: %d  unhappy: %d" % [
		int(departures.get("happy", 0)), int(departures.get("unhappy", 0))])
	for segment in snapshot.get("segments", []):
		lines.append("[color=%s]●[/color] %s: active %d grp / %d ppl, departures %d (H%d/U%d), avg budget %.1f / median %.1f, avg stay %.1f min, avg wait %.0f s" % [
			str(segment.get("color", "#94a3b8")),
			str(segment.get("name", "?")),
			int(segment.get("active_groups", 0)),
			int(segment.get("active_persons", 0)),
			int(segment.get("departures", 0)),
			int(segment.get("happy", 0)),
			int(segment.get("unhappy", 0)),
			float(segment.get("avg_budget", 0.0)),
			float(segment.get("median_budget", 0.0)),
			float(segment.get("avg_stay", 0.0)) / 60.0,
			float(segment.get("avg_wait", 0.0)),
		])

	var seating: Dictionary = snapshot.get("seating", {})
	lines.append("")
	lines.append("[b]SEATING[/b]")
	lines.append("Bar: %d/%d   tables: %d/%d   VIP: %d/%d" % [
		int(seating.get("bar_occupied", 0)), int(seating.get("bar_capacity", 0)),
		int(seating.get("table_occupied", 0)), int(seating.get("table_capacity", 0)),
		int(seating.get("vip_occupied", 0)), int(seating.get("vip_capacity", 0))])
	lines.append("Shared table assignments: %d   VIP refusals: %d   wait decisions: %d   leave decisions: %d" % [
		int(seating.get("shared_assignments", 0)), int(seating.get("vip_refusals", 0)),
		int(seating.get("wait_decisions", 0)), int(seating.get("leave_decisions", 0))])
	lines.append("Avg time to seat: %.1f s   avg wait: %.1f s" % [
		float(seating.get("avg_seating_time", 0.0)), float(seating.get("avg_wait_time", 0.0))])

	var orders: Dictionary = snapshot.get("orders", {})
	var counts: Dictionary = orders.get("counts", {})
	lines.append("")
	lines.append("[b]SERVICE[/b]")
	lines.append("Orders requested %d, queued %d, preparing %d, ready %d, carried %d" % [
		int(counts.get("requested", 0)), int(counts.get("queued", 0)),
		int(counts.get("preparing", 0)), int(counts.get("ready", 0)),
		int(counts.get("picked_up", 0))])
	lines.append("Paid %d (bar direct %d)   cancelled %d   repeat %d   bar queue %d" % [
		int(orders.get("paid", 0)), int(orders.get("bar_paid", 0)),
		int(orders.get("cancelled", 0)), int(orders.get("repeat", 0)),
		int(orders.get("bar_queue", 0))])
	lines.append("Avg prep %.1f s   avg request-to-delivery %.1f s   blocked tasks %d / paths %d" % [
		float(orders.get("avg_prep_time", 0.0)), float(orders.get("avg_delivery_time", 0.0)),
		int(orders.get("blocked_tasks", 0)), int(orders.get("blocked_paths", 0))])
	var service: Dictionary = snapshot.get("service", {})
	var waitress_states: Dictionary = service.get("waitress_states", {})
	var state_parts: Array[String] = []
	for key in waitress_states.keys():
		state_parts.append("%s %d" % [str(key), int(waitress_states[key])])
	lines.append("Waitresses %d   %s" % [int(service.get("waitress_count", 0)), ", ".join(state_parts) if not state_parts.is_empty() else "none"])

	var economy: Dictionary = snapshot.get("economy", {})
	lines.append("")
	lines.append("[b]ECONOMY & POPULARITY[/b]")
	lines.append("Money $%.2f   total revenue $%.2f   revenue/min $%.2f   avg order $%.2f" % [
		float(economy.get("money", 0.0)), float(economy.get("total_revenue", 0.0)),
		float(economy.get("revenue_per_min", 0.0)), float(orders.get("avg_value", 0.0))])
	lines.append("Popularity %.2f   last change %+.3f (%s)" % [
		float(economy.get("popularity", 0.0)),
		float(economy.get("popularity_last_delta", 0.0)),
		str(economy.get("popularity_last_reason", "none"))])

	var dj: Dictionary = snapshot.get("dj", {})
	lines.append("")
	lines.append("[b]DJ / SOUNDTRACK[/b]")
	if bool(dj.get("active", false)):
		lines.append("Track %d of %d   next change in %.0f s   music quality %.2f" % [
			int(dj.get("track", 0)), int(dj.get("tracks", 0)),
			float(dj.get("rotation_remaining", 0.0)), float(dj.get("quality", 0.0))])
	else:
		lines.append("DJ not purchased; no soundtrack modifiers active.")

	lines.append("")
	lines.append("[color=#8899aa]Sim time %s   seed %d   speed %.2fx   tick %.2fs[/color]" % [
		_format_time(float(snapshot.get("time", 0.0))), simulation.rng.base_seed,
		simulation.clock.speed, simulation.clock.tick_seconds])
	text_label.text = "\n".join(lines)


func _format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d" % [int(total / 60), total % 60]
