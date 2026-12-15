class_name EconomyManager
extends RefCounted

## Order pricing, payment and revenue accounting. Revenue is only booked
## once per order, when the order is paid.

var config: ConfigManager
var rng: SimulationRng
var state: SimulationState
var logger: DecisionLogger


func _init(config_manager: ConfigManager, rng_service: SimulationRng, simulation_state: SimulationState,
		decision_logger: DecisionLogger) -> void:
	config = config_manager
	rng = rng_service
	state = simulation_state
	logger = decision_logger


func reset() -> void:
	state.money = config.get_float("starting_money")
	state.total_revenue = 0.0
	state.revenue_events.clear()


func calculate_order_value(group: GuestGroup) -> float:
	if group.remaining_budget < 1.0:
		return 0.0
	var spend_fraction := config.get_float("order_spend_fraction_pct") / 100.0
	var multiplier := config.get_float("order_value_multiplier")
	var menu_bonus := 1.0
	var menu_level := config.get_int("menu_level")
	if menu_level > 0:
		menu_bonus += (config.get_float("menu_budget_influence_pct") / 100.0) * (float(menu_level) / 10.0)
	var randomness := config.get_float("order_value_randomness_pct") / 100.0
	var noise := 1.0 + rng.get_stream("economy").randf_range(-randomness, randomness)
	var value := group.budget_per_person * spend_fraction * multiplier * menu_bonus * noise
	value = clampf(value, 0.5, group.remaining_budget)
	return value


func pay_order(order: Order, group: GuestGroup, reason: String) -> float:
	if order.state == Order.State.PAID:
		return 0.0
	var randomness := config.get_float("revenue_randomness_pct") / 100.0
	var noise := 1.0 + rng.get_stream("economy").randf_range(-randomness, randomness)
	var amount := clampf(order.value * noise, 0.0, group.remaining_budget)
	group.remaining_budget = maxf(0.0, group.remaining_budget - amount)
	group.satisfaction = clampf(group.satisfaction + config.get_float("satisfaction_gain_on_paid_order"), 0.0, 1.0)
	state.record_revenue(amount, reason)
	if amount > 0.0:
		state.add_revenue_marker(group.id, group.position, amount,
			config.get_float("feedback_marker_duration_sec"))
	order.state = Order.State.PAID
	if order.delivered_at < 0.0:
		order.delivered_at = state.sim_time
	order.pickup_at = state.sim_time
	group.active_orders.erase(order.id)
	state.add_counter(Metrics.ORDERS_PAID)
	state.add_counter(Metrics.TOTAL_REVENUE, amount)
	logger.log("economy", "order", order.id, "Order paid", {
		"amount": amount,
		"group": group.id,
		"remaining_budget": group.remaining_budget,
		"total_revenue": state.total_revenue,
		"reason": reason,
	})
	return amount


func upgrade_cost(level: int) -> float:
	var base_multiplier := config.get_float("base_upgrade_cost_multiplier")
	var growth := config.get_float("upgrade_cost_growth")
	return maxf(0.0, base_multiplier * pow(growth, maxi(0, level)))
