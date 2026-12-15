class_name GuestGenerator
extends RefCounted

## Creates guest groups from data-driven segment configuration. Popularity
## shifts segment weights and visit probability, but never directly changes
## stay duration.

var config: ConfigManager
var rng: SimulationRng
var segments: Array[GuestSegment] = []
var max_budget_mean: float = 1.0


func _init(config_manager: ConfigManager, rng_service: SimulationRng) -> void:
	config = config_manager
	rng = rng_service
	refresh_segments()


func refresh_segments() -> void:
	segments.clear()
	max_budget_mean = 1.0
	for raw in config.get_segments():
		var segment := GuestSegment.from_dict(raw)
		if segment.id.is_empty():
			continue
		segments.append(segment)
		max_budget_mean = maxf(max_budget_mean, segment.budget_mean)


func get_segment(segment_id: String) -> GuestSegment:
	for segment in segments:
		if segment.id == segment_id:
			return segment
	return null


func get_special_segment() -> GuestSegment:
	for segment in segments:
		if segment.special:
			return segment
	var best: GuestSegment = null
	for segment in segments:
		if best == null or segment.budget_mean > best.budget_mean:
			best = segment
	return best


func segment_weight(segment: GuestSegment, popularity: float) -> float:
	var pop_norm := clampf(popularity / 100.0, 0.0, 1.0)
	var mix_impact := config.get_float("popularity_impact_wealth_mix_pct") / 100.0
	var position := clampf(0.5 + (pop_norm - 0.5) * mix_impact, 0.0, 1.0)
	return maxf(0.0, lerpf(segment.weight_low_pop, segment.weight_high_pop, position))


func roll_segment(popularity: float, force_special: bool = false) -> GuestSegment:
	if segments.is_empty():
		return null
	if force_special:
		return get_special_segment()
	var weights: Array[float] = []
	for segment in segments:
		weights.append(segment_weight(segment, popularity))
	var index := SimulationRng.pick_weighted_index(weights, rng.get_stream("guests"))
	if index < 0:
		return segments[0]
	return segments[index]


func roll_group_size() -> int:
	var weights: Array[float] = [
		config.get_float("group_size_1_pct"),
		config.get_float("group_size_2_pct"),
		config.get_float("group_size_3_4_pct"),
		config.get_float("group_size_5_plus_pct"),
	]
	var index := SimulationRng.pick_weighted_index(weights, rng.get_stream("guests"))
	match index:
		0:
			return 1
		1:
			return 2
		2:
			return rng.get_stream("guests").randi_range(3, 4)
		3:
			var max_size := config.get_int("group_size_5_plus_max")
			return rng.get_stream("guests").randi_range(5, max_size)
	return 1


func roll_budget(segment: GuestSegment) -> float:
	var variation := config.get_float("budget_variation_pct") / 100.0
	var multiplier := 1.0 + rng.get_stream("guests").randf_range(-variation, variation)
	return maxf(1.0, segment.budget_mean * multiplier)


func roll_patience(segment: GuestSegment) -> float:
	var base := rng.get_stream("guests").randf_range(segment.patience_min_sec, segment.patience_max_sec)
	var variation := config.get_float("waiting_time_randomness_pct") / 100.0
	var multiplier := 1.0 + rng.get_stream("guests").randf_range(-variation, variation)
	return clampf(base * multiplier, 10.0, 3600.0)


func roll_stay(segment: GuestSegment, music_stay_multiplier: float = 1.0) -> float:
	var base_minutes := rng.get_stream("guests").randf_range(segment.stay_min_min, segment.stay_max_min)
	var variation := config.get_float("stay_randomness_pct") / 100.0
	var multiplier := 1.0 + rng.get_stream("guests").randf_range(-variation, variation)
	return clampf(base_minutes * 60.0 * multiplier * music_stay_multiplier, 30.0, 7200.0)


func build_preferences(segment: GuestSegment) -> Dictionary:
	var bar_weight := config.get_float("bar_preference_weight") / 50.0
	var table_weight := config.get_float("table_preference_weight") / 50.0
	var vip_weight := config.get_float("vip_preference_weight") / 50.0
	return {
		"bar": clampf(segment.bar_pref * bar_weight, 0.0, 1.0),
		"table": clampf(segment.table_pref * table_weight, 0.0, 1.0),
		"vip": clampf(segment.vip_pref * vip_weight, 0.0, 1.0),
	}


func build_group(state: SimulationState, segment: GuestSegment, modifiers: Dictionary,
		forced_size: int = 0) -> GuestGroup:
	var group := GuestGroup.new()
	group.id = state.next_group_id
	state.next_group_id += 1
	group.segment_id = segment.id
	group.special = segment.special
	group.size = forced_size if forced_size > 0 else roll_group_size()
	group.budget_per_person = roll_budget(segment)
	group.remaining_budget = group.budget_per_person * group.size
	group.preferences = build_preferences(segment)
	group.wealth_norm = clampf(segment.budget_mean / max_budget_mean, 0.0, 1.0)
	group.patience_total = roll_patience(segment)
	group.patience_remaining = group.patience_total
	var music_stay_multiplier := float(modifiers.get("music_stay_multiplier", 1.0))
	group.stay_total = clampf(roll_stay(segment, music_stay_multiplier) * segment.stay_multiplier,
		30.0, 7200.0)
	group.stay_remaining = group.stay_total
	group.created_at = state.sim_time
	group.position = Vector2(0.0, 0.0)
	group.prev_position = group.position
	group.next_order_in = config.get_float("first_order_delay_sec")
	_assign_member_segments(group)
	return group


func _assign_member_segments(group: GuestGroup) -> void:
	# Members keep the group's shared budget but may look like different types
	# of people, so a group reads as a real crowd instead of clones.
	group.ensure_members(group.segment_id)
	var base := get_segment(group.segment_id)
	var base_budget := base.budget_mean if base != null else 50.0
	for member in group.members:
		member.segment_id = group.segment_id
		if group.size <= 1:
			continue
		if GuestMember.hash01(group.id, member.index) < 0.6:
			continue
		var candidates: Array[GuestSegment] = []
		var weights: Array[float] = []
		var total := 0.0
		for segment in segments:
			if segment.special and not group.special:
				continue
			var gap := absf(segment.budget_mean - base_budget)
			var weight := 1.0 / (1.0 + gap / 50.0)
			candidates.append(segment)
			weights.append(weight)
			total += weight
		if candidates.is_empty() or total <= 0.0:
			continue
		var roll := GuestMember.hash01(group.id * 31 + 7, member.index * 17 + 3) * total
		for i in candidates.size():
			roll -= weights[i]
			if roll <= 0.0:
				member.segment_id = candidates[i].id
				break


func generate_group(state: SimulationState, popularity: float, force_special: bool,
		modifiers: Dictionary, forced_size: int = 0) -> GuestGroup:
	var segment := roll_segment(popularity, force_special)
	if segment == null:
		return null
	return build_group(state, segment, modifiers, forced_size)
