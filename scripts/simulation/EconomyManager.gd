class_name EconomyManager
extends RefCounted

## Venue income. Every seated person pays an independent share of their own
## budget on a configurable interval; interval, randomness and value are
## changed by upgrades. There are no orders and no staff delivery.

signal payment_made(group_id: int, position: Vector2, amount: float)

var config: ConfigManager
var rng: SimulationRng
var state: SimulationState
var logger: DecisionLogger

var _tick_amount: float = 0.0
var _tick_count: int = 0
var _group_amounts: Dictionary[int, float] = {}
var _group_positions: Dictionary[int, Vector2] = {}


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
	_tick_amount = 0.0
	_tick_count = 0
	_group_amounts.clear()
	_group_positions.clear()


func payment_interval() -> float:
	return maxf(0.25, config.get_float("payment_interval_sec"))


func tick(delta: float) -> void:
	if delta <= 0.0:
		return
	_tick_amount = 0.0
	_tick_count = 0
	_group_amounts.clear()
	_group_positions.clear()
	var interval := payment_interval()
	for raw_group in state.groups.values():
		var group: GuestGroup = raw_group
		if not group.is_seated():
			continue
		for member in group.members:
			_tick_member(group, member, delta, interval)
	for group_id in _group_amounts:
		payment_made.emit(group_id, _group_positions[group_id], _group_amounts[group_id])
	_group_amounts.clear()
	_group_positions.clear()
	if _tick_count > 0:
		logger.log("economy", "venue", 0, "Guest payments", {
			"amount": snappedf(_tick_amount, 0.01),
			"count": _tick_count,
			"money": snappedf(state.money, 0.01),
		})


func _tick_member(group: GuestGroup, member: GuestMember, delta: float, interval: float) -> void:
	member.payment_timer -= delta
	var guard := 0
	while member.payment_timer <= 0.0 and member.remaining_budget > 0.0 and guard < 16:
		guard += 1
		member.payment_timer += interval
		_pay_member(group, member, interval)


func _pay_member(group: GuestGroup, member: GuestMember, interval: float) -> void:
	# Spread the remaining budget over the payments the guest can still make
	# during their stay, so richer guests keep paying more for longer and the
	# venue income fills up gradually instead of arriving in one lump.
	var payments_left := maxi(1, ceili(group.stay_remaining / interval))
	var base := member.remaining_budget / float(payments_left)
	var randomness := config.get_float("payment_randomness_pct") / 100.0
	var noise := 1.0 + rng.get_stream("economy").randf_range(-randomness, randomness)
	var multiplier := maxf(0.0, config.get_float("payment_value_multiplier"))
	var amount := clampf(base * noise * multiplier, 0.0, member.remaining_budget)
	if amount < 0.01:
		return
	member.remaining_budget = maxf(0.0, member.remaining_budget - amount)
	member.paid_total += amount
	group.remaining_budget = maxf(0.0, group.remaining_budget - amount)
	group.paid_total += amount
	state.record_revenue(amount, "guest payment")
	state.add_counter(Metrics.PAYMENTS_MADE)
	state.add_counter(Metrics.PAYMENT_VALUE_SUM, amount)
	_tick_amount += amount
	_tick_count += 1
	_group_amounts[group.id] = float(_group_amounts.get(group.id, 0.0)) + amount
	_group_positions[group.id] = member.position


func upgrade_cost(level: int) -> float:
	var base_multiplier := config.get_float("base_upgrade_cost_multiplier")
	var growth := config.get_float("upgrade_cost_growth")
	return maxf(0.0, base_multiplier * pow(growth, maxi(0, level)))
