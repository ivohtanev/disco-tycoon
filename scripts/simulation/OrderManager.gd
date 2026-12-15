class_name OrderManager
extends RefCounted

## Creates and cancels orders. Bar preparation and waitress delivery are
## handled by their own managers.

var config: ConfigManager
var rng: SimulationRng
var state: SimulationState
var economy: EconomyManager
var logger: DecisionLogger
var bar_manager: BarManager


func _init(config_manager: ConfigManager, rng_service: SimulationRng, simulation_state: SimulationState,
		manager_economy: EconomyManager, decision_logger: DecisionLogger) -> void:
	config = config_manager
	rng = rng_service
	state = simulation_state
	economy = manager_economy
	logger = decision_logger


func set_bar_manager(manager: BarManager) -> void:
	bar_manager = manager


func create_order(group: GuestGroup, source: String) -> Order:
	if group.remaining_budget < 1.0:
		logger.log("orders", "group", group.id, "Order skipped: budget exhausted", {
			"remaining_budget": group.remaining_budget,
		})
		return null
	var value := economy.calculate_order_value(group)
	if value < 0.5:
		return null
	var order := Order.new()
	order.id = state.next_order_id
	state.next_order_id += 1
	order.group_id = group.id
	order.object_id = group.seat_object_id
	order.source = source
	order.value = value
	order.created_at = state.sim_time
	order.state = Order.State.QUEUED if source == "bar" else Order.State.REQUESTED
	if source == "bar":
		order.queued_at = state.sim_time
	state.orders[order.id] = order
	group.active_orders.append(order.id)
	group.times_ordered += 1
	if group.times_ordered > 1:
		state.add_counter(Metrics.REPEAT_ORDERS)
	state.add_counter(Metrics.ORDERS_CREATED)
	logger.log("orders", "order", order.id, "Order created", {
		"group": group.id,
		"source": source,
		"value": value,
		"remaining_budget": group.remaining_budget,
		"seat": group.seat_kind,
	})
	if source == "bar" and bar_manager != null:
		bar_manager.enqueue(order)
	return order


func mark_delivered(order: Order) -> void:
	if order.state == Order.State.PAID or order.state == Order.State.CANCELLED:
		return
	order.state = Order.State.DELIVERED
	order.delivered_at = state.sim_time
	state.add_counter(Metrics.ORDERS_DELIVERED)
	state.add_counter(Metrics.DELIVERY_TIME_SUM, state.sim_time - order.created_at)
	state.add_counter(Metrics.DELIVERY_TIME_COUNT)
	logger.log("orders", "order", order.id, "Order delivered", {
		"group": order.group_id,
		"waited": state.sim_time - order.created_at,
	})


func cancel_order(order_id: int, reason: String) -> void:
	if not state.orders.has(order_id):
		return
	var order: Order = state.orders[order_id]
	if not order.is_open():
		return
	order.state = Order.State.CANCELLED
	state.add_counter(Metrics.ORDERS_CANCELLED)
	var group: GuestGroup = state.groups.get(order.group_id)
	if group != null:
		group.active_orders.erase(order_id)
	if bar_manager != null:
		bar_manager.remove_order(order_id)
	logger.log("orders", "order", order_id, "Order cancelled", {
		"reason": reason,
		"group": order.group_id,
	})


func cancel_group_orders(group: GuestGroup, reason: String) -> void:
	for order_id in group.active_orders.duplicate():
		cancel_order(order_id, reason)


func open_orders_for_group(group_id: int) -> Array[Order]:
	var result: Array[Order] = []
	for order in state.orders.values():
		var typed_order: Order = order
		if typed_order.group_id == group_id and typed_order.is_open():
			result.append(typed_order)
	return result
