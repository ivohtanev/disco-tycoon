class_name ServicePriorityCalculator
extends RefCounted

## Computes the waitress task priority score. All components are
## normalized before combining, and the final score blends the
## deterministic score with a random score using the configured influence.

var config: ConfigManager
var rng: SimulationRng


func _init(config_manager: ConfigManager, rng_service: SimulationRng) -> void:
	config = config_manager
	rng = rng_service


func normalized_weights() -> Dictionary:
	var w_wealth := maxf(0.0, config.get_float("wealth_priority_weight_pct"))
	var w_wait := maxf(0.0, config.get_float("waiting_priority_weight_pct"))
	var w_distance := maxf(0.0, config.get_float("distance_priority_weight_pct"))
	var w_task := maxf(0.0, config.get_float("task_type_priority_weight_pct"))
	var total := w_wealth + w_wait + w_distance + w_task
	if total <= 0.0:
		return {"wealth": 0.25, "waiting": 0.25, "distance": 0.25, "task": 0.25}
	return {
		"wealth": w_wealth / total,
		"waiting": w_wait / total,
		"distance": w_distance / total,
		"task": w_task / total,
	}


func score_task(task: Dictionary, now: float) -> Dictionary:
	var group: GuestGroup = task["group"]
	var order: Order = task["order"]
	var path_length: int = int(task["path_length"])
	var max_distance := maxf(1.0, float(task.get("max_distance", 50.0)))

	var wealth_component := clampf(group.wealth_norm, 0.0, 1.0)

	var waiting_norm := config.get_float("waiting_normalization_sec")
	var growth := config.get_float("waiting_priority_growth")
	var compensation_cap := config.get_float("max_wait_compensation")
	var elapsed := maxf(0.0, now - order.created_at)
	var normalized_wait := clampf(elapsed / maxf(1.0, waiting_norm) * growth, 0.0, compensation_cap)
	var waiting_component := normalized_wait / maxf(1.0, compensation_cap)
	if wealth_component < 0.3:
		waiting_component *= 1.0 + config.get_float("poor_client_patience_bonus_pct") / 100.0
	waiting_component = clampf(waiting_component, 0.0, 1.5)

	var distance_component := 1.0 - clampf(float(path_length) / max_distance, 0.0, 1.0)
	var readiness := 1.0 if order.state == Order.State.READY else 0.6
	if task.get("task_type") == "order_request":
		readiness = 0.6

	var weights := normalized_weights()
	var deterministic: float = (
		float(weights["wealth"]) * wealth_component
		+ float(weights["waiting"]) * waiting_component
		+ float(weights["distance"]) * distance_component
		+ float(weights["task"]) * readiness
	)

	var randomness_influence := config.get_float("priority_randomness_influence_pct") / 100.0
	var random_score := rng.get_stream("service").randf()
	var blended := lerpf(deterministic, random_score, randomness_influence)

	var jitter_strength := config.get_float("service_task_randomness_pct") / 100.0
	var jitter := (rng.get_stream("service").randf() * 2.0 - 1.0) * jitter_strength * 0.15
	var final_score := maxf(0.0, blended + jitter)

	return {
		"wealth": wealth_component,
		"waiting": waiting_component,
		"distance": distance_component,
		"readiness": readiness,
		"deterministic": deterministic,
		"random": random_score,
		"final": final_score,
		"weights": weights,
		"wait_seconds": elapsed,
	}
