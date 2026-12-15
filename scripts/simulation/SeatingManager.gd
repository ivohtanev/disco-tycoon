class_name SeatingManager
extends RefCounted

## Scores every physically valid seating option and chooses through a
## weighted random roll. The nearest free seat never wins automatically.
## Capacity and reachability are the only hard constraints.

var config: ConfigManager
var rng: SimulationRng
var state: SimulationState
var layout: LayoutManager
var logger: DecisionLogger

var music_quality: float = 0.0
var last_retry_at: float = 0.0
const WAITING_RETRY_INTERVAL := 3.0


func _init(config_manager: ConfigManager, rng_service: SimulationRng, simulation_state: SimulationState,
		layout_manager: LayoutManager, decision_logger: DecisionLogger) -> void:
	config = config_manager
	rng = rng_service
	state = simulation_state
	layout = layout_manager
	logger = decision_logger


func reset() -> void:
	last_retry_at = 0.0


func process_pending_groups() -> void:
	for group in state.active_groups():
		if group.state == GuestGroup.State.WALKING_IN and group.path.is_empty():
			assign_seat(group)


func process_waiting_groups(now: float) -> void:
	if now - last_retry_at < WAITING_RETRY_INTERVAL:
		return
	last_retry_at = now
	for group in state.active_groups():
		if group.state == GuestGroup.State.WAITING_FOR_SEAT:
			assign_seat(group)


func assign_seat(group: GuestGroup) -> Dictionary:
	if not group.is_inside():
		return {"action": "none"}

	var options := _build_options(group)
	if options.is_empty():
		return _decide_no_seat(group, "no valid seating option")

	var weights: Array[float] = []
	var summary: Array[Dictionary] = []
	for option in options:
		weights.append(float(option["score"]))
		summary.append({
			"kind": option["kind"],
			"object": option["object"].id,
			"score": option["score"],
			"distance": option["path_length"],
			"shared": option["shared"],
		})
	var index := SimulationRng.pick_weighted_index(weights, rng.get_stream("seating"))
	if index < 0 or index >= options.size():
		return _decide_no_seat(group, "weighted roll failed")
	var chosen: Dictionary = options[index]
	_apply_assignment(group, chosen)
	logger.log("seating", "group", group.id, "Seat selected: %s" % chosen["kind"], {
		"selected": "%s #%d" % [chosen["kind"], chosen["object"].id],
		"score": chosen["score"],
		"distance": chosen["path_length"],
		"shared": chosen["shared"],
		"candidates": summary,
		"weights": weights,
	})
	return {"action": chosen["kind"], "object_id": chosen["object"].id, "score": chosen["score"]}


func _build_options(group: GuestGroup) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var origin := Vector2i(roundi(group.position.x), roundi(group.position.y))

	var bar := layout.get_bar()
	if bar != null and bar.free_capacity() >= group.size:
		var bar_result := _make_bar_option(group, bar, origin)
		if not bar_result.is_empty():
			options.append(bar_result)

	# Sharing willingness is rolled once per seating attempt.
	var any_partially_occupied := false
	for venue_object in layout.objects:
		if venue_object.is_table() and venue_object.occupied_persons > 0 \
				and venue_object.free_capacity() >= group.size:
			any_partially_occupied = true
			break
	if any_partially_occupied:
		var shared_chance := config.get_float("shared_table_chance_pct") / 100.0
		group.share_willing = rng.get_stream("seating").randf() < shared_chance

	var vip_acceptable := _roll_vip_acceptance(group)
	for venue_object in layout.objects:
		if not venue_object.is_table():
			continue
		if venue_object.free_capacity() < group.size:
			continue
		var kind := "vip" if venue_object.type == VenueObject.Type.VIP else "table"
		if kind == "vip" and not vip_acceptable:
			continue
		if venue_object.occupied_persons > 0 and not group.share_willing:
			continue
		var option := _make_option(group, venue_object, kind, origin)
		if not option.is_empty():
			options.append(option)
	return options


func _make_option(group: GuestGroup, venue_object: VenueObject, kind: String, origin: Vector2i) -> Dictionary:
	var route := layout.pathfinding.path_to_object(origin, venue_object)
	if not route["reachable"] or route["path"].is_empty():
		return {}
	var slot_count := maxi(group.size, venue_object.capacity)
	var slots := SeatingGeometry.table_slot_positions(venue_object, slot_count)
	var anchor := SeatingGeometry.nearest_slot_index(slots, Vector2(route["target"]) + Vector2(0.5, 0.5))
	var chosen: Array[int] = SeatingGeometry.pick_ring_slots(slots.size(), _used_table_slot_indices(venue_object),
		anchor, group.size)
	if chosen.size() < group.size:
		return {}
	var score_data := _score_candidate(group, venue_object, kind, int(route["length"]))
	return {
		"kind": kind,
		"object": venue_object,
		"score": score_data["score"],
		"components": score_data["components"],
		"path": route["path"],
		"path_length": route["length"],
		"shared": venue_object.occupied_persons > 0,
		"table_slot_indices": chosen,
	}


func _make_bar_option(group: GuestGroup, bar: VenueObject, origin: Vector2i) -> Dictionary:
	# Every group standing at the bar gets its own free access point, so
	# guests form a ring around the bar instead of stacking on one spot.
	var used := _used_bar_slots()
	var best_path: Array[Vector2i] = []
	var best_point := Vector2i(-1, -1)
	var best_key := -INF
	var fallback_path: Array[Vector2i] = []
	var fallback_point := Vector2i(-1, -1)
	for point in bar.access_points:
		var path := layout.pathfinding.find_path(origin, point)
		if path.is_empty():
			continue
		if fallback_path.is_empty() or path.size() < fallback_path.size():
			fallback_path = path
			fallback_point = point
		if used.has(point):
			continue
		# Spread groups around the whole bar: prefer the free access point
		# farthest from the spots already taken, then the shorter walk.
		var spread := 999.0
		for other in used.keys():
			spread = minf(spread, Vector2(point).distance_to(Vector2(other)))
		var key := spread * 4.0 - float(path.size()) * 0.15
		if key > best_key:
			best_key = key
			best_path = path
			best_point = point
	if best_path.is_empty():
		# More groups than access points: share the nearest spot.
		best_path = fallback_path
		best_point = fallback_point
	if best_path.is_empty():
		return {}
	var chosen: Array[int] = _pick_bar_slots(group, bar, best_point)
	if chosen.size() < group.size:
		return {}
	var score_data := _score_candidate(group, bar, "bar", best_path.size())
	return {
		"kind": "bar",
		"object": bar,
		"score": score_data["score"],
		"components": score_data["components"],
		"path": best_path,
		"path_length": best_path.size(),
		"shared": bar.occupied_persons > 0,
		"access_point": best_point,
		"bar_slot_indices": chosen,
	}


func _pick_bar_slots(group: GuestGroup, bar: VenueObject, access_point: Vector2i) -> Array[int]:
	# Every person gets an individual spot along the bar perimeter. Pick the
	# free slots closest to the group's access point so a group stands together
	# as separate people right next to the bar.
	var slots := SeatingGeometry.bar_slot_positions(bar)
	if slots.is_empty() or group.size <= 0:
		return []
	var anchor := SeatingGeometry.nearest_slot_index(slots, Vector2(access_point) + Vector2(0.5, 0.5))
	return SeatingGeometry.pick_ring_slots(slots.size(), _used_bar_slot_indices(bar), anchor, group.size)


func _used_bar_slot_indices(bar: VenueObject) -> Dictionary:
	var used: Dictionary = {}
	var slots := SeatingGeometry.bar_slot_positions(bar)
	for raw_group in state.groups.values():
		var other: GuestGroup = raw_group
		if other.seat_kind != "bar":
			continue
		if other.bar_slot_indices.size() == other.size:
			for slot in other.bar_slot_indices:
				used[slot] = true
			continue
		# Legacy or manually seated groups have no slot list yet: reserve a
		# contiguous span around their access point so nobody overlaps them.
		if other.seat_access_point == Vector2i(-1, -1) or slots.is_empty():
			continue
		var anchor := SeatingGeometry.nearest_slot_index(slots, Vector2(other.seat_access_point) + Vector2(0.5, 0.5))
		for i in other.size:
			used[posmod(anchor + i, slots.size())] = true
	return used


func _used_table_slot_indices(venue_object: VenueObject) -> Dictionary:
	var used: Dictionary = {}
	var groups_at_table: Array[GuestGroup] = []
	for raw_group in state.groups.values():
		var other: GuestGroup = raw_group
		if other.seat_kind == "bar" or other.seat_object_id != venue_object.id:
			continue
		groups_at_table.append(other)
	groups_at_table.sort_custom(func(a: GuestGroup, b: GuestGroup) -> bool: return a.id < b.id)
	var cursor := 0
	for other in groups_at_table:
		if other.table_slot_indices.size() == other.size:
			for slot in other.table_slot_indices:
				used[slot] = true
			continue
		# Legacy or manually seated groups reserve the next free slots.
		for i in other.size:
			while used.has(cursor):
				cursor += 1
			used[cursor] = true
			cursor += 1
	return used


func _used_bar_slots() -> Dictionary:
	var used: Dictionary = {}
	for raw_group in state.groups.values():
		var other: GuestGroup = raw_group
		if other.seat_kind != "bar":
			continue
		if other.seat_access_point == Vector2i(-1, -1):
			continue
		# Keep the spot reserved while the group is still inside, including
		# the walk to the exit, so two groups never share one bar spot.
		used[other.seat_access_point] = true
	return used


func _score_candidate(group: GuestGroup, venue_object: VenueObject, kind: String, path_length: int) -> Dictionary:
	var pref := float(group.preferences.get(kind, 0.5))
	var free_capacity := maxi(1, venue_object.free_capacity())
	var fit := clampf(float(group.size) / float(free_capacity), 0.0, 1.0)
	var wealth := group.wealth_norm
	var max_distance := float(layout.width + layout.height)
	var distance_norm := clampf(float(path_length) / max_distance, 0.0, 1.0)
	var distance_component := 1.0 - distance_norm
	var quality_component := music_quality if kind == "vip" else music_quality * 0.5

	var w_wealth := config.get_float("wealth_influence_pct") / 100.0
	var w_size := config.get_float("group_size_influence_pct") / 100.0
	var w_quality := config.get_float("music_quality_influence_pct") / 100.0
	var w_distance := config.get_float("distance_influence_pct") / 100.0
	var weight_sum := w_wealth + w_size + w_quality + w_distance
	if weight_sum <= 0.0:
		weight_sum = 1.0
	w_wealth /= weight_sum
	w_size /= weight_sum
	w_quality /= weight_sum
	w_distance /= weight_sum

	var deterministic := (
		w_wealth * wealth * (0.5 + pref)
		+ w_size * fit
		+ w_quality * quality_component
		+ w_distance * distance_component
	) * (0.5 + pref)

	if venue_object.occupied_persons > 0:
		var sharing_penalty := config.get_float("prefer_separate_table_pct") / 100.0
		deterministic *= (1.0 - sharing_penalty * 0.4)

	var randomness := config.get_float("seating_randomness_pct") / 100.0
	var noise := 1.0 + randomness * (rng.get_stream("seating").randf() * 2.0 - 1.0)
	var final_score := maxf(0.0001, deterministic * noise)
	return {
		"score": final_score,
		"components": {
			"pref": pref,
			"fit": fit,
			"wealth": wealth,
			"distance_norm": distance_norm,
			"quality": quality_component,
			"deterministic": deterministic,
			"noise": noise,
		},
	}


func _roll_vip_acceptance(group: GuestGroup) -> bool:
	var vip_pref := float(group.preferences.get("vip", 0.5))
	var strength := config.get_float("refuse_vip_if_low_preference_pct") / 100.0
	var refusal := strength * (1.0 - vip_pref) * (1.0 - group.wealth_norm * 0.5)
	if rng.get_stream("seating").randf() < refusal:
		state.add_counter(Metrics.VIP_REFUSALS)
		logger.log("seating", "group", group.id, "VIP options refused", {
			"vip_pref": vip_pref,
			"wealth": group.wealth_norm,
			"refusal_chance": refusal,
		})
		return false
	return true


func _apply_assignment(group: GuestGroup, option: Dictionary) -> void:
	var venue_object: VenueObject = option["object"]
	var kind: String = option["kind"]
	var was_waiting := group.state == GuestGroup.State.WAITING_FOR_SEAT
	group.seat_access_point = Vector2i(-1, -1) if kind != "bar" else Vector2i(option.get("access_point", Vector2i(-1, -1)))
	group.bar_slot_indices.clear()
	group.table_slot_indices.clear()
	if kind == "bar":
		for slot in option.get("bar_slot_indices", []):
			group.bar_slot_indices.append(int(slot))
	else:
		for slot in option.get("table_slot_indices", []):
			group.table_slot_indices.append(int(slot))
	if was_waiting:
		group.total_wait_time += maxf(0.0, state.sim_time - group.wait_started_at)
		state.add_counter(Metrics.WAIT_TIME_SUM, group.total_wait_time)
		state.add_counter(Metrics.WAIT_TIME_COUNT)

	var was_shared := venue_object.occupied_persons > 0
	venue_object.add_group(group.id, group.size)
	group.seat_object_id = venue_object.id
	group.seat_kind = kind
	group.is_shared_table = was_shared and venue_object.type != VenueObject.Type.BAR
	if was_shared and venue_object.type != VenueObject.Type.BAR:
		state.add_counter(Metrics.SHARED_TABLE_ASSIGNMENTS)
	match kind:
		"bar":
			state.add_counter(Metrics.BAR_ASSIGNMENTS)
		"table":
			state.add_counter(Metrics.TABLE_ASSIGNMENTS)
		"vip":
			state.add_counter(Metrics.VIP_ASSIGNMENTS)

	var path: Array[Vector2i] = option["path"]
	group.path.clear()
	for cell in path:
		group.path.append(cell)
	group.path_index = 1 if group.path.size() > 1 else 0
	group.state = GuestGroup.State.WALKING_TO_SEAT
	group.seat_target_position = Vector2(group.path[group.path.size() - 1]) + Vector2(0.5, 0.5)
	group.blocked_path = false
	_plan_member_routes(group, venue_object)
	state.add_counter(Metrics.SEAT_DECISIONS)
	state.add_counter(Metrics.SEATING_TIME_SUM, state.sim_time - group.created_at)
	state.add_counter(Metrics.SEATING_TIME_COUNT)


func _plan_member_routes(group: GuestGroup, venue_object: VenueObject) -> void:
	# Every member gets its own final slot and its own path there, so the
	# group never teleports from the access point to the seats.
	group.ensure_members()
	var slot_positions: Array[Vector2] = []
	var slot_indices: Array[int] = []
	if group.seat_kind == "bar":
		slot_positions = SeatingGeometry.bar_slot_positions(venue_object)
		slot_indices = group.bar_slot_indices
	else:
		var slot_count := maxi(group.size, venue_object.capacity)
		slot_positions = SeatingGeometry.table_slot_positions(venue_object, slot_count)
		slot_indices = group.table_slot_indices
	var formation := SeatingGeometry.formation_offsets(group.size)
	var max_path := 1
	for i in group.size:
		var member := group.members[i]
		member.seat_slot = slot_indices[i] if i < slot_indices.size() else -1
		member.target_position = slot_positions[member.seat_slot] \
			if member.seat_slot >= 0 and member.seat_slot < slot_positions.size() else group.seat_target_position
		member.position = group.position + formation[i]
		member.speed_factor = 0.9 + 0.2 * GuestMember.hash01(group.id, i)
		member.arrived = false
		member.travel_time = 0.0
		var raw_cell := Vector2i(floori(member.position.x), floori(member.position.y))
		var start_cell := layout.venue_grid.nearest_walkable(raw_cell)
		var target_cell := layout.venue_grid.nearest_walkable(
			Vector2i(floori(member.target_position.x), floori(member.target_position.y)))
		if start_cell != Vector2i(-1, -1) and start_cell != raw_cell:
			member.position = Vector2(start_cell) + Vector2(0.5, 0.5)
		member.prev_position = member.position
		member.path.clear()
		if start_cell != Vector2i(-1, -1) and target_cell != Vector2i(-1, -1):
			for cell in layout.pathfinding.find_path(start_cell, target_cell):
				member.path.append(cell)
		member.path_index = 1 if member.path.size() > 1 else 0
		max_path = maxi(max_path, member.path.size())
	for member in group.members:
		# Farthest members start first so nobody has to pass a neighbour that
		# already settled on its slot.
		member.start_delay = float(max_path - member.path.size()) * 0.12 + float(member.index) * 0.02


func _decide_no_seat(group: GuestGroup, reason: String) -> Dictionary:
	var stay_bar := config.get_float("stay_at_bar_when_no_preferred_pct")
	var leave := config.get_float("leave_when_no_acceptable_pct")
	var wait_weight := maxf(stay_bar, 0.001)
	var leave_weight := maxf(leave, 0.001)
	# A venue with only a bar has no future seat to wait for. When the bar
	# is full, arrivals look around inside and walk straight back out.
	var has_table_capacity := layout.has_ordinary_table() or layout.has_vip()
	var force_leave := not has_table_capacity
	var index := 1 if force_leave else SimulationRng.pick_weighted_index([wait_weight, leave_weight],
		rng.get_stream("seating"))
	if index == 1:
		group.state = GuestGroup.State.LEAVING
		group.happy_departure = false
		group.satisfaction = 0.0
		group.path.clear()
		group.path_index = 0
		state.add_counter(Metrics.SEAT_LEAVE_DECISIONS)
		state.add_counter(Metrics.LEFT_NO_CAPACITY)
		logger.log("seating", "group", group.id, "Leaving: no acceptable seat", {
			"reason": reason,
			"forced_no_table": force_leave,
			"leave_weight": leave_weight,
			"wait_weight": wait_weight,
		})
		return {"action": "leave"}

	if group.state != GuestGroup.State.WAITING_FOR_SEAT:
		group.state = GuestGroup.State.WAITING_FOR_SEAT
		group.wait_started_at = state.sim_time
		state.add_counter(Metrics.SEAT_WAIT_DECISIONS)
	logger.log("seating", "group", group.id, "Waiting for a seat", {
		"reason": reason,
		"patience_remaining": group.patience_remaining,
	})
	return {"action": "wait"}
