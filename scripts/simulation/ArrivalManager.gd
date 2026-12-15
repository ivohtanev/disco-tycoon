class_name ArrivalManager
extends RefCounted

## Poisson-like arrival pipeline:
##   potential group -> visit decision -> capacity/special gates -> enter.
## Popularity only influences the visit probability and (through the guest
## generator) the segment mix.

var config: ConfigManager
var rng: SimulationRng
var state: SimulationState
var guest_generator: GuestGenerator
var layout: LayoutManager
var logger: DecisionLogger

var music_quality: float = 0.0
var time_to_next_attempt: float = 0.0
var last_rate: float = -1.0
var first_guest_pending: bool = true


func _init(config_manager: ConfigManager, rng_service: SimulationRng, simulation_state: SimulationState,
		generator: GuestGenerator, layout_manager: LayoutManager, decision_logger: DecisionLogger) -> void:
	config = config_manager
	rng = rng_service
	state = simulation_state
	guest_generator = generator
	layout = layout_manager
	logger = decision_logger


func reset() -> void:
	time_to_next_attempt = 0.0
	last_rate = -1.0
	first_guest_pending = true


func tick(delta: float) -> void:
	var rate := config.get_float("base_arrival_attempt_rate")
	if not is_equal_approx(rate, last_rate):
		last_rate = rate
		if rate > 0.0 and is_inf(time_to_next_attempt):
			time_to_next_attempt = 0.0
	if rate <= 0.0:
		time_to_next_attempt = INF
		return
	if first_guest_pending:
		# The first customer of a run is guaranteed and comes alone, so the
		# venue never opens empty and the player does not wait for arrival RNG.
		first_guest_pending = false
		_spawn_first_guest()
		time_to_next_attempt = _next_interval()
	time_to_next_attempt -= delta
	var guard := 0
	while time_to_next_attempt <= 0.0 and guard < 32:
		guard += 1
		_attempt()
		time_to_next_attempt += _next_interval()
		if rate <= 0.0:
			time_to_next_attempt = INF
			break


func _next_interval() -> float:
	var rate := config.get_float("base_arrival_attempt_rate")
	if rate <= 0.0:
		return INF
	var lambda := rate / 60.0
	var u := rng.get_stream("arrivals").randf()
	var interval := -log(1.0 - u) / lambda
	return clampf(interval, 0.1, 3600.0)


func compute_visit_chance(popularity: float) -> float:
	var base_probability := config.get_float("base_visit_probability_pct") / 100.0
	var pop_norm := clampf(popularity / 100.0, 0.0, 1.0)
	var impact := config.get_float("popularity_impact_visit")
	var popularity_factor := pow(0.2 + 1.6 * pop_norm, impact)
	var music_bonus := 1.0 + (config.get_float("music_quality_influence_visit_pct") / 100.0) * music_quality
	return clampf(base_probability * popularity_factor * music_bonus, 0.0, 1.0)


func compute_venue_quality(popularity: float) -> float:
	var music_weight := 0.4
	var popularity_weight := 0.4
	var menu_weight := 0.2
	var menu_level := config.get_int("menu_level")
	return clampf(
		popularity_weight * (popularity / 100.0)
		+ music_weight * music_quality
		+ menu_weight * (float(menu_level) / 10.0),
		0.0, 1.0)


func _attempt() -> void:
	state.add_counter(Metrics.POTENTIAL_GROUPS)

	var popularity := state.popularity
	var chance := compute_visit_chance(popularity)
	var randomness := config.get_float("arrival_randomness_pct") / 100.0
	var noise_roll := rng.get_stream("arrivals").randf()
	var effective_chance := clampf(chance * (1.0 + randomness * (noise_roll * 2.0 - 1.0)), 0.0, 1.0)
	var visit_roll := rng.get_stream("arrivals").randf()
	if visit_roll >= effective_chance:
		state.add_counter(Metrics.VISIT_REFUSED_BEFORE_ENTRY)
		logger.log("arrival", "group", 0, "Visit decision: refused", {
			"popularity": popularity,
			"chance": effective_chance,
			"roll": visit_roll,
		})
		return

	state.add_counter(Metrics.VISIT_ACCEPTED)

	var force_special := false
	var special_segment := guest_generator.get_special_segment()
	if special_segment != null:
		var special_chance := config.get_float("special_guest_chance_pct") / 100.0
		force_special = rng.get_stream("arrivals").randf() < special_chance

	var group := guest_generator.generate_group(state, popularity, force_special, _modifiers())
	if group == null:
		return

	# Hard capacity gates: active groups and active persons.
	var max_groups := config.get_int("max_active_groups")
	var max_persons := config.get_int("max_active_persons")
	if state.active_groups().size() >= max_groups or state.active_persons() + group.size > max_persons:
		state.add_counter(Metrics.CAPACITY_REFUSALS)
		logger.log("arrival", "group", group.id, "Refused at door: venue capacity", {
			"size": group.size,
			"active_groups": state.active_groups().size(),
			"active_persons": state.active_persons(),
			"max_groups": max_groups,
			"max_persons": max_persons,
		})
		return

	# Special guests may refuse low venue quality probabilistically.
	if group.special:
		var quality := compute_venue_quality(popularity)
		var refusal_chance := (config.get_float("special_guest_refusal_chance_pct") / 100.0) * (1.0 - quality)
		var refusal_roll := rng.get_stream("arrivals").randf()
		if refusal_roll < refusal_chance:
			state.add_counter(Metrics.SPECIAL_REFUSED)
			state.add_counter(Metrics.REFUSED_AT_DOOR)
			logger.log("arrival", "group", group.id, "Special guest refused: venue quality", {
				"quality": quality,
				"refusal_chance": refusal_chance,
				"roll": refusal_roll,
				"budget_per_person": group.budget_per_person,
			})
			return
		state.add_counter(Metrics.SPECIAL_GUESTS)
		_apply_special_popularity(group)

	_enter_group(group)
	logger.log("arrival", "group", group.id, "Group entered", {
		"segment": group.segment_id,
		"size": group.size,
		"budget_per_person": group.budget_per_person,
		"total_budget": group.remaining_budget,
		"patience": group.patience_total,
		"stay": group.stay_total,
		"wealth_norm": group.wealth_norm,
		"special": group.special,
		"popularity": popularity,
		"visit_chance": effective_chance,
	})


func _spawn_first_guest() -> void:
	var segment := guest_generator.roll_segment(state.popularity, false)
	if segment == null:
		return
	var group := guest_generator.build_group(state, segment, _modifiers(), 1)
	if group == null:
		return
	_enter_group(group)
	logger.log("arrival", "group", group.id, "First guest entered alone", {
		"segment": group.segment_id,
		"size": group.size,
		"stay": group.stay_total,
	})


func _enter_group(group: GuestGroup) -> void:
	group.state = GuestGroup.State.WALKING_IN
	group.position = Vector2(layout.entrance)
	group.prev_position = group.position
	_assign_entry_path(group)
	state.groups[group.id] = group
	state.add_counter(Metrics.ARRIVALS)


func _assign_entry_path(group: GuestGroup) -> void:
	var cells := maxi(0, config.get_int("entry_walk_cells"))
	if cells <= 0:
		return
	var path: Array[Vector2i] = []
	var bar := layout.get_bar()
	if bar != null:
		var route := layout.pathfinding.path_to_object(layout.entrance, bar)
		if bool(route.get("reachable", false)):
			path = route["path"]
	if path.is_empty():
		var center := Vector2i(layout.width / 2, layout.height / 2)
		var target := layout.venue_grid.nearest_walkable(center)
		if target != Vector2i(-1, -1):
			path = layout.pathfinding.find_path(layout.entrance, target)
	if path.is_empty():
		return
	var count := mini(path.size(), cells + 1)
	group.path.clear()
	for i in count:
		group.path.append(path[i])
	group.path_index = 1 if group.path.size() > 1 else 0


func _modifiers() -> Dictionary:
	return {"music_stay_multiplier": 1.0 + (config.get_float("music_quality_influence_stay_pct") / 100.0) * music_quality}


func _apply_special_popularity(group: GuestGroup) -> void:
	var gain := config.get_float("pop_gain_special")
	if gain <= 0.0:
		return
	var old_popularity := state.popularity
	state.popularity = clampf(state.popularity + gain, 0.0, 100.0)
	state.popularity_last_delta = state.popularity - old_popularity
	state.popularity_last_reason = "special guest visit"
	state.add_counter(Metrics.POPULARITY_GAINS)
	state.add_marker(group.id, Vector2(layout.entrance) + Vector2(0.5, 0.5), "+", config.get_float("feedback_marker_duration_sec"))
	logger.log("popularity", "group", group.id, "Popularity gained: special guest", {
		"delta": state.popularity - old_popularity,
		"popularity": state.popularity,
	})
