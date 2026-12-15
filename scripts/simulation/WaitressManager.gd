class_name WaitressManager
extends RefCounted

## Waitress state machines, task selection and service-level 1 / level 2
## behaviour. Global upgrades (pickup capacity, delivery capacity, level)
## are read from config on every decision.

var config: ConfigManager
var rng: SimulationRng
var state: SimulationState
var layout: LayoutManager
var logger: DecisionLogger
var order_manager: OrderManager
var bar_manager: BarManager
var economy: EconomyManager
var priority: ServicePriorityCalculator

const IDLE_RECHECK_SECONDS := 0.5
const WAIT_POLL_SECONDS := 0.5
const GOLDEN_ANGLE := 2.399963

var _idle_cells: Dictionary = {}


func _init(config_manager: ConfigManager, rng_service: SimulationRng, simulation_state: SimulationState,
		layout_manager: LayoutManager, decision_logger: DecisionLogger, orders: OrderManager,
		bar: BarManager, manager_economy: EconomyManager) -> void:
	config = config_manager
	rng = rng_service
	state = simulation_state
	layout = layout_manager
	logger = decision_logger
	order_manager = orders
	bar_manager = bar
	economy = manager_economy
	priority = ServicePriorityCalculator.new(config, rng)


func reset() -> void:
	_release_all_waitresses()
	state.waitresses.clear()
	_idle_cells.clear()
	sync_waitresses()


func service_unlocked() -> bool:
	return layout.has_bar()


func sync_waitresses() -> void:
	if not service_unlocked():
		if not state.waitresses.is_empty():
			_release_all_waitresses()
			state.waitresses.clear()
			logger.log("service", "waitress", 0, "Service deactivated: no bar", {})
		return
	var desired := config.get_int("waitress_count")
	while state.waitresses.size() > desired:
		var ids: Array = state.waitresses.keys()
		var remove_id: int = ids[ids.size() - 1]
		_release_waitress(state.waitresses[remove_id])
		state.waitresses.erase(remove_id)
		_idle_cells.erase(remove_id)
		logger.log("service", "waitress", remove_id, "Waitress removed", {"desired": desired})
	while state.waitresses.size() < desired:
		_spawn_waitress()


func _spawn_waitress() -> void:
	var waitress := Waitress.new()
	waitress.id = state.next_waitress_id
	state.next_waitress_id += 1
	var spawn_cell := _idle_cell_for(waitress.id)
	waitress.position = Vector2(spawn_cell) + Vector2(0.5, 0.5)
	waitress.prev_position = waitress.position
	waitress.cell = spawn_cell
	waitress.idle_cell = spawn_cell
	waitress.state = Waitress.State.IDLE
	waitress.timer = 0.25
	waitress.speed_cells_per_sec = _speed_cells_per_sec()
	state.waitresses[waitress.id] = waitress
	logger.log("service", "waitress", waitress.id, "Waitress spawned at the bar", {
		"count": state.waitresses.size(),
		"cell": spawn_cell,
		"pickup_capacity": config.get_int("pickup_capacity"),
		"delivery_capacity": config.get_int("delivery_capacity"),
		"level": config.get_int("service_experience_level"),
	})


func _release_waitress(waitress: Waitress) -> void:
	for order_id in waitress.collecting_orders:
		_release_order_claim(order_id, false)
	for order_id in waitress.waiting_order_ids:
		_release_order_claim(order_id, false)
	for order_id in waitress.carrying:
		if state.orders.has(order_id):
			var order: Order = state.orders[order_id]
			if order.state == Order.State.PICKED_UP:
				order.state = Order.State.READY
		_release_order_claim(order_id, true)
	waitress.collecting_orders.clear()
	waitress.waiting_order_ids.clear()
	waitress.carrying.clear()


func _release_all_waitresses() -> void:
	for waitress in state.waitresses.values():
		_release_waitress(waitress)


func _release_order_claim(order_id: int, force: bool) -> void:
	if not state.orders.has(order_id):
		return
	var order: Order = state.orders[order_id]
	if order.state == Order.State.PAID or order.state == Order.State.CANCELLED:
		return
	if force or order.waitress_id >= 0:
		order.waitress_id = -1


func tick(delta: float) -> void:
	sync_waitresses()
	for waitress in state.waitresses.values():
		_tick_waitress(waitress, delta)
	var idle_count := 0
	for waitress in state.waitresses.values():
		if waitress.state == Waitress.State.IDLE:
			idle_count += 1
	state.set_counter("waitresses_active", state.waitresses.size())
	state.set_counter("waitresses_idle", idle_count)


func _speed_cells_per_sec() -> float:
	var base := config.get_float("waitress_base_speed_px")
	var pct := config.get_float("waitress_movement_speed_pct") / 100.0
	var global_multiplier := config.get_float("movement_speed_multiplier")
	var cell_size := maxf(1.0, float(layout.venue_grid.cell_size_px))
	return maxf(0.1, base * pct * global_multiplier / cell_size)


func _tick_waitress(w: Waitress, delta: float) -> void:
	w.prev_position = w.position
	w.speed_cells_per_sec = _speed_cells_per_sec()
	w.timer = maxf(0.0, w.timer - delta)
	_cleanup_orders(w)

	match w.state:
		Waitress.State.IDLE, Waitress.State.SELECT_TASK:
			if w.timer > 0.0:
				return
			_select_task(w)
		Waitress.State.WALK_TO_TABLE:
			if _move_along_path(w, delta):
				_on_reached_table(w)
		Waitress.State.TAKE_ORDER:
			if w.timer <= 0.0:
				_finish_taking_order(w)
		Waitress.State.WALK_TO_BAR:
			if _move_along_path(w, delta):
				_on_reached_bar(w)
		Waitress.State.REGISTER_ORDER:
			if w.timer <= 0.0:
				_finish_registering(w)
		Waitress.State.WAIT_FOR_READY:
			if w.timer <= 0.0:
				_check_ready_orders(w)
		Waitress.State.PICKUP_BATCH:
			if w.timer <= 0.0:
				_finish_pickup(w)
		Waitress.State.DELIVER_BATCH:
			_tick_delivery(w, delta)
		Waitress.State.COLLECT_NEXT_ORDERS:
			_select_task(w)
		Waitress.State.BLOCKED:
			if w.timer <= 0.0:
				w.state = Waitress.State.IDLE
				w.timer = IDLE_RECHECK_SECONDS
				w.blocked_reason = ""
	w.cell = Vector2i(floori(w.position.x), floori(w.position.y))


func _cleanup_orders(w: Waitress) -> void:
	for order_id in w.collecting_orders.duplicate():
		if not _order_is_open(order_id) or (state.orders[order_id] as Order).state != Order.State.REQUESTED:
			w.collecting_orders.erase(order_id)
	for order_id in w.waiting_order_ids.duplicate():
		if not _order_is_open(order_id):
			w.waiting_order_ids.erase(order_id)
	for order_id in w.carrying.duplicate():
		if not _order_is_open(order_id) or (state.orders[order_id] as Order).state != Order.State.PICKED_UP:
			w.carrying.erase(order_id)


func _order_is_open(order_id: int) -> bool:
	if not state.orders.has(order_id):
		return false
	return (state.orders[order_id] as Order).is_open()


func _select_task(w: Waitress) -> void:
	if not w.carrying.is_empty():
		_route_next_delivery(w)
		return
	var task := _choose_task(w, false)
	if task.is_empty():
		_return_home(w)
		return
	if task["task_type"] == "delivery":
		w.bar_task_mode = "pickup"
		w.target_order_id = task["order"].id
		w.target_object_id = layout.get_bar().id if layout.get_bar() != null else -1
		if not _route_to_bar(w):
			_release_task(w, "bar unreachable")
			return
		w.state = Waitress.State.WALK_TO_BAR
		logger.log("service", "waitress", w.id, "Task selected: pickup ready batch", {
			"orders_ready": task["ready_count"],
			"score": task["score"],
			"distance": task["path_length"],
			"components": task["components"],
		})
		return

	var order: Order = task["order"]
	var venue_object := layout.find_object(order.object_id)
	if venue_object == null:
		_release_task(w, "table missing")
		return
	w.target_order_id = order.id
	w.target_object_id = venue_object.id
	w.bar_task_mode = ""
	if not _route_to_object(w, venue_object):
		_release_task(w, "table unreachable")
		return
	w.state = Waitress.State.WALK_TO_TABLE
	logger.log("service", "waitress", w.id, "Task selected: take order", {
		"order": order.id,
		"group": order.group_id,
		"table": venue_object.id,
		"score": task["score"],
		"distance": task["path_length"],
		"components": task["components"],
	})


func _choose_task(w: Waitress, requests_only: bool) -> Dictionary:
	var candidates: Array[Dictionary] = []
	var now := state.sim_time
	var max_distance := float(layout.width + layout.height)
	var origin := Vector2i(floori(w.position.x), floori(w.position.y))

	if not requests_only and config.get_int("delivery_capacity") > w.carrying.size():
		var ready_count := _count_ready_orders(w)
		if ready_count > 0:
			var bar := layout.get_bar()
			if bar != null:
				var route := layout.pathfinding.path_to_object(origin, bar)
				if route["reachable"]:
					var order := _first_ready_order(w)
					if order != null:
						var task := {
							"task_type": "delivery",
							"order": order,
							"group": state.groups.get(order.group_id),
							"path_length": int(route["length"]),
							"max_distance": max_distance,
							"ready_count": ready_count,
						}
						if task["group"] != null:
							candidates.append(_score_candidate_task(task, now))

	for order in state.orders.values():
		var typed_order: Order = order
		if typed_order.state != Order.State.REQUESTED or typed_order.source != "table":
			continue
		if typed_order.waitress_id >= 0:
			continue
		var group: GuestGroup = state.groups.get(typed_order.group_id)
		if group == null or not group.is_inside():
			continue
		if group.state != GuestGroup.State.SEATED:
			continue
		if w.collecting_orders.size() >= config.get_int("pickup_capacity"):
			break
		var venue_object := layout.find_object(typed_order.object_id)
		if venue_object == null:
			continue
		if _already_collecting_table(w, venue_object.id):
			continue
		var route := layout.pathfinding.path_to_object(origin, venue_object)
		if not route["reachable"]:
			state.add_counter(Metrics.BLOCKED_PATHS)
			continue
		var request_task := {
			"task_type": "order_request",
			"order": typed_order,
			"group": group,
			"path_length": int(route["length"]),
			"max_distance": max_distance,
			"object": venue_object,
		}
		candidates.append(_score_candidate_task(request_task, now))

	if candidates.is_empty():
		return {}
	var best: Dictionary = candidates[0]
	for candidate in candidates:
		if float(candidate["score"]) > float(best["score"]):
			best = candidate
	var summary: Array[Dictionary] = []
	for candidate in candidates:
		summary.append({
			"type": candidate["task_type"],
			"order": candidate["order"].id,
			"score": candidate["score"],
			"deterministic": candidate["components"]["deterministic"],
			"random": candidate["components"]["random"],
		})
	w.last_task_scores = summary
	logger.log("service", "waitress", w.id, "Task candidates evaluated", {
		"candidates": summary,
		"chosen": "%s #%d" % [best["task_type"], best["order"].id],
	})
	best["order"].waitress_id = w.id
	return best


func _score_candidate_task(task: Dictionary, now: float) -> Dictionary:
	var score_data := priority.score_task(task, now)
	task["components"] = score_data
	task["score"] = score_data["final"]
	return task


func _already_collecting_table(w: Waitress, object_id: int) -> bool:
	for order_id in w.collecting_orders:
		if state.orders.has(order_id):
			if (state.orders[order_id] as Order).object_id == object_id:
				return true
	return false


func _count_ready_orders(w: Waitress) -> int:
	var count := 0
	for order in state.orders.values():
		var typed_order: Order = order
		if typed_order.state == Order.State.READY and typed_order.source == "table" \
				and (typed_order.waitress_id < 0 or typed_order.waitress_id == w.id):
			count += 1
	return count


func _first_ready_order(w: Waitress) -> Order:
	var best: Order = null
	for order in state.orders.values():
		var typed_order: Order = order
		if typed_order.state != Order.State.READY or typed_order.source != "table":
			continue
		if typed_order.waitress_id >= 0 and typed_order.waitress_id != w.id:
			continue
		if best == null or typed_order.created_at < best.created_at:
			best = typed_order
	return best


func _release_task(w: Waitress, reason: String) -> void:
	if w.target_order_id >= 0 and state.orders.has(w.target_order_id):
		var order: Order = state.orders[w.target_order_id]
		if order.waitress_id == w.id and order.state != Order.State.CANCELLED:
			order.waitress_id = -1
	w.target_order_id = -1
	_block(w, reason)


func _block(w: Waitress, reason: String) -> void:
	w.state = Waitress.State.BLOCKED
	w.timer = maxf(0.1, config.get_float("path_recalc_interval_sec"))
	w.blocked_reason = reason
	w.path.clear()
	w.path_index = 0
	state.add_counter(Metrics.BLOCKED_TASKS)
	logger.log("pathfinding", "waitress", w.id, "Waitress task blocked", {
		"reason": reason,
		"cell": w.cell,
	})


func _on_reached_table(w: Waitress) -> void:
	if w.target_order_id < 0:
		w.state = Waitress.State.IDLE
		return
	var order: Order = state.orders.get(w.target_order_id)
	if order == null or order.state != Order.State.REQUESTED:
		_release_task(w, "order no longer available")
		return
	w.state = Waitress.State.TAKE_ORDER
	w.timer = config.get_float("interaction_time_sec")


func _finish_taking_order(w: Waitress) -> void:
	var order: Order = state.orders.get(w.target_order_id)
	if order != null and order.state == Order.State.REQUESTED:
		var group: GuestGroup = state.groups.get(order.group_id)
		if group != null and group.is_inside():
			order.waitress_id = w.id
			w.collecting_orders.append(order.id)
			logger.log("service", "waitress", w.id, "Order taken from table", {
				"order": order.id,
				"table": order.object_id,
				"collecting": w.collecting_orders.size(),
			})
		else:
			release_order_claim(order.id)
	else:
		release_order_claim(w.target_order_id)
	w.target_order_id = -1

	var pickup_capacity := config.get_int("pickup_capacity")
	if w.collecting_orders.size() < pickup_capacity:
		var next_task := _choose_task(w, true)
		if not next_task.is_empty():
			var next_order: Order = next_task["order"]
			var next_object := layout.find_object(next_order.object_id)
			if next_object != null and _route_to_object(w, next_object):
				w.target_order_id = next_order.id
				w.target_object_id = next_object.id
				w.state = Waitress.State.WALK_TO_TABLE
				return
	_go_to_bar(w, "register")


func _go_to_bar(w: Waitress, mode: String) -> void:
	var bar := layout.get_bar()
	if bar == null:
		_block(w, "bar missing")
		return
	if not _route_to_bar(w):
		_block(w, "bar unreachable")
		return
	w.bar_task_mode = mode
	w.state = Waitress.State.WALK_TO_BAR


func _route_to_bar(w: Waitress) -> bool:
	var idle := _idle_cell_for(w.id)
	w.idle_cell = idle
	return _route_to_cell(w, idle)


func _route_to_cell(w: Waitress, cell: Vector2i) -> bool:
	if layout.venue_grid == null or cell == Vector2i(-1, -1):
		return false
	var origin := Vector2i(floori(w.position.x), floori(w.position.y))
	var path := layout.pathfinding.find_path(origin, cell)
	if path.is_empty():
		return false
	w.path.clear()
	for step in path:
		w.path.append(step)
	w.path_index = 1 if w.path.size() > 1 else 0
	return true


func _on_reached_bar(w: Waitress) -> void:
	if w.bar_task_mode == "pickup":
		w.state = Waitress.State.PICKUP_BATCH
		w.timer = config.get_float("interaction_time_sec")
	elif w.bar_task_mode == "home":
		_idle_at_bar(w)
	else:
		w.state = Waitress.State.REGISTER_ORDER
		w.timer = config.get_float("interaction_time_sec")


func _finish_registering(w: Waitress) -> void:
	var registered := 0
	for order_id in w.collecting_orders:
		if not state.orders.has(order_id):
			continue
		var order: Order = state.orders[order_id]
		if order.state != Order.State.REQUESTED:
			continue
		order.state = Order.State.QUEUED
		order.waitress_id = w.id
		w.waiting_order_ids.append(order_id)
		bar_manager.enqueue(order)
		registered += 1
	w.collecting_orders.clear()
	if registered == 0:
		_idle_at_bar(w)
		return
	logger.log("service", "waitress", w.id, "Orders registered at bar", {
		"count": registered,
		"waiting_for_ready": w.waiting_order_ids.size(),
	})
	w.state = Waitress.State.WAIT_FOR_READY
	w.timer = WAIT_POLL_SECONDS


func _check_ready_orders(w: Waitress) -> void:
	if w.waiting_order_ids.is_empty():
		w.state = Waitress.State.IDLE
		w.timer = IDLE_RECHECK_SECONDS
		return
	var ready_count := 0
	for order_id in w.waiting_order_ids:
		if state.orders.has(order_id):
			if (state.orders[order_id] as Order).state == Order.State.READY:
				ready_count += 1
	if ready_count > 0:
		w.state = Waitress.State.PICKUP_BATCH
		w.timer = config.get_float("interaction_time_sec")
		w.bar_task_mode = "pickup"
		return
	w.timer = WAIT_POLL_SECONDS


func _finish_pickup(w: Waitress) -> void:
	var capacity := config.get_int("delivery_capacity")
	var candidates: Array[Order] = []
	for order in state.orders.values():
		var typed_order: Order = order
		if typed_order.state != Order.State.READY or typed_order.source != "table":
			continue
		if typed_order.waitress_id >= 0 and typed_order.waitress_id != w.id:
			continue
		candidates.append(typed_order)
	candidates.sort_custom(func(a: Order, b: Order) -> bool: return a.created_at < b.created_at)
	var picked := 0
	for order in candidates:
		if picked >= capacity:
			break
		order.state = Order.State.PICKED_UP
		order.picked_up_at = state.sim_time
		order.waitress_id = w.id
		w.carrying.append(order.id)
		w.waiting_order_ids.erase(order.id)
		picked += 1
	if picked > 0:
		logger.log("service", "waitress", w.id, "Ready batch picked up", {
			"count": picked,
			"delivery_capacity": capacity,
			"carrying": w.carrying.size(),
		})
	if w.carrying.is_empty():
		if not w.waiting_order_ids.is_empty():
			# Registered orders are still in preparation; stay at the bar
			# instead of abandoning the claim.
			w.state = Waitress.State.WAIT_FOR_READY
			w.timer = WAIT_POLL_SECONDS
		else:
			_idle_at_bar(w)
		return
	w.bar_task_mode = ""
	_route_next_delivery(w)


func _route_next_delivery(w: Waitress) -> void:
	for order_id in w.carrying.duplicate():
		if not state.orders.has(order_id):
			w.carrying.erase(order_id)
			continue
		var order: Order = state.orders[order_id]
		if order.state != Order.State.PICKED_UP:
			w.carrying.erase(order_id)
			continue
		var venue_object := layout.find_object(order.object_id)
		if venue_object == null:
			order_manager.cancel_order(order.id, "table missing before delivery")
			w.carrying.erase(order_id)
			continue
		if not _route_to_object(w, venue_object):
			_block(w, "delivery table unreachable")
			return
		w.target_order_id = order.id
		w.target_object_id = venue_object.id
		w.state = Waitress.State.DELIVER_BATCH
		w.timer = 0.0
		w.bar_task_mode = ""
		logger.log("service", "waitress", w.id, "Delivering to table", {
			"order": order.id,
			"table": venue_object.id,
			"carrying": w.carrying.size(),
		})
		return
	_return_home(w)


func _tick_delivery(w: Waitress, delta: float) -> void:
	if w.path_index < w.path.size():
		_move_along_path(w, delta)
		if w.path_index < w.path.size():
			return
		w.timer = config.get_float("interaction_time_sec")
		return
	if w.timer > 0.0:
		return
	var target_table := w.target_object_id
	if target_table < 0:
		w.state = Waitress.State.IDLE
		return
	var delivered: Array[int] = []
	var amount := 0.0
	for order_id in w.carrying.duplicate():
		if not state.orders.has(order_id):
			w.carrying.erase(order_id)
			continue
		var order: Order = state.orders[order_id]
		if order.state != Order.State.PICKED_UP:
			w.carrying.erase(order_id)
			continue
		if order.object_id != target_table:
			continue
		var group: GuestGroup = state.groups.get(order.group_id)
		if group == null or not group.is_inside():
			order_manager.cancel_order(order.id, "guest left before delivery")
			w.carrying.erase(order_id)
			continue
		order_manager.mark_delivered(order)
		amount += economy.pay_order(order, group, "table delivery")
		w.carrying.erase(order_id)
		delivered.append(order.id)
	if delivered.is_empty():
		w.target_object_id = -1
		if w.carrying.is_empty():
			w.state = Waitress.State.IDLE
			w.timer = IDLE_RECHECK_SECONDS
		else:
			_route_next_delivery(w)
		return

	logger.log("service", "waitress", w.id, "Batch delivered and paid", {
		"table": target_table,
		"orders": delivered,
		"amount": amount,
		"carrying_left": w.carrying.size(),
	})
	w.target_order_id = -1
	w.target_object_id = -1
	if not w.carrying.is_empty():
		_route_next_delivery(w)
		return
	if not w.waiting_order_ids.is_empty():
		logger.log("service", "waitress", w.id, "Returning for remaining registered orders", {
			"waiting": w.waiting_order_ids.size(),
		})
		_go_to_bar(w, "pickup")
		return

	# The bar is the waitress home anchor: after the delivery batch she
	# always walks back before looking for new work.
	logger.log("service", "waitress", w.id, "Returning to the bar after delivery", {})
	_return_home(w)


func release_order_claim(order_id: int) -> void:
	if state.orders.has(order_id):
		var order: Order = state.orders[order_id]
		if order.state != Order.State.PAID and order.state != Order.State.CANCELLED:
			order.waitress_id = -1


func _idle_cell_for(waitress_id: int) -> Vector2i:
	if _idle_cells.has(waitress_id):
		var cached: Vector2i = _idle_cells[waitress_id]
		if layout.venue_grid.is_walkable(cached) and _cell_near_bar(cached):
			return cached
		_idle_cells.erase(waitress_id)
	var bar := layout.get_bar()
	if bar == null:
		return layout.entrance
	# Spread staff around the bar on the second ring, outside the guest slots.
	var candidates := _staff_cells(bar)
	if candidates.is_empty():
		var fallback := bar.access_points[0] if not bar.access_points.is_empty() else layout.entrance
		_idle_cells[waitress_id] = fallback
		return fallback
	var angle := PI * 0.5 + float(waitress_id) * GOLDEN_ANGLE
	var look_at := bar.center_cells() + Vector2(cos(angle), sin(angle)) * 4.0
	var sorted := candidates.duplicate()
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (Vector2(a) + Vector2(0.5, 0.5)).distance_squared_to(look_at) \
			< (Vector2(b) + Vector2(0.5, 0.5)).distance_squared_to(look_at)
	)
	var reserved := _reserved_idle_cells(waitress_id)
	var chosen: Vector2i = sorted[0]
	for candidate in sorted:
		if not reserved.has(candidate):
			chosen = candidate
			break
	_idle_cells[waitress_id] = chosen
	return chosen


func _staff_cells(bar: VenueObject) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var radius := 2
	for x in range(bar.cell.x - radius, bar.cell.x + bar.footprint.x + radius):
		for y in range(bar.cell.y - radius, bar.cell.y + bar.footprint.y + radius):
			var cell := Vector2i(x, y)
			if not layout.venue_grid.is_walkable(cell):
				continue
			if bar.access_points.has(cell):
				continue
			var point := Vector2(cell) + Vector2(0.5, 0.5)
			var closest := Vector2(
				clampf(point.x, float(bar.cell.x), float(bar.cell.x + bar.footprint.x)),
				clampf(point.y, float(bar.cell.y), float(bar.cell.y + bar.footprint.y)))
			var distance := point.distance_to(closest)
			if distance < 1.5 or distance > 3.2:
				continue
			cells.append(cell)
	return cells


func _reserved_idle_cells(except_id: int) -> Dictionary:
	var reserved: Dictionary = {}
	for raw_id in _idle_cells.keys():
		var id := int(raw_id)
		if id == except_id or not state.waitresses.has(id):
			continue
		reserved[_idle_cells[raw_id]] = true
	return reserved


func _cell_near_bar(cell: Vector2i) -> bool:
	var bar := layout.get_bar()
	if bar == null:
		return false
	var rect := Rect2(Vector2(bar.cell), Vector2(bar.footprint))
	var point := Vector2(cell) + Vector2(0.5, 0.5)
	var closest := Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y))
	return point.distance_to(closest) <= 4.0


func _at_bar(w: Waitress) -> bool:
	var idle := _idle_cell_for(w.id)
	return w.position.distance_to(Vector2(idle) + Vector2(0.5, 0.5)) < 0.6


func _level2_instant_selection() -> bool:
	return config.get_int("service_experience_level") >= 2 \
		and config.get_bool("enable_level2_post_delivery_collection")


func _idle_at_bar(w: Waitress) -> void:
	w.state = Waitress.State.IDLE
	w.timer = 0.0 if _level2_instant_selection() else IDLE_RECHECK_SECONDS
	w.target_order_id = -1
	w.target_object_id = -1
	w.bar_task_mode = ""
	w.path.clear()
	w.path_index = 0


func _return_home(w: Waitress) -> void:
	if layout.get_bar() == null or _at_bar(w):
		_idle_at_bar(w)
		return
	_go_to_bar(w, "home")


func _route_to_object(w: Waitress, venue_object: VenueObject) -> bool:
	if venue_object == null:
		return false
	var origin := Vector2i(floori(w.position.x), floori(w.position.y))
	var route := layout.pathfinding.path_to_object(origin, venue_object)
	if not route["reachable"] or route["path"].is_empty():
		return false
	w.path.clear()
	for cell in route["path"]:
		w.path.append(cell)
	w.path_index = 1 if w.path.size() > 1 else 0
	return true


func _move_along_path(w: Waitress, delta: float) -> bool:
	if w.path.is_empty() or w.path_index >= w.path.size():
		return true
	var remaining := w.speed_cells_per_sec * delta
	while remaining > 0.0 and w.path_index < w.path.size():
		var target := Vector2(w.path[w.path_index]) + Vector2(0.5, 0.5)
		var distance := w.position.distance_to(target)
		if distance <= remaining:
			w.position = target
			remaining -= distance
			w.path_index += 1
		else:
			var direction := (target - w.position).normalized()
			w.position += direction * remaining
			remaining = 0.0
	w.cell = Vector2i(floori(w.position.x), floori(w.position.y))
	return w.path_index >= w.path.size()
