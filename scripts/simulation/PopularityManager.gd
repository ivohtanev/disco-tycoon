class_name PopularityManager
extends RefCounted

## Applies small, configurable popularity changes from guest experience.
## Repeated poor service compounds the loss; positive events decay the bad
## streak instead of resetting every counter.

var config: ConfigManager
var state: SimulationState
var logger: DecisionLogger


func _init(config_manager: ConfigManager, simulation_state: SimulationState, decision_logger: DecisionLogger) -> void:
	config = config_manager
	state = simulation_state
	logger = decision_logger


func reset() -> void:
	state.negative_popularity_streak = 0


func set_popularity(value: float, reason: String) -> void:
	var clamped := clampf(value, 0.0, 100.0)
	var delta := clamped - state.popularity
	state.popularity = clamped
	state.popularity_last_delta = delta
	state.popularity_last_reason = reason
	logger.log("popularity", "venue", 0, "Popularity set", {"value": clamped, "delta": delta, "reason": reason})


func record_happy_departure(group: GuestGroup) -> void:
	state.negative_popularity_streak = maxi(0, state.negative_popularity_streak - 1)
	var gain := config.get_float("pop_gain_positive")
	_apply_delta(gain, "happy guest", group, "+")


func record_unhappy_departure(group: GuestGroup) -> void:
	state.negative_popularity_streak += 1
	var base_loss := config.get_float("pop_loss_unhappy")
	var multiplier := config.get_float("repeated_poor_service_multiplier")
	var streak_extra := mini(state.negative_popularity_streak - 1, 3)
	var applied_multiplier := pow(multiplier, streak_extra) if multiplier > 0.0 else 1.0
	var loss := base_loss * applied_multiplier
	_apply_delta(loss, "unhappy guest", group, "-")


func _apply_delta(delta: float, reason: String, group: GuestGroup, marker: String) -> void:
	if is_zero_approx(delta):
		return
	var before := state.popularity
	state.popularity = clampf(state.popularity + delta, 0.0, 100.0)
	var applied := state.popularity - before
	state.popularity_last_delta = applied
	state.popularity_last_reason = reason
	if delta > 0.0:
		state.add_counter(Metrics.POPULARITY_GAINS)
	else:
		state.add_counter(Metrics.POPULARITY_LOSSES)
	var marker_position := group.position + Vector2(0.5, -0.4)
	state.add_marker(group.id, marker_position, marker, config.get_float("feedback_marker_duration_sec"))
	logger.log("popularity", "group", group.id, "Popularity %s: %s" % ["gained" if delta > 0.0 else "lost", reason], {
		"delta": applied,
		"popularity": state.popularity,
		"streak": state.negative_popularity_streak,
	})
