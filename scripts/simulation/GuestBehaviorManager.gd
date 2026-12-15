class_name GuestBehaviorManager
extends RefCounted

## Guest state machine: walking, waiting, ordering, staying and leaving.
## It only mutates SimulationState and delegates orders to OrderManager.

signal group_departed(group: GuestGroup)

var config: ConfigManager
var rng: SimulationRng
var state: SimulationState
var layout: LayoutManager
var logger: DecisionLogger
var order_manager: OrderManager
var popularity: PopularityManager


func _init(config_manager: ConfigManager, rng_service: SimulationRng, simulation_state: SimulationState,
		layout_manager: LayoutManager, decision_logger: DecisionLogger, orders: OrderManager,
		popularity_manager: PopularityManager) -> void:
	config = config_manager
	rng = rng_service
	state = simulation_state
	layout = layout_manager
	logger = decision_logger
	order_manager = orders
	popularity = popularity_manager


func reset() -> void:
	pass


func tick(delta: float) -> void:
	var snapshot: Array[GuestGroup] = []
	for group in state.groups.values():
		snapshot.append(group)
	for group in snapshot:
		if group.state == GuestGroup.State.DEPARTED or group.state == GuestGroup.State.REFUSED:
			continue
		group.prev_position = group.position
		_tick_group(group, delta)


func _tick_group(group: GuestGroup, delta: float) -> void:
	match group.state:
		GuestGroup.State.WALKING_IN:
			if not group.path.is_empty() and _move_group(group, delta):
				group.path.clear()
				group.path_index = 0
		GuestGroup.State.WALKING_TO_SEAT:
			if _move_group(group, delta):
				_on_reached_seat(group)
		GuestGroup.State.WAITING_FOR_SEAT:
			_tick_waiting(group, delta)
		GuestGroup.State.SEATED, GuestGroup.State.STANDING_AT_BAR:
			_tick_seated(group, delta)
		GuestGroup.State.LEAVING:
			_tick_leaving(group, delta)


func _on_reached_seat(group: GuestGroup) -> void:
	group.position = group.seat_target_position
	group.seated_at = state.sim_time
	group.next_patience_check = state.sim_time
	group.next_order_in = config.get_float("first_order_delay_sec")
	group.state = GuestGroup.State.STANDING_AT_BAR if group.seat_kind == "bar" else GuestGroup.State.SEATED
	logger.log("guest", "group", group.id, "Guest settled at %s" % group.seat_kind, {
		"seat": group.seat_object_id,
		"wait_time": group.total_wait_time,
		"satisfaction": group.satisfaction,
	})


func _tick_waiting(group: GuestGroup, delta: float) -> void:
	group.patience_remaining = maxf(0.0, group.patience_remaining - delta)
	var loss_per_minute := config.get_float("satisfaction_loss_while_waiting")
	group.satisfaction = clampf(group.satisfaction - loss_per_minute * (delta / 60.0), 0.0, 1.0)
	if group.patience_remaining > 0.0:
		return
	if state.sim_time < group.next_patience_check:
		return
	group.next_patience_check = state.sim_time + config.get_float("patience_check_interval_sec")
	var leave_chance := config.get_float("leave_after_patience_chance_pct") / 100.0
	if rng.get_stream("guests").randf() >= leave_chance:
		logger.log("guest", "group", group.id, "Patience exhausted but staying", {
			"patience": group.patience_total,
			"satisfaction": group.satisfaction,
		})
		return
	state.add_counter(Metrics.LEFT_IMPATIENT)
	group.total_wait_time += maxf(0.0, state.sim_time - group.wait_started_at)
	state.add_counter(Metrics.WAIT_TIME_SUM, group.total_wait_time)
	state.add_counter(Metrics.WAIT_TIME_COUNT)
	logger.log("guest", "group", group.id, "Guest left: patience exhausted", {
		"waited": group.total_wait_time,
		"patience": group.patience_total,
	})
	_start_leaving(group, false)


func _tick_seated(group: GuestGroup, delta: float) -> void:
	group.stay_remaining = maxf(0.0, group.stay_remaining - delta)
	if group.stay_remaining <= 0.0:
		var threshold := config.get_float("happy_departure_satisfaction_threshold")
		var happy := group.satisfaction >= threshold
		logger.log("guest", "group", group.id, "Stay complete", {
			"stay": group.stay_total,
			"satisfaction": group.satisfaction,
			"happy": happy,
		})
		_start_leaving(group, happy)
		return

	group.next_order_in -= delta
	if group.next_order_in > 0.0:
		return
	group.next_order_in = _next_order_interval()
	if group.has_pending_order(state.orders):
		return
	if group.remaining_budget < 1.0:
		return

	var is_repeat := group.times_ordered > 0
	if is_repeat:
		var repeat_chance := config.get_float("additional_order_chance_pct") / 100.0
		if rng.get_stream("orders").randf() >= repeat_chance:
			return
	var source := "bar" if group.seat_kind == "bar" else "table"
	var order := order_manager.create_order(group, source)
	if order != null:
		logger.log("guest", "group", group.id, "Guest placed an order", {
			"order": order.id,
			"source": source,
			"times_ordered": group.times_ordered,
			"remaining_budget": group.remaining_budget,
		})


func _next_order_interval() -> float:
	var base := config.get_float("repeat_order_base_interval_sec")
	var randomness := config.get_float("repeat_order_interval_randomness_pct") / 100.0
	return maxf(5.0, base * (1.0 + rng.get_stream("orders").randf_range(-randomness, randomness)))


func _start_leaving(group: GuestGroup, happy: bool) -> void:
	if group.seat_object_id >= 0:
		var venue_object := layout.find_object(group.seat_object_id)
		if venue_object != null:
			venue_object.remove_group(group.id, group.size)
		group.seat_object_id = -1
	order_manager.cancel_group_orders(group, "guest leaving")
	group.state = GuestGroup.State.LEAVING
	group.happy_departure = happy
	if not _route_to_entrance(group):
		logger.log("pathfinding", "group", group.id, "No exit path; removing guest", {
			"cell": Vector2i(floori(group.position.x), floori(group.position.y)),
		})
		state.add_counter(Metrics.BLOCKED_PATHS)
		_finalize_departure(group)


func _tick_leaving(group: GuestGroup, delta: float) -> void:
	if group.path.is_empty() or group.path_index >= group.path.size():
		if not _route_to_entrance(group):
			logger.log("pathfinding", "group", group.id, "No exit path while leaving; removing guest", {
				"cell": Vector2i(floori(group.position.x), floori(group.position.y)),
			})
			state.add_counter(Metrics.BLOCKED_PATHS)
			_finalize_departure(group)
			return
	if _move_group(group, delta):
		_finalize_departure(group)


func _finalize_departure(group: GuestGroup) -> void:
	if group.state == GuestGroup.State.DEPARTED:
		return
	group.state = GuestGroup.State.DEPARTED
	state.groups.erase(group.id)
	if group.happy_departure:
		state.add_counter(Metrics.HAPPY_DEPARTURES)
		popularity.record_happy_departure(group)
	else:
		state.add_counter(Metrics.UNHAPPY_DEPARTURES)
		popularity.record_unhappy_departure(group)
	logger.log("guest", "group", group.id, "Guest departed", {
		"happy": group.happy_departure,
		"satisfaction": group.satisfaction,
		"budget_left": group.remaining_budget,
		"orders": group.times_ordered,
		"stay": group.stay_total,
	})
	group_departed.emit(group)


func _route_to_entrance(group: GuestGroup) -> bool:
	var origin := Vector2i(floori(group.position.x), floori(group.position.y))
	var path := layout.pathfinding.find_path(origin, layout.entrance)
	if path.is_empty():
		return false
	group.path.clear()
	for cell in path:
		group.path.append(cell)
	group.path_index = 1 if group.path.size() > 1 else 0
	return true


func _move_group(group: GuestGroup, delta: float) -> bool:
	if group.path.is_empty() or group.path_index >= group.path.size():
		return true
	var cell_size := maxf(1.0, float(layout.venue_grid.cell_size_px))
	var speed := config.get_float("guest_speed_px") * config.get_float("movement_speed_multiplier") / cell_size
	var remaining := speed * delta
	while remaining > 0.0 and group.path_index < group.path.size():
		var target := Vector2(group.path[group.path_index]) + Vector2(0.5, 0.5)
		var distance := group.position.distance_to(target)
		if distance <= remaining:
			group.position = target
			remaining -= distance
			group.path_index += 1
		else:
			var direction := (target - group.position).normalized()
			group.position += direction * remaining
			remaining = 0.0
	return group.path_index >= group.path.size()
