class_name BarManager
extends RefCounted

## Bar order queue with independent bartender count and preparation slots.
## Bartender count controls parallelism; bar speed level controls the
## duration of each individual preparation.

var config: ConfigManager
var rng: SimulationRng
var state: SimulationState
var economy: EconomyManager
var logger: DecisionLogger

var queue: Array[int] = []
var active_slots: Array[int] = []
var direct_pickup: Dictionary = {}


func _init(config_manager: ConfigManager, rng_service: SimulationRng, simulation_state: SimulationState,
		manager_economy: EconomyManager, decision_logger: DecisionLogger) -> void:
	config = config_manager
	rng = rng_service
	state = simulation_state
	economy = manager_economy
	logger = decision_logger


func reset() -> void:
	queue.clear()
	active_slots.clear()
	direct_pickup.clear()
	_sync_slots()


func total_slots() -> int:
	return maxi(1, config.get_int("bartender_count") * config.get_int("parallel_slots_per_bartender"))


func _sync_slots() -> void:
	var desired := total_slots()
	while active_slots.size() < desired:
		active_slots.append(-1)
	while active_slots.size() > desired:
		var removed: int = active_slots.pop_back()
		if removed >= 0:
			queue.push_front(removed)


func enqueue(order: Order) -> void:
	if order == null or not order.is_open():
		return
	if queue.has(order.id) or active_slots.has(order.id):
		return
	order.state = Order.State.QUEUED
	order.queued_at = state.sim_time if order.queued_at < 0.0 else order.queued_at
	queue.append(order.id)
	state.add_counter(Metrics.ORDERS_QUEUED)
	logger.log("bar", "order", order.id, "Order queued at bar", {
		"queue": queue.size(),
		"source": order.source,
		"slots": total_slots(),
	})


func remove_order(order_id: int) -> void:
	queue.erase(order_id)
	for i in active_slots.size():
		if active_slots[i] == order_id:
			active_slots[i] = -1
	direct_pickup.erase(order_id)


func tick(delta: float) -> void:
	_sync_slots()
	_fill_slots()
	for i in active_slots.size():
		var order_id := active_slots[i]
		if order_id < 0:
			continue
		if not state.orders.has(order_id):
			active_slots[i] = -1
			continue
		var order: Order = state.orders[order_id]
		if order.state != Order.State.PREPARING:
			active_slots[i] = -1
			continue
		order.prep_remaining -= delta
		if order.prep_remaining <= 0.0:
			_complete_order(order, i)
	_tick_direct_pickups(delta)
	state.set_counter("bar_queue_length", queue.size())
	state.set_counter("bar_active_preparations", _count_active_slots())


func _fill_slots() -> void:
	for i in active_slots.size():
		if active_slots[i] >= 0 or queue.is_empty():
			continue
		var order_id: int = queue.pop_front()
		if not state.orders.has(order_id):
			continue
		var order: Order = state.orders[order_id]
		if order.state != Order.State.QUEUED:
			continue
		_start_preparation(order, i)


func _start_preparation(order: Order, slot: int) -> void:
	var base := config.get_float("base_preparation_time_sec")
	var randomness := config.get_float("preparation_time_randomness_pct") / 100.0
	var noise := 1.0 + rng.get_stream("orders").randf_range(-randomness, randomness)
	var speed_level := config.get_int("bar_speed_level")
	var reduction := (config.get_float("bar_speed_per_level_pct") / 100.0) * speed_level
	var speed_factor := clampf(1.0 - reduction, 0.1, 1.0)
	order.prep_time = base * noise * speed_factor
	order.prep_remaining = order.prep_time
	order.state = Order.State.PREPARING
	order.bar_slot = slot
	active_slots[slot] = order.id
	logger.log("bar", "order", order.id, "Preparation started", {
		"prep_time": order.prep_time,
		"slot": slot,
		"speed_factor": speed_factor,
	})


func _complete_order(order: Order, slot: int) -> void:
	order.state = Order.State.READY
	order.ready_at = state.sim_time
	order.bar_slot = -1
	active_slots[slot] = -1
	state.add_counter(Metrics.ORDERS_PREPARED)
	state.add_counter(Metrics.PREP_TIME_SUM, order.prep_time)
	state.add_counter(Metrics.PREP_TIME_COUNT)
	logger.log("bar", "order", order.id, "Order ready", {
		"prep_time": order.prep_time,
		"source": order.source,
	})
	if order.source == "bar":
		direct_pickup[order.id] = config.get_float("bar_pickup_delay_sec")


func _tick_direct_pickups(delta: float) -> void:
	var finished: Array[int] = []
	for order_id in direct_pickup.keys():
		var remaining: float = float(direct_pickup[order_id]) - delta
		direct_pickup[order_id] = remaining
		if remaining > 0.0:
			continue
		finished.append(order_id)
	for order_id in finished:
		direct_pickup.erase(order_id)
		if not state.orders.has(order_id):
			continue
		var order: Order = state.orders[order_id]
		if order.state != Order.State.READY:
			continue
		var group: GuestGroup = state.groups.get(order.group_id)
		if group == null or not group.is_inside() or group.state == GuestGroup.State.LEAVING:
			order.state = Order.State.CANCELLED
			state.add_counter(Metrics.ORDERS_CANCELLED)
			logger.log("orders", "order", order.id, "Bar order cancelled: guest left", {})
			continue
		order.state = Order.State.PICKED_UP
		order.picked_up_at = state.sim_time
		economy.pay_order(order, group, "direct bar order")
		state.add_counter(Metrics.BAR_ORDERS_PAID)


func _count_active_slots() -> int:
	var count := 0
	for id in active_slots:
		if id >= 0:
			count += 1
	return count
