class_name TelemetryCollector
extends RefCounted

## Aggregates live statistics and a small departure history per segment.
## Snapshots are rebuilt on the configured telemetry interval, not every
## simulation tick.

var config: ConfigManager
var state: SimulationState
var layout: LayoutManager
var dj: DJManager

var segment_history: Dictionary = {}
var _cached_revenue_per_min: float = 0.0
var _revenue_cache_at: float = -1.0


func _init(config_manager: ConfigManager, simulation_state: SimulationState, layout_manager: LayoutManager) -> void:
	config = config_manager
	state = simulation_state
	layout = layout_manager


func reset() -> void:
	segment_history.clear()
	_cached_revenue_per_min = 0.0
	_revenue_cache_at = -1.0
	for raw_segment in config.get_segments():
		var segment_id := str(raw_segment.get("id", ""))
		if segment_id.is_empty():
			continue
		segment_history[segment_id] = {
			"budgets": [],
			"stays": [],
			"waits": [],
			"happy": 0,
			"unhappy": 0,
			"departures": 0,
		}
	state.stats_snapshot = {}
	state.last_telemetry_at = -1.0
	update(0.0, true)


func record_departure(group: GuestGroup) -> void:
	var segment_id := group.segment_id
	if not segment_history.has(segment_id):
		segment_history[segment_id] = {
			"budgets": [],
			"stays": [],
			"waits": [],
			"happy": 0,
			"unhappy": 0,
			"departures": 0,
		}
	var history: Dictionary = segment_history[segment_id]
	(history["budgets"] as Array).append(group.budget_per_person)
	var actual_stay := maxf(0.0, group.stay_total - group.stay_remaining) if group.seated_at >= 0.0 else 0.0
	(history["stays"] as Array).append(actual_stay)
	(history["waits"] as Array).append(group.total_wait_time)
	history["departures"] = int(history["departures"]) + 1
	if group.happy_departure:
		history["happy"] = int(history["happy"]) + 1
	else:
		history["unhappy"] = int(history["unhappy"]) + 1


func update(now: float, force: bool = false) -> void:
	var interval := config.get_float("telemetry_update_interval_sec")
	if not force and state.last_telemetry_at >= 0.0 and now - state.last_telemetry_at < interval:
		return
	state.last_telemetry_at = now
	state.stats_snapshot = _build_snapshot(now)


func _build_snapshot(now: float) -> Dictionary:
	var active := state.active_groups()
	var state_counts := {
		"walking": 0,
		"waiting": 0,
		"seated": 0,
		"standing_at_bar": 0,
		"leaving": 0,
	}
	var segment_active: Dictionary = {}
	var segment_persons: Dictionary = {}
	for raw_segment in config.get_segments():
		var segment_id := str(raw_segment.get("id", ""))
		segment_active[segment_id] = 0
		segment_persons[segment_id] = 0
	for group in active:
		match group.state:
			GuestGroup.State.WAITING_FOR_SEAT:
				state_counts["waiting"] += 1
			GuestGroup.State.SEATED:
				state_counts["seated"] += 1
			GuestGroup.State.STANDING_AT_BAR:
				state_counts["standing_at_bar"] += 1
			GuestGroup.State.LEAVING:
				state_counts["leaving"] += 1
			_:
				state_counts["walking"] += 1
		segment_active[group.segment_id] = int(segment_active.get(group.segment_id, 0)) + 1
		segment_persons[group.segment_id] = int(segment_persons.get(group.segment_id, 0)) + group.size

	var order_counts := {
		"requested": 0, "queued": 0, "preparing": 0, "ready": 0,
		"picked_up": 0, "delivered": 0, "paid": 0, "cancelled": 0,
	}
	var paid_value_sum := 0.0
	var paid_count := 0
	for raw_order in state.orders.values():
		var order: Order = raw_order
		match order.state:
			Order.State.REQUESTED: order_counts["requested"] += 1
			Order.State.QUEUED: order_counts["queued"] += 1
			Order.State.PREPARING: order_counts["preparing"] += 1
			Order.State.READY: order_counts["ready"] += 1
			Order.State.PICKED_UP: order_counts["picked_up"] += 1
			Order.State.DELIVERED: order_counts["delivered"] += 1
			Order.State.PAID:
				order_counts["paid"] += 1
				paid_value_sum += order.value
				paid_count += 1
			Order.State.CANCELLED: order_counts["cancelled"] += 1

	var waitress_states: Dictionary = {}
	for raw_waitress in state.waitresses.values():
		var waitress: Waitress = raw_waitress
		var key := waitress.state_name()
		waitress_states[key] = int(waitress_states.get(key, 0)) + 1

	var bar := layout.get_bar()
	var bar_occupied := bar.occupied_persons if bar != null else 0
	var bar_capacity := bar.capacity if bar != null else 0
	var table_occupied := 0
	var table_capacity := 0
	var vip_occupied := 0
	var vip_capacity := 0
	for venue_object in layout.objects:
		if venue_object.type == VenueObject.Type.TABLE:
			table_occupied += venue_object.occupied_persons
			table_capacity += venue_object.capacity
		elif venue_object.type == VenueObject.Type.VIP:
			vip_occupied += venue_object.occupied_persons
			vip_capacity += venue_object.capacity

	var segment_stats: Array[Dictionary] = []
	for raw_segment in config.get_segments():
		var segment_id := str(raw_segment.get("id", ""))
		var history: Dictionary = segment_history.get(segment_id, {})
		var budgets: Array = history.get("budgets", [])
		var stays: Array = history.get("stays", [])
		var waits: Array = history.get("waits", [])
		segment_stats.append({
			"id": segment_id,
			"name": str(raw_segment.get("name", segment_id)),
			"color": str(raw_segment.get("color", "#94a3b8")),
			"active_groups": int(segment_active.get(segment_id, 0)),
			"active_persons": int(segment_persons.get(segment_id, 0)),
			"departures": int(history.get("departures", 0)),
			"happy": int(history.get("happy", 0)),
			"unhappy": int(history.get("unhappy", 0)),
			"avg_budget": _average(budgets),
			"median_budget": _median(budgets),
			"avg_stay": _average(stays),
			"avg_wait": _average(waits),
		})

	var revenue_window := 60.0
	var revenue_display_interval := maxf(0.1, config.get_float("revenue_display_interval_sec"))
	if _revenue_cache_at < 0.0 or now - _revenue_cache_at >= revenue_display_interval:
		var window_start := maxf(0.0, now - revenue_window)
		var window_revenue := state.revenue_since(window_start)
		var window_span := minf(revenue_window, maxf(now, 1.0))
		_cached_revenue_per_min = window_revenue / (window_span / 60.0)
		_revenue_cache_at = now
	var revenue_per_min := _cached_revenue_per_min
	var arrivals_per_min := state.counter(Metrics.ARRIVALS) / maxf(now, 1.0) * 60.0

	var prep_avg := state.counter(Metrics.PREP_TIME_SUM) / maxf(1.0, state.counter(Metrics.PREP_TIME_COUNT))
	var delivery_avg := state.counter(Metrics.DELIVERY_TIME_SUM) / maxf(1.0, state.counter(Metrics.DELIVERY_TIME_COUNT))
	var seating_avg := state.counter(Metrics.SEATING_TIME_SUM) / maxf(1.0, state.counter(Metrics.SEATING_TIME_COUNT))
	var wait_avg := state.counter(Metrics.WAIT_TIME_SUM) / maxf(1.0, state.counter(Metrics.WAIT_TIME_COUNT))

	var snapshot := {
		"time": now,
		"visits": {
			"potential_groups": int(state.counter(Metrics.POTENTIAL_GROUPS)),
			"visit_accepted": int(state.counter(Metrics.VISIT_ACCEPTED)),
			"visit_refused": int(state.counter(Metrics.VISIT_REFUSED_BEFORE_ENTRY)),
			"arrivals": int(state.counter(Metrics.ARRIVALS)),
			"refused_at_door": int(state.counter(Metrics.REFUSED_AT_DOOR)),
			"special_refused": int(state.counter(Metrics.SPECIAL_REFUSED)),
			"capacity_refusals": int(state.counter(Metrics.CAPACITY_REFUSALS)),
			"left_no_capacity": int(state.counter(Metrics.LEFT_NO_CAPACITY)),
			"left_impatient": int(state.counter(Metrics.LEFT_IMPATIENT)),
			"active_groups": active.size(),
			"active_persons": state.active_persons(),
			"arrivals_per_min": arrivals_per_min,
			"state_counts": state_counts,
		},
		"segments": segment_stats,
		"departures": {
			"happy": int(state.counter(Metrics.HAPPY_DEPARTURES)),
			"unhappy": int(state.counter(Metrics.UNHAPPY_DEPARTURES)),
		},
		"seating": {
			"bar_occupied": bar_occupied,
			"bar_capacity": bar_capacity,
			"table_occupied": table_occupied,
			"table_capacity": table_capacity,
			"vip_occupied": vip_occupied,
			"vip_capacity": vip_capacity,
			"shared_assignments": int(state.counter(Metrics.SHARED_TABLE_ASSIGNMENTS)),
			"vip_refusals": int(state.counter(Metrics.VIP_REFUSALS)),
			"wait_decisions": int(state.counter(Metrics.SEAT_WAIT_DECISIONS)),
			"leave_decisions": int(state.counter(Metrics.SEAT_LEAVE_DECISIONS)),
			"avg_seating_time": seating_avg,
			"avg_wait_time": wait_avg,
		},
		"orders": {
			"counts": order_counts,
			"created": int(state.counter(Metrics.ORDERS_CREATED)),
			"prepared": int(state.counter(Metrics.ORDERS_PREPARED)),
			"delivered": int(state.counter(Metrics.ORDERS_DELIVERED)),
			"paid": int(state.counter(Metrics.ORDERS_PAID)),
			"bar_paid": int(state.counter(Metrics.BAR_ORDERS_PAID)),
			"cancelled": int(state.counter(Metrics.ORDERS_CANCELLED)),
			"repeat": int(state.counter(Metrics.REPEAT_ORDERS)),
			"bar_queue": (bar_manager_queue()),
			"avg_prep_time": prep_avg,
			"avg_delivery_time": delivery_avg,
			"blocked_tasks": int(state.counter(Metrics.BLOCKED_TASKS)),
			"blocked_paths": int(state.counter(Metrics.BLOCKED_PATHS)),
			"avg_value": paid_value_sum / maxf(1.0, float(paid_count)),
		},
		"service": {
			"waitress_count": state.waitresses.size(),
			"waitress_states": waitress_states,
		},
		"economy": {
			"money": state.money,
			"total_revenue": state.total_revenue,
			"revenue_per_min": revenue_per_min,
			"popularity": state.popularity,
			"popularity_last_delta": state.popularity_last_delta,
			"popularity_last_reason": state.popularity_last_reason,
		},
		"dj": {
			"active": dj != null and dj.is_active(),
			"track": dj.current_track_id if dj != null else 0,
			"tracks": dj.effective_track_count() if dj != null else 0,
			"rotation_remaining": dj.rotation_remaining if dj != null else 0.0,
			"quality": dj.music_quality() if dj != null else 0.0,
		},
	}
	return snapshot


func bar_manager_queue() -> int:
	return int(state.counter("bar_queue_length"))


func _average(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += float(value)
	return total / values.size()


func _median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted_values: Array[float] = []
	for value in values:
		sorted_values.append(float(value))
	sorted_values.sort()
	var middle := int(sorted_values.size() / 2)
	if sorted_values.size() % 2 == 0:
		return (sorted_values[middle - 1] + sorted_values[middle]) * 0.5
	return sorted_values[middle]
