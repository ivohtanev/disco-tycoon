class_name GuestBehaviorManager
extends RefCounted

## Guest state machine: walking, waiting, ordering, staying and leaving.
## It only mutates SimulationState and delegates orders to OrderManager.
## Groups decide as one entity, but every person walks to its own seat slot
## on its own path.

signal group_departed(group: GuestGroup)

const MEMBER_MIN_SEPARATION := 0.42
const MEMBER_STUCK_LIMIT := 2.0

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
		for member in group.members:
			member.prev_position = member.position
		_tick_group(group, delta)


func _tick_group(group: GuestGroup, delta: float) -> void:
	match group.state:
		GuestGroup.State.WALKING_IN:
			if not group.path.is_empty() and _move_group(group, delta):
				group.path.clear()
				group.path_index = 0
		GuestGroup.State.WALKING_TO_SEAT:
			var anchor_done := _move_group(group, delta)
			var members_done := _move_members(group, delta)
			if anchor_done and members_done:
				_on_reached_seat(group)
		GuestGroup.State.WAITING_FOR_SEAT:
			_tick_waiting(group, delta)
		GuestGroup.State.SEATED, GuestGroup.State.STANDING_AT_BAR:
			_tick_seated(group, delta)
		GuestGroup.State.LEAVING:
			_tick_leaving(group, delta)


func _on_reached_seat(group: GuestGroup) -> void:
	group.position = group.seat_target_position
	for member in group.members:
		if member.seat_slot < 0:
			continue
		member.position = member.target_position
		member.prev_position = member.target_position
		member.arrived = true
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
		# Keep seat_object_id set while leaving so the table/bar slots stay
		# reserved until the group is fully gone.
	order_manager.cancel_group_orders(group, "guest leaving")
	group.state = GuestGroup.State.LEAVING
	group.happy_departure = happy
	_plan_member_exits(group)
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
	var anchor_done := _move_group(group, delta)
	var members_done := _move_members(group, delta)
	if anchor_done and members_done:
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
	var remaining := _guest_speed_cells() * delta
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


func _guest_speed_cells() -> float:
	var cell_size := maxf(1.0, float(layout.venue_grid.cell_size_px))
	return config.get_float("guest_speed_px") * config.get_float("movement_speed_multiplier") / cell_size


func _move_members(group: GuestGroup, delta: float) -> bool:
	if group.members.size() != group.size:
		return true
	var all_arrived := true
	for member in group.members:
		if member.arrived or not member.has_route():
			continue
		if member.start_delay > 0.0:
			member.start_delay = maxf(0.0, member.start_delay - delta)
			all_arrived = false
			continue
		if not _move_member(group, member, delta):
			all_arrived = false
	return all_arrived


func _move_member(group: GuestGroup, member: GuestMember, delta: float) -> bool:
	# Gentle start/stop easing: accelerate from a standstill and settle softly
	# as the member approaches its slot.
	var ramp := 0.35 + 0.65 * Easing.of("ease_in_out_sine",
		clampf(member.travel_time / 0.35, 0.0, 1.0))
	var distance_to_target := member.position.distance_to(member.target_position)
	if distance_to_target < 0.9:
		ramp *= clampf(0.35 + 0.65 * distance_to_target / 0.9, 0.35, 1.0)
	var remaining := _guest_speed_cells() * member.speed_factor * delta * ramp
	var moved := false
	while remaining > 0.0001:
		var target := member.target_position
		if member.path_index < member.path.size():
			target = Vector2(member.path[member.path_index]) + Vector2(0.5, 0.5)
		var distance := member.position.distance_to(target)
		if distance <= 0.0001:
			if member.path_index < member.path.size():
				member.path_index += 1
				continue
			break
		var step := minf(remaining, distance)
		var candidate := member.position + (target - member.position) / distance * step
		if not _member_space_free(group, member, candidate):
			member.stuck_time += delta
			if member.stuck_time < MEMBER_STUCK_LIMIT:
				break
		else:
			member.stuck_time = 0.0
		member.position = candidate
		moved = true
		remaining -= step
	if member.path_index >= member.path.size() \
			and member.position.distance_to(member.target_position) <= 0.02:
		member.position = member.target_position
		member.arrived = true
		member.travel_time = 0.0
	if moved:
		member.stuck_time = 0.0
		member.travel_time += delta
	else:
		member.travel_time = maxf(0.0, member.travel_time - delta * 0.5)
	return member.arrived


func _member_space_free(group: GuestGroup, member: GuestMember, candidate: Vector2) -> bool:
	for other in group.members:
		if other == member or other.arrived:
			continue
		if other.position.distance_to(candidate) < MEMBER_MIN_SEPARATION:
			return false
	# Keep separate groups from stacking into one icon while they walk. The
	# older group has right of way, so two groups can never block each other.
	for raw_group in state.groups.values():
		var other_group: GuestGroup = raw_group
		if other_group.id == group.id or other_group.id > group.id:
			continue
		for other in other_group.members:
			if other.arrived or not other.has_route():
				continue
			if other.position.distance_to(candidate) < MEMBER_MIN_SEPARATION:
				return false
	return true


func _plan_member_exits(group: GuestGroup) -> void:
	if group.members.size() != group.size or not group.has_active_members():
		return
	var targets := _exit_targets(group.size)
	var order: Array[int] = []
	for i in group.size:
		order.append(i)
	var entrance_center := Vector2(layout.entrance) + Vector2(0.5, 0.5)
	order.sort_custom(func(a: int, b: int) -> bool:
		return group.members[a].position.distance_to(entrance_center) \
			< group.members[b].position.distance_to(entrance_center)
	)
	for rank in order.size():
		var member := group.members[order[rank]]
		member.arrived = false
		member.stuck_time = 0.0
		member.travel_time = 0.0
		member.start_delay = float(rank) * 0.1
		member.target_position = targets[rank % targets.size()]
		var start_cell := layout.venue_grid.nearest_walkable(
			Vector2i(floori(member.position.x), floori(member.position.y)))
		var target_cell := layout.venue_grid.nearest_walkable(
			Vector2i(floori(member.target_position.x), floori(member.target_position.y)))
		member.path.clear()
		if start_cell != Vector2i(-1, -1) and target_cell != Vector2i(-1, -1):
			for cell in layout.pathfinding.find_path(start_cell, target_cell):
				member.path.append(cell)
		member.path_index = 1 if member.path.size() > 1 else 0


func _exit_targets(count: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var cells: Array[Vector2i] = []
	var radius := 0
	while cells.size() < count and radius <= 6:
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := layout.entrance + Vector2i(dx, dy)
				if layout.venue_grid.is_walkable(cell) and not cells.has(cell):
					cells.append(cell)
		radius += 1
	for cell in cells:
		result.append(Vector2(cell) + Vector2(0.5, 0.5))
	if result.is_empty():
		result.append(Vector2(layout.entrance) + Vector2(0.5, 0.5))
	return result
