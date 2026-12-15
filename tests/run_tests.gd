extends SceneTree

## Headless acceptance test runner for the Nightclub Tycoon Developer Mode
## prototype. Covers the twenty scenarios from the development plan plus
## configuration/schema consistency checks. Run with:
##   godot --headless --path . --script res://tests/run_tests.gd

const DEFAULT_CONFIG := "res://config/default_simulation_config.json"

var _test_failures: int = 0
var _total_failures: int = 0
var _test_checks: int = 0
var _current_test: String = ""
var _failed_tests: Array[String] = []


func _initialize() -> void:
	var tests: Array[String] = [
		"test_default_config_completeness",
		"test_initial_start_with_bar_only",
		"test_first_guest_enters_immediately",
		"test_stay_by_wealth",
		"test_bar_overflow_leaves",
		"test_bar_standing_positions",
		"test_revenue_markers",
		"test_progression_upgrades",
		"test_dj_unlock",
		"test_special_guest",
		"test_popularity_isolation",
		"test_budgets",
		"test_shared_table",
		"test_seat_selection_randomness",
		"test_vip_refusal",
		"test_service_priority",
		"test_patience_ranges",
		"test_service_unlock",
		"test_service_level_1_full_flow",
		"test_service_level_2",
		"test_pickup_vs_delivery_capacity",
		"test_multiple_bartenders",
		"test_pathfinding_and_blocked",
		"test_popularity_feedback",
		"test_repeatability",
		"test_live_tuning",
		"test_config_profiles",
	]
	print("Running %d test groups." % tests.size())
	for test_name in tests:
		_run_test(test_name)
	print("")
	if _failed_tests.is_empty():
		print("ALL TESTS PASSED  (%d checks)" % _test_checks)
		quit(0)
	else:
		print("FAILED TESTS (%d): %s" % [_failed_tests.size(), ", ".join(_failed_tests)])
		print("Checks: %d, failures: %d" % [_test_checks, _total_failures])
		quit(1)


func _run_test(test_name: String) -> void:
	_current_test = test_name
	_test_failures = 0
	var started := Time.get_ticks_msec()
	call(test_name)
	var elapsed := Time.get_ticks_msec() - started
	if _test_failures == 0:
		print("PASS  %-42s %4d ms" % [test_name, elapsed])
	else:
		print("FAIL  %-42s %4d ms  (%d failed checks)" % [test_name, elapsed, _test_failures])
		_failed_tests.append(test_name)


# --- Assertions --------------------------------------------------------------

func check(condition: bool, message: String) -> void:
	_test_checks += 1
	if condition:
		return
	_test_failures += 1
	_total_failures += 1
	print("  FAIL [%s] %s" % [_current_test, message])


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	check(actual == expected, "%s (expected %s, got %s)" % [message, str(expected), str(actual)])


func check_approx(actual: float, expected: float, epsilon: float, message: String) -> void:
	check(absf(actual - expected) <= epsilon,
		"%s (expected %.4f +/- %.4f, got %.4f)" % [message, expected, epsilon, actual])


func check_gt(actual: float, reference: float, message: String) -> void:
	check(actual > reference, "%s (expected > %.4f, got %.4f)" % [message, reference, actual])


func check_lt(actual: float, reference: float, message: String) -> void:
	check(actual < reference, "%s (expected < %.4f, got %.4f)" % [message, reference, actual])


# --- Shared helpers ----------------------------------------------------------

func make_config(popularity: float = -1.0) -> ConfigManager:
	var config := ConfigManager.new()
	check(config.last_error.is_empty(), "default config loads without error")
	if popularity >= 0.0:
		config.set_value("popularity", popularity)
	return config


func make_group(config: ConfigManager, state: SimulationState, layout: LayoutManager,
		segment_id: String, size: int, position: Vector2 = Vector2.INF) -> GuestGroup:
	var raw := config.get_segment_by_id(segment_id)
	if raw.is_empty():
		raw = config.get_segments()[0]
	var segment := GuestSegment.from_dict(raw)
	var group := GuestGroup.new()
	group.id = state.next_group_id
	state.next_group_id += 1
	group.segment_id = segment.id
	group.size = size
	group.budget_per_person = segment.budget_mean
	group.remaining_budget = segment.budget_mean * size
	group.preferences = {
		"bar": segment.bar_pref,
		"table": segment.table_pref,
		"vip": segment.vip_pref,
	}
	group.wealth_norm = clampf(segment.budget_mean / 200.0, 0.0, 1.0)
	group.patience_total = segment.patience_min_sec
	group.patience_remaining = segment.patience_min_sec
	group.stay_total = segment.stay_min_min * 60.0
	group.stay_remaining = group.stay_total
	group.seated_at = state.sim_time
	group.position = Vector2(layout.entrance) if position == Vector2.INF else position
	group.prev_position = group.position
	group.state = GuestGroup.State.WALKING_IN
	return group


func step_simulation(sim: SimulationController, ticks: int) -> void:
	for _i in ticks:
		sim.clock.step_once()


func make_order(state: SimulationState, group: GuestGroup, object_id: int, order_state: int,
		value: float = 20.0) -> Order:
	var order := Order.new()
	order.id = state.next_order_id
	state.next_order_id += 1
	order.group_id = group.id
	order.object_id = object_id
	order.source = "table"
	order.value = value
	order.state = order_state
	order.created_at = state.sim_time
	state.orders[order.id] = order
	group.active_orders.append(order.id)
	return order


func _revenue_markers(state: SimulationState, group_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for marker in state.markers:
		if str(marker.get("style", "")) == "revenue" and int(marker.get("group_id", -1)) == group_id:
			result.append(marker)
	return result


func make_service_harness(config: ConfigManager, layout: LayoutManager) -> Dictionary:
	var state := SimulationState.new()
	var rng := SimulationRng.new(config.get_int("random_seed"))
	var logger := DecisionLogger.new(config)
	var economy := EconomyManager.new(config, rng, state, logger)
	var orders := OrderManager.new(config, rng, state, economy, logger)
	var bar := BarManager.new(config, rng, state, economy, logger)
	orders.set_bar_manager(bar)
	var waitresses := WaitressManager.new(config, rng, state, layout, logger, orders, bar, economy)
	return {
		"state": state,
		"rng": rng,
		"logger": logger,
		"economy": economy,
		"orders": orders,
		"bar": bar,
		"waitresses": waitresses,
	}


# --- 0. Config / schema consistency -----------------------------------------

func test_default_config_completeness() -> void:
	var config := make_config()
	var json_text := FileAccess.get_file_as_string(DEFAULT_CONFIG)
	var parsed: Variant = JSON.parse_string(json_text)
	check(parsed is Dictionary, "default config is valid JSON")
	var parameters: Dictionary = (parsed as Dictionary).get("parameters", {})
	for param in ConfigSchema.get_parameters():
		var id: String = param["id"]
		check(parameters.has(id), "default config contains '%s'" % id)
		var value: Variant = config.get_value(id)
		check(value != null, "runtime config resolves '%s'" % id)
		var type_ok := false
		match str(param["type"]):
			"float": type_ok = value is float
			"int": type_ok = value is int
			"bool": type_ok = value is bool
			"enum": type_ok = value is String
		check(type_ok, "'%s' has the schema type %s" % [id, str(param["type"])])
		if value is float or value is int:
			check_gt(float(value), float(param["min"]) - 0.0001, "'%s' is above the schema minimum" % id)
			check_lt(float(value), float(param["max"]) + 0.0001, "'%s' is below the schema maximum" % id)
	for raw_segment in config.get_segments():
		for key in ConfigSchema.SEGMENT_KEYS:
			check(raw_segment.has(key), "segment %s contains '%s'" % [str(raw_segment.get("id", "?")), key])
	check_gt(float(config.get_segments().size()), 2.0, "default config ships multiple guest segments")


# --- 1. Initial start: bar only ---------------------------------------------

func test_initial_start_with_bar_only() -> void:
	var config := make_config(100.0)
	config.set_value("base_arrival_attempt_rate", 20.0)
	config.set_value("base_visit_probability_pct", 100.0)
	config.set_value("arrival_randomness_pct", 0.0)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var sim := SimulationController.new(config, layout)
	sim.waitress_manager.sync_waitresses()
	check(not layout.has_ordinary_table(), "bar-only layout has no ordinary table")
	check(sim.waitress_manager.service_unlocked(), "the bar activates the waitress service")
	check_eq(sim.state.waitresses.size(), 1, "one waitress spawns from the start")
	var waitress: Waitress = sim.state.waitresses.values()[0]
	var bar: VenueObject = layout.get_bar()
	check(waitress.idle_cell != Vector2i(-1, -1), "the starting waitress gets a staff spot")
	check(layout.venue_grid.is_walkable(waitress.idle_cell), "the staff spot is walkable")
	check(not bar.access_points.has(waitress.idle_cell),
		"the starting waitress idles outside the guest ring")

	var result := sim.start()
	check(bool(result.get("ok", false)), "simulation starts with a bar")
	step_simulation(sim, 2400)
	check_gt(sim.state.counter(Metrics.ARRIVALS), 0.0, "guests arrive at the bar-only venue")
	check_gt(sim.state.counter(Metrics.BAR_ASSIGNMENTS), 0.0, "guests stand at the bar")
	check_gt(sim.state.counter(Metrics.ORDERS_CREATED), 0.0, "bar guests place orders")
	check_gt(sim.state.counter(Metrics.BAR_ORDERS_PAID), 0.0, "direct bar orders are paid")
	check_eq(sim.state.waitresses.size(), 1, "the bar-only venue keeps its waitress")
	check_gt(sim.state.counter(Metrics.LEFT_NO_CAPACITY), 0.0,
		"guests leave when the bar is full and no tables exist")


# --- 1a. The first guest enters immediately and alone -----------------------

func test_first_guest_enters_immediately() -> void:
	var config := make_config(100.0)
	config.set_value("base_arrival_attempt_rate", 8.0)
	# Even with a zero visit chance the guaranteed first guest enters.
	config.set_value("base_visit_probability_pct", 0.0)
	var layout := LayoutManager.new(config)
	layout.with_starting_layout()
	var sim := SimulationController.new(config, layout)
	check_eq(sim.state.groups.size(), 0, "the venue starts empty")
	sim.start()
	sim.clock.step_once()
	check_eq(sim.state.groups.size(), 1, "the first guest enters on the first tick")
	var group: GuestGroup = sim.state.groups.values()[0]
	check_eq(group.size, 1, "the first guest arrives alone")
	check_eq(group.state, GuestGroup.State.WALKING_IN, "the first guest walks in")
	check_eq(sim.state.counter(Metrics.ARRIVALS), 1.0, "the first guest is counted once")


# --- 1aa. Poorer guests stay shorter ----------------------------------------

func test_stay_by_wealth() -> void:
	var config := make_config()
	var generator := GuestGenerator.new(config, SimulationRng.new(config.get_int("random_seed")))
	var state := SimulationState.new()
	var averages: Dictionary = {}
	for segment_id in ["poor", "low", "wealthy"]:
		var segment := generator.get_segment(segment_id)
		var total := 0.0
		for _i in 60:
			var group := generator.build_group(state, segment, {})
			total += group.stay_total
		averages[segment_id] = total / 60.0
	check_lt(averages["poor"], averages["low"], "poor guests stay less than low guests")
	check_lt(averages["low"], averages["wealthy"], "low guests stay less than wealthy guests")
	check_lt(averages["poor"], 360.0 * 0.55, "the poorest guests stay roughly 60% shorter")


# --- 1b. Bar overflow: enter, look around, leave -----------------------------

func test_bar_overflow_leaves() -> void:
	var config := make_config(100.0)
	config.set_value("bar_standing_capacity", 1)
	config.set_value("entry_walk_cells", 3)
	config.set_value("base_arrival_attempt_rate", 0.0)
	var layout := LayoutManager.new(config)
	layout.with_starting_layout()
	var sim := SimulationController.new(config, layout)
	var bar: VenueObject = layout.get_bar()
	bar.add_group(999, 1)
	check(bar.is_full(), "the only bar spot is occupied")

	var group := make_group(config, sim.state, layout, "poor", 1)
	sim.state.groups[group.id] = group
	sim.arrival_manager._assign_entry_path(group)
	check(not group.path.is_empty(), "a newly arrived group walks inside before deciding")
	sim.start()
	var entrance := Vector2(layout.entrance) + Vector2(0.5, 0.5)
	var max_distance := 0.0
	for _i in 240:
		sim.clock.step_once()
		max_distance = maxf(max_distance, group.position.distance_to(entrance))
		if not sim.state.groups.has(group.id):
			break
	check_gt(max_distance, 0.5, "the group entered the venue before leaving")
	check_eq(group.state, GuestGroup.State.DEPARTED, "the group leaves when no table is available")
	check_gt(sim.state.counter(Metrics.LEFT_NO_CAPACITY), 0.0,
		"bar overflow is counted as a no-capacity departure")


# --- 1c. Bar guests stand around the bar ------------------------------------

func test_bar_standing_positions() -> void:
	var config := make_config()
	config.set_value("base_arrival_attempt_rate", 0.0)
	var layout := LayoutManager.new(config)
	layout.with_starting_layout()
	var sim := SimulationController.new(config, layout)
	var bar: VenueObject = layout.get_bar()
	var groups: Array[GuestGroup] = []
	for i in 4:
		var group := make_group(config, sim.state, layout, "poor", 1 + i % 3)
		sim.state.groups[group.id] = group
		groups.append(group)
	var spots: Dictionary = {}
	for group in groups:
		var result := sim.seating_manager.assign_seat(group)
		check_eq(result.get("action", ""), "bar", "every guest is seated at the bar")
		check(bar.access_points.has(group.seat_access_point),
			"a bar guest reserves an access point on the bar ring")
		check(not spots.has(group.seat_access_point),
			"each bar group reserves a different spot around the bar")
		spots[group.seat_access_point] = true
		check_eq(group.path[group.path.size() - 1], group.seat_access_point,
			"the group walks to its reserved bar spot")
	check_eq(spots.size(), groups.size(), "the groups form a ring of distinct bar spots")


# --- 1d. Revenue popups appear above the paying group ------------------------

func test_revenue_markers() -> void:
	var config := make_config()
	var layout := LayoutManager.new(config)
	layout.with_starting_layout()
	var sim := SimulationController.new(config, layout)
	var bar: VenueObject = layout.get_bar()
	var group := make_group(config, sim.state, layout, "poor", 3)
	sim.state.groups[group.id] = group
	sim.seating_manager.assign_seat(group)
	check_eq(group.seat_kind, "bar", "the paying group stands at the bar")

	var first := make_order(sim.state, group, bar.id, Order.State.READY, 12.0)
	var first_amount := sim.economy_manager.pay_order(first, group, "test payment")
	check_gt(first_amount, 0.0, "the order is paid")
	var markers := _revenue_markers(sim.state, group.id)
	check_eq(markers.size(), 1, "one revenue popup appears per payer")
	check_eq(str(markers[0]["style"]), "revenue", "the popup is a revenue popup")
	check(str(markers[0]["text"]).begins_with("+$"), "the popup shows a cash amount")
	check_eq(markers[0]["position"], group.position, "the popup sits above the paying group")

	var second := make_order(sim.state, group, bar.id, Order.State.READY, 8.0)
	var second_amount := sim.economy_manager.pay_order(second, group, "test payment")
	var merged := _revenue_markers(sim.state, group.id)
	check_eq(merged.size(), 1, "a fast second payment merges into the same popup")
	check_approx(float(merged[0]["amount"]), first_amount + second_amount, 0.0001,
		"the merged popup shows the total paid")
	check_eq(str(merged[0]["text"]), "+$%.2f" % float(merged[0]["amount"]),
		"the merged popup text matches its total")

	sim.state.tick_markers(config.get_float("feedback_marker_duration_sec") + 1.0)
	check(_revenue_markers(sim.state, group.id).is_empty(), "the revenue popup expires")


# --- 1e. Progression upgrades ------------------------------------------------

func test_progression_upgrades() -> void:
	var config := make_config()
	var layout := LayoutManager.new(config)
	var sim := SimulationController.new(config, layout)
	sim.start_new_run()
	check_eq(layout.objects.size(), 1, "a new run starts with only one object")
	var bar: VenueObject = layout.get_bar()
	check(bar != null, "the starting object is the bar")
	check_eq(bar.cell, layout.centered_bar_cell(), "the starting bar is centered")
	check_eq(sim.state.waitresses.size(), 1, "the new run starts with a waitress at the bar")

	var table_info := sim.progression.get_upgrade("table")
	check(table_info.has("cost"), "the table upgrade exposes a price")
	sim.state.money = 0.0
	var before_count := layout.objects_of_type(VenueObject.Type.TABLE).size()
	var refused := sim.progression.buy("table")
	check(not bool(refused.get("ok", true)), "an upgrade cannot be bought without cash")
	check_eq(layout.objects_of_type(VenueObject.Type.TABLE).size(), before_count,
		"a refused purchase places nothing")

	sim.state.money = 1000.0
	var first_cost := sim.progression.upgrade_cost("table")
	var before_money := sim.state.money
	var purchased := sim.progression.buy("table")
	check(bool(purchased.get("ok", false)), "a table can be bought with cash")
	check_approx(sim.state.money, before_money - first_cost, 0.0001, "the table price is deducted")
	check_eq(layout.objects_of_type(VenueObject.Type.TABLE).size(), 1, "the bought table is placed")
	var table: VenueObject = layout.objects_of_type(VenueObject.Type.TABLE)[0]
	check(sim.progression.static_slots("table").has(table.cell),
		"the table appears at a static progression slot")
	check(sim.progression.upgrade_cost("table") > first_cost, "the next table costs more")

	sim.progression.buy("table")
	check_eq(layout.objects_of_type(VenueObject.Type.TABLE).size(), 2, "a second table can be bought")
	var table_a: VenueObject = layout.objects_of_type(VenueObject.Type.TABLE)[0]
	var table_b: VenueObject = layout.objects_of_type(VenueObject.Type.TABLE)[1]
	check(table_a.cell != table_b.cell, "each table uses a different static slot")

	sim.state.money = 5000.0
	while layout.objects_of_type(VenueObject.Type.TABLE).size() < config.get_int("max_ordinary_tables"):
		sim.progression.buy("table")
	check_eq(layout.objects_of_type(VenueObject.Type.TABLE).size(),
		config.get_int("max_ordinary_tables"), "the table cap is respected")
	check(bool(sim.progression.get_upgrade("table")["maxed"]), "a maxed table upgrade is reported as maxed")
	check(not bool(sim.progression.buy("table").get("ok", true)), "a maxed upgrade cannot be bought")

	check(sim.progression.buy("dj").get("ok", false), "the DJ booth can be bought")
	check(layout.has_dj_zone(), "the DJ object is placed")
	check(config.get_bool("dj_purchased"), "buying the DJ booth enables the DJ system")
	check_eq(sim.progression.get_upgrade("dj")["level"], 1, "the DJ booth is a single upgrade")
	check(not bool(sim.progression.buy("dj").get("ok", true)), "a second DJ booth cannot be bought")

	sim.progression.buy("vip")
	check_eq(layout.objects_of_type(VenueObject.Type.VIP).size(), 1, "a VIP booth can be bought")
	check_eq(sim.progression.get_upgrade("vip")["level"], 1, "the VIP level is tracked from the layout")


# --- 2. DJ unlock ------------------------------------------------------------

func test_dj_unlock() -> void:
	var config := make_config()
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var sim := SimulationController.new(config, layout)
	var dj := sim.dj_manager
	check(not dj.is_active(), "DJ is inactive by default")
	check_eq(dj.effective_track_count(), 0, "no soundtracks while the DJ is off")
	check_approx(dj.music_quality(), 0.0, 0.0001, "no music quality while the DJ is off")
	check_approx(dj.rotation_interval_seconds(), 0.0, 0.0001, "no rotation while the DJ is off")

	config.set_value("dj_purchased", true)
	check(dj.is_active(), "DJ activates after purchase")
	check_eq(dj.effective_track_count(), 1, "DJ starts with one soundtrack")
	var low_interval := dj.rotation_interval_seconds()
	check_gt(low_interval, 0.0, "rotation interval becomes active with the DJ")

	config.set_value("sound_system_level", 10)
	config.set_value("dj_equipment_level", 10)
	config.set_value("dj_experience_level", 10)
	check_eq(dj.effective_track_count(), 12, "upgrade levels grow the soundtrack library")
	check_gt(dj.music_quality(), 0.9, "upgrade levels raise music quality")
	check_lt(dj.rotation_interval_seconds(), low_interval, "upgrades shorten the rotation interval")

	config.set_value("dj_purchased", false)
	check(not dj.is_active(), "DJ can be switched off again")
	check_eq(dj.effective_track_count(), 0, "soundtrack count disappears when DJ is off")


# --- 3. Special guest -------------------------------------------------------

func test_special_guest() -> void:
	var config := make_config(0.0)
	var rng := SimulationRng.new(config.get_int("random_seed"))
	var generator := GuestGenerator.new(config, rng)
	var special := generator.get_special_segment()
	check(special != null, "a special segment exists")
	check(special.special, "the special segment is flagged")
	var state := SimulationState.new()
	var forced := generator.generate_group(state, 0.0, true, {})
	check(forced != null, "a forced special guest can be generated at low popularity")
	check(forced.special, "forced guest belongs to the special segment")
	check_gt(forced.budget_per_person, 100.0, "special guest has a high budget")

	config.set_value("base_arrival_attempt_rate", 30.0)
	config.set_value("base_visit_probability_pct", 100.0)
	config.set_value("arrival_randomness_pct", 0.0)
	config.set_value("special_guest_chance_pct", 20.0)
	config.set_value("special_guest_refusal_chance_pct", 90.0)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var sim := SimulationController.new(config, layout)
	sim.start()
	step_simulation(sim, 3600)
	check_gt(sim.state.counter(Metrics.SPECIAL_REFUSED), 0.0, "low venue quality can refuse special guests")
	check_gt(sim.state.counter(Metrics.SPECIAL_GUESTS), 0.0, "some special guests still enter")
	check_gt(sim.state.sim_time, 0.0, "refusals do not block the simulation clock")
	check_gt(sim.state.counter(Metrics.ARRIVALS), sim.state.counter(Metrics.SPECIAL_GUESTS),
		"ordinary guests still enter alongside the special ones")
	for group in sim.state.groups.values():
		var typed_group: GuestGroup = group
		var segment := sim.guest_generator.get_segment(typed_group.segment_id)
		check(segment != null, "every active group maps to a configured segment")
		if segment != null:
			check_eq(typed_group.special, segment.special, "special flag matches the segment definition")


# --- 4. Popularity isolation -------------------------------------------------

func test_popularity_isolation() -> void:
	var config := make_config(10.0)
	var rng := SimulationRng.new(4242)
	var generator := GuestGenerator.new(config, rng)
	var arrival := ArrivalManager.new(config, rng, SimulationState.new(), generator,
		LayoutManager.new(config), DecisionLogger.new(config))
	var chance_low := arrival.compute_visit_chance(10.0)
	var chance_high := arrival.compute_visit_chance(90.0)
	check_gt(chance_high, chance_low, "higher popularity raises the visit chance")

	var poor := generator.get_segment("poor")
	var wealthy := generator.get_segment("wealthy")
	var poor_weight_low := generator.segment_weight(poor, 10.0)
	var poor_weight_high := generator.segment_weight(poor, 90.0)
	var wealthy_weight_low := generator.segment_weight(wealthy, 10.0)
	var wealthy_weight_high := generator.segment_weight(wealthy, 90.0)
	check_gt(poor_weight_low, poor_weight_high, "popularity shifts the mix away from the poor segment")
	check_gt(wealthy_weight_high, wealthy_weight_low, "popularity shifts the mix toward the wealthy segment")

	config.set_value("base_arrival_attempt_rate", 0.0)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var sim := SimulationController.new(config, layout)
	var group := make_group(config, sim.state, layout, "poor", 2)
	group.state = GuestGroup.State.SEATED
	sim.state.groups[group.id] = group
	var stay_before := group.stay_total
	config.set_value("popularity", 95.0)
	step_simulation(sim, 40)
	check_approx(group.stay_total, stay_before, 0.0001, "popularity does not retroactively change stay duration")
	check_approx(group.stay_remaining, stay_before - 10.0, 0.5, "stay time only counts down with simulation time")


# --- 5. Budgets --------------------------------------------------------------

func test_budgets() -> void:
	var config := make_config()
	var rng := SimulationRng.new(config.get_int("random_seed"))
	var generator := GuestGenerator.new(config, rng)
	for raw in config.get_segments():
		var segment := GuestSegment.from_dict(raw)
		var variation := config.get_float("budget_variation_pct") / 100.0
		for _i in 50:
			var budget := generator.roll_budget(segment)
			check_gt(budget, segment.budget_mean * (1.0 - variation) - 0.001,
				"budget stays inside the lower variation for %s" % segment.id)
			check_lt(budget, segment.budget_mean * (1.0 + variation) + 0.001,
				"budget stays inside the upper variation for %s" % segment.id)
	config.set_value("budget_variation_pct", 0.0)
	for _i in 20:
		var exact := generator.roll_budget(generator.get_segment("poor"))
		check_approx(exact, generator.get_segment("poor").budget_mean, 0.0001,
			"zero variation produces the segment mean budget")
	check(config.set_segment_value("poor", "budget_mean", 77.0), "segment budget can be edited live")
	generator.refresh_segments()
	check_approx(generator.get_segment("poor").budget_mean, 77.0, 0.0001,
		"edited segment budget reaches the generator")
	check(not config.set_segment_value("missing_segment", "budget_mean", 10.0),
		"editing an unknown segment fails cleanly")


# --- 6. Shared table --------------------------------------------------------

func test_shared_table() -> void:
	var config := make_config(50.0)
	config.set_value("shared_table_chance_pct", 100.0)
	var layout := LayoutManager.new(config)
	var add_result := layout.add_object(VenueObject.Type.TABLE, Vector2i(10, 8))
	var table: VenueObject = add_result["object"]
	check_eq(table.capacity, 4, "ordinary table uses the configured capacity")
	var state := SimulationState.new()
	var rng := SimulationRng.new(777)
	var logger := DecisionLogger.new(config)
	var seating := SeatingManager.new(config, rng, state, layout, logger)

	var group_a := make_group(config, state, layout, "poor", 2)
	state.groups[group_a.id] = group_a
	var result_a := seating.assign_seat(group_a)
	check_eq(str(result_a.get("action", "")), "table", "first group takes the empty table")
	check_eq(table.occupied_persons, 2, "first group occupies two seats")

	var group_b := make_group(config, state, layout, "low", 2)
	state.groups[group_b.id] = group_b
	var result_b := seating.assign_seat(group_b)
	check_eq(str(result_b.get("action", "")), "table", "shared-table roll can seat a second group")
	check_eq(table.occupied_persons, 4, "shared seating fills the table exactly")
	check(group_b.is_shared_table, "second group is marked as sharing")
	check_gt(state.counter(Metrics.SHARED_TABLE_ASSIGNMENTS), 0.0, "shared assignments are counted")

	config.set_value("stay_at_bar_when_no_preferred_pct", 0.0)
	config.set_value("leave_when_no_acceptable_pct", 100.0)
	var group_c := make_group(config, state, layout, "medium", 1)
	state.groups[group_c.id] = group_c
	var result_c := seating.assign_seat(group_c)
	check_eq(str(result_c.get("action", "")), "leave", "a full table rejects another group")
	check(table.occupied_persons <= table.capacity, "table capacity is never exceeded")

	# Shared chance 0 must prevent sharing an occupied table.
	var config_no_share := make_config(50.0)
	config_no_share.set_value("shared_table_chance_pct", 0.0)
	config_no_share.set_value("stay_at_bar_when_no_preferred_pct", 0.0)
	config_no_share.set_value("leave_when_no_acceptable_pct", 100.0)
	var layout_no_share := LayoutManager.new(config_no_share)
	var no_share_object: VenueObject = layout_no_share.add_object(VenueObject.Type.TABLE, Vector2i(10, 8))["object"]
	var state_no_share := SimulationState.new()
	var seating_no_share := SeatingManager.new(config_no_share, SimulationRng.new(778), state_no_share,
		layout_no_share, DecisionLogger.new(config_no_share))
	var first := make_group(config_no_share, state_no_share, layout_no_share, "poor", 2)
	state_no_share.groups[first.id] = first
	seating_no_share.assign_seat(first)
	var second := make_group(config_no_share, state_no_share, layout_no_share, "low", 2)
	state_no_share.groups[second.id] = second
	var no_share_result := seating_no_share.assign_seat(second)
	check_eq(str(no_share_result.get("action", "")), "leave", "zero shared chance prevents a shared table")
	check_eq(no_share_object.occupied_persons, 2, "refused group does not alter occupancy")


# --- 7. Seat selection randomness -------------------------------------------

func test_seat_selection_randomness() -> void:
	var config := make_config(50.0)
	config.set_value("seating_randomness_pct", 100.0)
	var layout := LayoutManager.new(config)
	var table_a: VenueObject = layout.add_object(VenueObject.Type.TABLE, Vector2i(5, 5))["object"]
	var table_b: VenueObject = layout.add_object(VenueObject.Type.TABLE, Vector2i(20, 15))["object"]
	var state := SimulationState.new()
	var seating := SeatingManager.new(config, SimulationRng.new(999), state, layout, DecisionLogger.new(config))
	var seen: Dictionary = {}
	for _i in 80:
		layout.reset_occupancy()
		var group := make_group(config, state, layout, "medium", 1)
		state.groups[group.id] = group
		seating.assign_seat(group)
		state.groups.erase(group.id)
		seen[group.seat_object_id] = true
	check(seen.has(table_a.id), "the farther table can still win a seating roll")
	check(seen.has(table_b.id), "the nearer table can win a seating roll")
	check_eq(seen.size(), 2, "both tables are reachable candidates")

	config.set_value("seating_randomness_pct", 0.0)
	config.set_value("distance_influence_pct", 100.0)
	layout.reset_occupancy()
	var score_group := make_group(config, state, layout, "medium", 1)
	var origin := Vector2i(roundi(score_group.position.x), roundi(score_group.position.y))
	var route_a := layout.pathfinding.path_to_object(origin, table_a)
	var route_b := layout.pathfinding.path_to_object(origin, table_b)
	check(bool(route_a["reachable"]) and bool(route_b["reachable"]), "both tables are reachable for scoring")
	var score_a := seating._score_candidate(score_group, table_a, "table", int(route_a["length"]))
	var score_b := seating._score_candidate(score_group, table_b, "table", int(route_b["length"]))
	check_gt(float(score_b["score"]), float(score_a["score"]),
		"distance weight gives the nearer table a higher candidate score")


# --- 8. VIP refusal ---------------------------------------------------------

func test_vip_refusal() -> void:
	var config := make_config(50.0)
	config.set_value("refuse_vip_if_low_preference_pct", 100.0)
	config.set_value("stay_at_bar_when_no_preferred_pct", 0.0)
	config.set_value("leave_when_no_acceptable_pct", 100.0)
	config.set_value("bar_standing_capacity", 1)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var vip: VenueObject = layout.add_object(VenueObject.Type.VIP, Vector2i(20, 8))["object"]
	var bar: VenueObject = layout.get_bar()
	bar.occupied_persons = 1
	bar.group_ids = [999]
	var state := SimulationState.new()
	var seating := SeatingManager.new(config, SimulationRng.new(31337), state, layout, DecisionLogger.new(config))
	var group := make_group(config, state, layout, "poor", 1)
	group.preferences = {"bar": 0.0, "table": 0.0, "vip": 0.0}
	group.wealth_norm = 0.0
	state.groups[group.id] = group
	var refused := seating.assign_seat(group)
	check_gt(state.counter(Metrics.VIP_REFUSALS), 0.0, "low preference can trigger a VIP refusal")
	check_eq(str(refused.get("action", "")), "leave", "with no other seat the group leaves")

	config.set_value("refuse_vip_if_low_preference_pct", 0.0)
	layout.reset_occupancy()
	bar.occupied_persons = 1
	bar.group_ids = [999]
	var group_two := make_group(config, state, layout, "wealthy", 1)
	group_two.preferences = {"bar": 0.0, "table": 0.0, "vip": 1.0}
	group_two.wealth_norm = 1.0
	state.groups[group_two.id] = group_two
	var accepted := seating.assign_seat(group_two)
	check_eq(str(accepted.get("action", "")), "vip", "VIP is accepted when refusal is disabled")
	check_eq(vip.occupied_persons, 1, "accepted group occupies the VIP booth")


# --- 9. Service priority ----------------------------------------------------

func test_service_priority() -> void:
	var config := make_config()
	config.set_value("priority_randomness_influence_pct", 0.0)
	config.set_value("service_task_randomness_pct", 0.0)
	var rng := SimulationRng.new(2020)
	var calc := ServicePriorityCalculator.new(config, rng)
	var weights := calc.normalized_weights()
	var total := 0.0
	for key in weights.keys():
		total += float(weights[key])
	check_approx(total, 1.0, 0.0001, "priority weights are normalized")
	var state := SimulationState.new()
	var layout := LayoutManager.new(config)

	var poor_group := make_group(config, state, layout, "poor", 1)
	var rich_group := make_group(config, state, layout, "vip_special", 1)
	var poor_order := make_order(state, poor_group, 1, Order.State.REQUESTED)
	var rich_order := make_order(state, rich_group, 1, Order.State.REQUESTED)
	var task_base := {"task_type": "order_request", "path_length": 4, "max_distance": 40}
	var poor_task := task_base.duplicate()
	poor_task["order"] = poor_order
	poor_task["group"] = poor_group
	var rich_task := task_base.duplicate()
	rich_task["order"] = rich_order
	rich_task["group"] = rich_group
	var poor_score := calc.score_task(poor_task, 0.0)
	var rich_score := calc.score_task(rich_task, 0.0)
	check_gt(float(rich_score["deterministic"]), float(poor_score["deterministic"]),
		"wealth raises the deterministic priority score")

	var waiting_calc := ServicePriorityCalculator.new(config, SimulationRng.new(2020))
	var old_order := rich_order
	old_order.created_at = 0.0
	var fresh_task := task_base.duplicate()
	var fresh_order := make_order(state, rich_group, 1, Order.State.REQUESTED)
	fresh_order.created_at = 120.0
	fresh_task["order"] = fresh_order
	fresh_task["group"] = rich_group
	var old_task := task_base.duplicate()
	old_task["order"] = old_order
	old_task["group"] = rich_group
	var old_score := waiting_calc.score_task(old_task, 120.0)
	var fresh_score := waiting_calc.score_task(fresh_task, 120.0)
	check_gt(float(old_score["deterministic"]), float(fresh_score["deterministic"]),
		"waiting time compensates and raises priority")

	var distance_calc := ServicePriorityCalculator.new(config, SimulationRng.new(2020))
	var near_task := task_base.duplicate()
	near_task["order"] = rich_order
	near_task["group"] = rich_group
	near_task["path_length"] = 2
	var far_task := task_base.duplicate()
	far_task["order"] = rich_order
	far_task["group"] = rich_group
	far_task["path_length"] = 38
	var near_score := distance_calc.score_task(near_task, 0.0)
	var far_score := distance_calc.score_task(far_task, 0.0)
	check_gt(float(near_score["deterministic"]), float(far_score["deterministic"]),
		"distance lowers the deterministic priority score")

	config.set_value("priority_randomness_influence_pct", 100.0)
	config.set_value("service_task_randomness_pct", 0.0)
	var random_calc := ServicePriorityCalculator.new(config, SimulationRng.new(5150))
	var unique_finals: Dictionary = {}
	for _i in 12:
		var result := random_calc.score_task(near_task, 0.0)
		unique_finals[snappedf(float(result["final"]), 0.0001)] = true
		check(result.has("deterministic") and result.has("random"),
			"priority result exposes deterministic and random components")
	check_gt(unique_finals.size(), 1, "100% randomness produces varying final scores")
	check_gt(float(config.get_float("priority_randomness_influence_pct")), 0.0,
		"priority randomness is exposed as a tunable parameter")


# --- 10. Patience -----------------------------------------------------------

func test_patience_ranges() -> void:
	var config := make_config()
	config.set_value("waiting_time_randomness_pct", 0.0)
	var generator := GuestGenerator.new(config, SimulationRng.new(1234))
	var poor := generator.get_segment("poor")
	var wealthy := generator.get_segment("wealthy")
	var vip := generator.get_segment("vip_special")
	check_gt(poor.patience_min_sec, wealthy.patience_min_sec, "poor patience starts above wealthy patience")
	check_gt(wealthy.patience_min_sec, vip.patience_min_sec, "wealthy patience starts above VIP patience")
	var poor_total := 0.0
	var wealthy_total := 0.0
	for _i in 40:
		var poor_value := generator.roll_patience(poor)
		var wealthy_value := generator.roll_patience(wealthy)
		check(poor_value >= poor.patience_min_sec - 0.001 and poor_value <= poor.patience_max_sec + 0.001,
			"poor patience stays within its segment range")
		check(wealthy_value >= wealthy.patience_min_sec - 0.001 and wealthy_value <= wealthy.patience_max_sec + 0.001,
			"wealthy patience stays within its segment range")
		poor_total += poor_value
		wealthy_total += wealthy_value
	check_gt(poor_total / 40.0, wealthy_total / 40.0, "poor guests wait longer on average")
	config.set_value("waiting_time_randomness_pct", 50.0)
	var unique: Dictionary = {}
	for _i in 60:
		unique[snappedf(generator.roll_patience(poor), 0.01)] = true
	check_gt(unique.size(), 10, "patience has meaningful individual variation")


# --- 11. Service unlock -----------------------------------------------------

func test_service_unlock() -> void:
	var config := make_config()
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.TABLE, Vector2i(12, 6))
	var sim := SimulationController.new(config, layout)
	sim.waitress_manager.sync_waitresses()
	check(sim.state.waitresses.is_empty(), "a table without a bar does not spawn a waitress")
	check(not sim.waitress_manager.service_unlocked(), "service requires a bar")

	var bar: VenueObject = layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))["object"]
	sim.waitress_manager.sync_waitresses()
	check_eq(sim.state.waitresses.size(), 1, "the bar spawns a waitress from the start")
	check(sim.waitress_manager.service_unlocked(), "service unlocks with a bar")
	var waitress: Waitress = sim.state.waitresses.values()[0]
	check(waitress.idle_cell != Vector2i(-1, -1) and layout.venue_grid.is_walkable(waitress.idle_cell),
		"the waitress idles on a walkable staff spot")
	check(not bar.access_points.has(waitress.idle_cell), "the staff spot stays outside the guest ring")

	layout.add_object(VenueObject.Type.VIP, Vector2i(20, 6))
	sim.waitress_manager.sync_waitresses()
	check_eq(sim.state.waitresses.size(), 1, "VIP booths do not spawn extra waitresses")
	config.set_value("waitress_count", 2)
	sim.waitress_manager.sync_waitresses()
	check_eq(sim.state.waitresses.size(), 2, "live waitress count adds a second waitress")
	config.set_value("waitress_count", 0)
	sim.waitress_manager.sync_waitresses()
	check(sim.state.waitresses.is_empty(), "waitress count can be reduced to zero")
	config.set_value("waitress_count", 1)
	sim.waitress_manager.sync_waitresses()
	layout.remove_object(bar.id)
	sim.waitress_manager.sync_waitresses()
	check(sim.state.waitresses.is_empty(), "removing the bar releases the waitresses")
	check(not sim.waitress_manager.service_unlocked(), "service deactivates without a bar")


# --- 12. Service Level 1 full flow ------------------------------------------

func test_service_level_1_full_flow() -> void:
	var config := make_config(100.0)
	config.set_value("base_arrival_attempt_rate", 6.0)
	config.set_value("base_visit_probability_pct", 100.0)
	config.set_value("arrival_randomness_pct", 0.0)
	config.set_value("first_order_delay_sec", 5.0)
	config.set_value("base_preparation_time_sec", 5.0)
	config.set_value("preparation_time_randomness_pct", 0.0)
	config.set_value("bar_standing_capacity", 1)
	config.set_value("shared_table_chance_pct", 100.0)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	layout.add_object(VenueObject.Type.TABLE, Vector2i(13, 5))
	layout.add_object(VenueObject.Type.TABLE, Vector2i(18, 5))
	layout.add_object(VenueObject.Type.TABLE, Vector2i(13, 11))
	var sim := SimulationController.new(config, layout)
	sim.start()
	step_simulation(sim, 3600)
	var table_delivered := false
	var table_paid := false
	var max_state := 0
	for raw_order in sim.state.orders.values():
		var order: Order = raw_order
		if order.source != "table":
			continue
		max_state = maxi(max_state, order.state)
		if order.state == Order.State.DELIVERED or order.state == Order.State.PAID:
			table_delivered = true
		if order.state == Order.State.PAID:
			table_paid = true
	check(table_delivered, "waitress delivers at least one table order")
	check(table_paid, "delivered table order is paid through the waitress")
	check_gt(sim.state.counter(Metrics.ORDERS_DELIVERED), 0.0, "delivery counter increments")
	check_gt(sim.state.counter(Metrics.ORDERS_PAID), 0.0, "paid counter increments")
	check_gt(sim.state.counter(Metrics.PREP_TIME_SUM), 0.0, "preparation time is measured")
	check_eq(sim.state.waitresses.size(), 1, "one waitress completes the flow")
	check(max_state >= Order.State.PAID, "table order reaches the paid state")


# --- 13. Service Experience Level 2 -----------------------------------------

func _make_level2_scene(level: int) -> Dictionary:
	var config := make_config(50.0)
	config.set_value("service_experience_level", level)
	config.set_value("enable_level2_post_delivery_collection", true)
	config.set_value("interaction_time_sec", 0.5)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var table_one: VenueObject = layout.add_object(VenueObject.Type.TABLE, Vector2i(12, 5))["object"]
	var table_two: VenueObject = layout.add_object(VenueObject.Type.TABLE, Vector2i(18, 5))["object"]
	var harness := make_service_harness(config, layout)
	var state: SimulationState = harness["state"]
	var group_a := make_group(config, state, layout, "medium", 2)
	group_a.state = GuestGroup.State.SEATED
	group_a.seat_object_id = table_one.id
	group_a.seat_kind = "table"
	state.groups[group_a.id] = group_a
	table_one.add_group(group_a.id, group_a.size)
	var group_b := make_group(config, state, layout, "medium", 2)
	group_b.state = GuestGroup.State.SEATED
	group_b.seat_object_id = table_two.id
	group_b.seat_kind = "table"
	state.groups[group_b.id] = group_b
	table_two.add_group(group_b.id, group_b.size)
	harness["table_one"] = table_one
	harness["table_two"] = table_two
	harness["group_a"] = group_a
	harness["group_b"] = group_b
	var order_one := make_order(state, group_a, table_one.id, Order.State.PICKED_UP, 20.0)
	order_one.waitress_id = 1
	var order_two := make_order(state, group_b, table_two.id, Order.State.REQUESTED, 20.0)
	harness["order_one"] = order_one
	harness["order_two"] = order_two
	return harness


func _make_waitress(harness: Dictionary, table: VenueObject, carrying: Array[int]) -> Waitress:
	var state: SimulationState = harness["state"]
	var waitress := Waitress.new()
	waitress.id = 1
	waitress.state = Waitress.State.DELIVER_BATCH
	waitress.position = Vector2(table.access_points[0]) + Vector2(0.5, 0.5)
	waitress.prev_position = waitress.position
	waitress.target_object_id = table.id
	waitress.target_order_id = carrying[0] if not carrying.is_empty() else -1
	var typed_carrying: Array[int] = []
	for id in carrying:
		typed_carrying.append(int(id))
	waitress.carrying = typed_carrying
	state.waitresses[waitress.id] = waitress
	return waitress


func test_service_level_2() -> void:
	var harness := _make_level2_scene(2)
	var waitress := _make_waitress(harness, harness["table_one"], [harness["order_one"].id])
	var manager: WaitressManager = harness["waitresses"]
	manager._tick_delivery(waitress, 0.25)
	check(waitress.carrying.is_empty(), "level 2 delivers the current batch")
	check_eq(waitress.state, Waitress.State.WALK_TO_BAR, "the waitress returns to the bar after delivery")
	check_eq(waitress.bar_task_mode, "home", "the return trip is a home trip")
	manager._on_reached_bar(waitress)
	check_eq(waitress.state, Waitress.State.IDLE, "level 2 idles at the bar after delivery")
	check_approx(waitress.timer, 0.0, 0.0001, "level 2 selects the next task immediately at the bar")

	# While carrying an undelivered order the waitress must keep delivering.
	var harness_busy := _make_level2_scene(2)
	var table_two: VenueObject = harness_busy["table_two"]
	var order_three := make_order(harness_busy["state"], harness_busy["group_b"], table_two.id,
		Order.State.PICKED_UP, 15.0)
	order_three.waitress_id = 1
	var waitress_busy := _make_waitress(harness_busy, harness_busy["table_one"],
		[harness_busy["order_one"].id, order_three.id])
	var manager_busy: WaitressManager = harness_busy["waitresses"]
	manager_busy._tick_delivery(waitress_busy, 0.25)
	check_eq(waitress_busy.state, Waitress.State.DELIVER_BATCH,
		"level 2 does not collect while undelivered orders remain")
	check_eq(waitress_busy.target_order_id, order_three.id,
		"level 2 continues with the next carried delivery")

	var harness_level1 := _make_level2_scene(1)
	var waitress_level1 := _make_waitress(harness_level1, harness_level1["table_one"],
		[harness_level1["order_one"].id])
	var manager_level1: WaitressManager = harness_level1["waitresses"]
	manager_level1._tick_delivery(waitress_level1, 0.25)
	check_eq(waitress_level1.state, Waitress.State.WALK_TO_BAR,
		"level 1 also returns to the bar after delivering the batch")
	manager_level1._on_reached_bar(waitress_level1)
	check_eq(waitress_level1.state, Waitress.State.IDLE, "level 1 idles at the bar")
	check_gt(waitress_level1.timer, 0.0, "level 1 waits before selecting the next task")


# --- 14. Pickup vs delivery capacity ----------------------------------------

func test_pickup_vs_delivery_capacity() -> void:
	var config := make_config(50.0)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var table: VenueObject = layout.add_object(VenueObject.Type.TABLE, Vector2i(12, 5))["object"]
	layout.add_object(VenueObject.Type.TABLE, Vector2i(18, 5))
	var harness := make_service_harness(config, layout)
	var state: SimulationState = harness["state"]
	var group := make_group(config, state, layout, "medium", 2)
	group.state = GuestGroup.State.SEATED
	group.seat_object_id = table.id
	group.seat_kind = "table"
	state.groups[group.id] = group
	table.add_group(group.id, group.size)

	config.set_value("pickup_capacity", 1)
	config.set_value("delivery_capacity", 4)
	var orders: Array[Order] = []
	for _i in 4:
		orders.append(make_order(state, group, table.id, Order.State.READY, 10.0))
	var waitress := Waitress.new()
	waitress.id = 1
	waitress.state = Waitress.State.PICKUP_BATCH
	for order in orders:
		order.waitress_id = waitress.id
		waitress.waiting_order_ids.append(order.id)
	state.waitresses[waitress.id] = waitress
	var manager: WaitressManager = harness["waitresses"]
	manager._finish_pickup(waitress)
	check_eq(waitress.carrying.size(), 4, "delivery capacity is independent from pickup capacity")

	config.set_value("pickup_capacity", 5)
	config.set_value("delivery_capacity", 2)
	layout.reset_occupancy()
	var harness_two := make_service_harness(config, layout)
	var state_two: SimulationState = harness_two["state"]
	var group_two := make_group(config, state_two, layout, "medium", 2)
	group_two.state = GuestGroup.State.SEATED
	group_two.seat_object_id = table.id
	group_two.seat_kind = "table"
	state_two.groups[group_two.id] = group_two
	table.add_group(group_two.id, group_two.size)
	var waitress_two := Waitress.new()
	waitress_two.id = 1
	waitress_two.state = Waitress.State.PICKUP_BATCH
	for _i in 4:
		var order := make_order(state_two, group_two, table.id, Order.State.READY, 10.0)
		order.waitress_id = waitress_two.id
		waitress_two.waiting_order_ids.append(order.id)
	state_two.waitresses[waitress_two.id] = waitress_two
	var manager_two: WaitressManager = harness_two["waitresses"]
	manager_two._finish_pickup(waitress_two)
	check_eq(waitress_two.carrying.size(), 2, "changing pickup capacity does not change delivery capacity")

	# Pickup capacity controls how many table orders are collected per trip.
	layout.reset_occupancy()
	var pickup_harness := make_service_harness(config, layout)
	var pickup_state: SimulationState = pickup_harness["state"]
	var pickup_table_a: VenueObject = layout.find_object(table.id)
	var pickup_table_b: VenueObject = layout.objects_of_type(VenueObject.Type.TABLE)[1]
	var group_a := make_group(config, pickup_state, layout, "medium", 2)
	group_a.state = GuestGroup.State.SEATED
	group_a.seat_object_id = pickup_table_a.id
	group_a.seat_kind = "table"
	pickup_state.groups[group_a.id] = group_a
	pickup_table_a.add_group(group_a.id, group_a.size)
	var group_b := make_group(config, pickup_state, layout, "medium", 2)
	group_b.state = GuestGroup.State.SEATED
	group_b.seat_object_id = pickup_table_b.id
	group_b.seat_kind = "table"
	pickup_state.groups[group_b.id] = group_b
	pickup_table_b.add_group(group_b.id, group_b.size)
	var order_a := make_order(pickup_state, group_a, pickup_table_a.id, Order.State.REQUESTED, 10.0)
	order_a.waitress_id = 1
	var order_b := make_order(pickup_state, group_b, pickup_table_b.id, Order.State.REQUESTED, 10.0)
	var pickup_waitress := Waitress.new()
	pickup_waitress.id = 1
	pickup_waitress.state = Waitress.State.TAKE_ORDER
	pickup_waitress.target_order_id = order_a.id
	pickup_waitress.target_object_id = pickup_table_a.id
	pickup_waitress.position = Vector2(pickup_table_a.access_points[0]) + Vector2(0.5, 0.5)
	pickup_state.waitresses[pickup_waitress.id] = pickup_waitress
	config.set_value("pickup_capacity", 3)
	config.set_value("delivery_capacity", 1)
	var pickup_manager: WaitressManager = pickup_harness["waitresses"]
	pickup_manager._finish_taking_order(pickup_waitress)
	check_eq(pickup_waitress.state, Waitress.State.WALK_TO_TABLE,
		"pickup capacity sends the waitress to the next table order")
	check_eq(pickup_waitress.target_order_id, order_b.id,
		"the next table order is targeted for collection")
	pickup_manager._finish_taking_order(pickup_waitress)
	check_eq(pickup_waitress.collecting_orders.size(), 2, "two table orders are collected")
	check_eq(pickup_waitress.state, Waitress.State.WALK_TO_BAR,
		"a full pickup batch sends the waitress to the bar")

	config.set_value("pickup_capacity", 1)
	layout.reset_occupancy()
	var bar_harness := make_service_harness(config, layout)
	var bar_state: SimulationState = bar_harness["state"]
	var bar_table: VenueObject = layout.objects_of_type(VenueObject.Type.TABLE)[0]
	var bar_group := make_group(config, bar_state, layout, "medium", 2)
	bar_group.state = GuestGroup.State.SEATED
	bar_group.seat_object_id = bar_table.id
	bar_group.seat_kind = "table"
	bar_state.groups[bar_group.id] = bar_group
	bar_table.add_group(bar_group.id, bar_group.size)
	var bar_order := make_order(bar_state, bar_group, bar_table.id, Order.State.REQUESTED, 10.0)
	bar_order.waitress_id = 1
	var bar_waitress := Waitress.new()
	bar_waitress.id = 1
	bar_waitress.state = Waitress.State.TAKE_ORDER
	bar_waitress.target_order_id = bar_order.id
	bar_waitress.target_object_id = bar_table.id
	bar_waitress.position = Vector2(bar_table.access_points[0]) + Vector2(0.5, 0.5)
	bar_state.waitresses[bar_waitress.id] = bar_waitress
	var bar_manager: WaitressManager = bar_harness["waitresses"]
	bar_manager._finish_taking_order(bar_waitress)
	check_eq(bar_waitress.state, Waitress.State.WALK_TO_BAR,
		"full pickup capacity sends the waitress to the bar")
	check_eq(bar_waitress.collecting_orders.size(), 1, "pickup capacity bounds the collecting batch")


# --- 15. Multiple bartenders -------------------------------------------------

func test_multiple_bartenders() -> void:
	var config := make_config(50.0)
	config.set_value("base_preparation_time_sec", 10.0)
	config.set_value("preparation_time_randomness_pct", 0.0)
	config.set_value("bartender_count", 1)
	config.set_value("parallel_slots_per_bartender", 1)
	config.set_value("bar_speed_level", 0)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	var harness := make_service_harness(config, layout)
	var state: SimulationState = harness["state"]
	var bar: BarManager = harness["bar"]
	var group := make_group(config, state, layout, "medium", 1)
	group.state = GuestGroup.State.SEATED
	group.seat_object_id = layout.get_bar().id
	group.seat_kind = "bar"
	state.groups[group.id] = group
	for _i in 4:
		var order := make_order(state, group, layout.get_bar().id, Order.State.QUEUED, 10.0)
		bar.enqueue(order)
	check_eq(bar.total_slots(), 1, "one bartender with one slot gives one preparation slot")
	bar.tick(0.1)
	check_eq(bar.active_slots.size(), 1, "one order starts preparing")
	check_eq(bar.queue.size(), 3, "remaining orders wait in the queue")

	config.set_value("bartender_count", 4)
	bar.tick(0.1)
	check_eq(bar.total_slots(), 4, "more bartenders create more preparation slots")
	check_eq(bar.active_slots.size(), 4, "all four slots become active")
	check_eq(bar.queue.size(), 0, "parallel bartenders drain the queue")

	var first_prep := 0.0
	for slot_order_id in bar.active_slots:
		var order: Order = state.orders[slot_order_id]
		first_prep = maxf(first_prep, order.prep_time)
	check_approx(first_prep, 10.0, 0.001, "preparation uses the base time")

	config.set_value("bar_speed_level", 10)
	config.set_value("bar_speed_per_level_pct", 5.0)
	var speed_harness := make_service_harness(config, layout)
	var speed_state: SimulationState = speed_harness["state"]
	var speed_group := make_group(config, speed_state, layout, "medium", 1)
	speed_group.state = GuestGroup.State.SEATED
	speed_group.seat_object_id = layout.get_bar().id
	speed_group.seat_kind = "bar"
	speed_state.groups[speed_group.id] = speed_group
	var speed_order := make_order(speed_state, speed_group, layout.get_bar().id, Order.State.QUEUED, 10.0)
	var speed_bar: BarManager = speed_harness["bar"]
	speed_bar.enqueue(speed_order)
	speed_bar.tick(0.1)
	check_approx(speed_order.prep_time, 5.0, 0.001, "bar speed level shortens preparation time")

	config.set_value("parallel_slots_per_bartender", 2)
	check_eq(bar.total_slots(), 8, "parallel slots per bartender multiply the total")


# --- 16. Pathfinding and blocked paths ---------------------------------------

func test_pathfinding_and_blocked() -> void:
	var config := make_config()
	config.set_value("obstacle_clearance_cells", 0)
	var layout := LayoutManager.new(config)
	var direct_path := layout.pathfinding.find_path(Vector2i(2, 2), Vector2i(12, 2))
	check(not direct_path.is_empty(), "direct path is found on an empty grid")
	var base_length := direct_path.size()
	for y in 16:
		layout.add_object(VenueObject.Type.TABLE, Vector2i(6, y), Vector2i(1, 1))
	var detour_path := layout.pathfinding.find_path(Vector2i(2, 2), Vector2i(12, 2))
	check(not detour_path.is_empty(), "a detour around the obstacle wall exists")
	check_gt(detour_path.size(), base_length, "obstacles lengthen the route")

	for x in range(11, 14):
		for y in range(1, 4):
			if Vector2i(x, y) != Vector2i(12, 2):
				layout.add_object(VenueObject.Type.TABLE, Vector2i(x, y), Vector2i(1, 1))
	var blocked_path := layout.pathfinding.find_path(Vector2i(2, 2), Vector2i(12, 2))
	check(blocked_path.is_empty(), "a sealed target is unreachable")

	var entrance_config := make_config()
	entrance_config.set_value("obstacle_clearance_cells", 0)
	var sealed_layout := LayoutManager.new(entrance_config)
	var entrance := sealed_layout.entrance
	for x in range(entrance.x - 1, entrance.x + 2):
		for y in range(entrance.y - 1, entrance.y + 1):
			if Vector2i(x, y) != entrance:
				sealed_layout.add_object(VenueObject.Type.TABLE, Vector2i(x, y), Vector2i(1, 1))
	var sealed_sim := SimulationController.new(entrance_config, sealed_layout)
	var group := make_group(entrance_config, sealed_sim.state, sealed_layout, "poor", 1, Vector2(5, 5))
	group.state = GuestGroup.State.LEAVING
	group.happy_departure = false
	sealed_sim.state.groups[group.id] = group
	sealed_sim.guest_behavior._tick_leaving(group, 0.1)
	check_eq(group.state, GuestGroup.State.DEPARTED, "a guest with no exit path is removed")
	check(not sealed_sim.state.groups.has(group.id), "blocked guest is removed from the state")
	check_gt(sealed_sim.state.counter(Metrics.BLOCKED_PATHS), 0.0,
		"unreachable exit is counted as a blocked path")


# --- 17. Popularity feedback ------------------------------------------------

func test_popularity_feedback() -> void:
	var config := make_config()
	var state := SimulationState.new()
	state.popularity = 50.0
	var popularity := PopularityManager.new(config, state, DecisionLogger.new(config))
	var group := make_group(config, state, LayoutManager.new(config), "poor", 1, Vector2(5, 5))
	popularity.record_unhappy_departure(group)
	check_lt(state.popularity, 50.0, "unhappy departure lowers popularity")
	check_gt(state.popularity_last_delta, -0.5, "popularity loss is small")
	check_eq(state.popularity_last_reason, "unhappy guest", "popularity loss reason is recorded")
	check_eq(state.markers.size(), 1, "unhappy feedback marker is added")
	check_eq(str(state.markers[0]["text"]), "-", "unhappy marker is a minus")
	check_gt(state.counter(Metrics.POPULARITY_LOSSES), 0.0, "popularity losses are counted")

	popularity.record_happy_departure(group)
	check_gt(state.popularity, 49.9, "happy departure raises popularity")
	check_eq(state.popularity_last_reason, "happy guest", "popularity gain reason is recorded")
	check_eq(str(state.markers[1]["text"]), "+", "happy marker is a plus")
	check_gt(state.counter(Metrics.POPULARITY_GAINS), 0.0, "popularity gains are counted")

	state.popularity = 0.0
	popularity.record_unhappy_departure(group)
	check_approx(state.popularity, 0.0, 0.0001, "popularity never drops below zero")
	state.popularity = 100.0
	popularity.record_happy_departure(group)
	check_approx(state.popularity, 100.0, 0.0001, "popularity never rises above one hundred")


func _scripted_run(seed: int, ticks: int) -> Dictionary:
	var config := make_config(80.0)
	config.set_value("random_seed", seed)
	config.set_value("base_arrival_attempt_rate", 5.0)
	config.set_value("base_visit_probability_pct", 90.0)
	config.set_value("arrival_randomness_pct", 10.0)
	var layout := LayoutManager.new(config)
	layout.with_demo_layout()
	var sim := SimulationController.new(config, layout)
	sim.start()
	step_simulation(sim, ticks)
	return {
		"time": sim.state.sim_time,
		"money": sim.state.money,
		"revenue": sim.state.total_revenue,
		"popularity": sim.state.popularity,
		"groups": sim.state.active_groups().size(),
		"orders": sim.state.orders.size(),
		"counters": str(sim.state.counters),
		"sim": sim,
	}


# --- 18. Repeatability ------------------------------------------------------

func test_repeatability() -> void:
	var run_a := _scripted_run(12345, 1600)
	var run_b := _scripted_run(12345, 1600)
	check_approx(float(run_a["time"]), float(run_b["time"]), 0.0001, "same seed produces the same simulation time")
	check_approx(float(run_a["money"]), float(run_b["money"]), 0.0001, "same seed produces the same money")
	check_approx(float(run_a["revenue"]), float(run_b["revenue"]), 0.0001, "same seed produces the same revenue")
	check_approx(float(run_a["popularity"]), float(run_b["popularity"]), 0.0001, "same seed produces the same popularity")
	check_eq(int(run_a["groups"]), int(run_b["groups"]), "same seed produces the same guest count")
	check_eq(int(run_a["orders"]), int(run_b["orders"]), "same seed produces the same order count")
	check_eq(str(run_a["counters"]), str(run_b["counters"]), "same seed produces identical counters")

	var sim: SimulationController = run_a["sim"]
	var first_counters := str(sim.state.counters)
	var first_money := sim.state.money
	sim.reset()
	sim.start()
	step_simulation(sim, 1600)
	check_eq(str(sim.state.counters), first_counters, "reset + same seed reproduces the counters")
	check_approx(sim.state.money, first_money, 0.0001, "reset + same seed reproduces the money")

	var run_c := _scripted_run(12346, 1600)
	check(str(run_c["counters"]) != str(run_a["counters"]) or
		absf(float(run_c["money"]) - float(run_a["money"])) > 0.0001,
		"a different seed changes the simulation outcome")


# --- 19. Live tuning --------------------------------------------------------

func test_live_tuning() -> void:
	var config := make_config(50.0)
	var layout := LayoutManager.new(config)
	layout.with_demo_layout()
	var sim := SimulationController.new(config, layout)
	var arrival := sim.arrival_manager
	var chance_before := arrival.compute_visit_chance(50.0)
	config.set_value("base_visit_probability_pct", 95.0)
	var chance_after := arrival.compute_visit_chance(50.0)
	check_gt(chance_after, chance_before, "visit probability slider applies without restart")
	check_approx(sim.state.sim_time, 0.0, 0.0001, "live config changes do not reset the simulation")

	config.set_value("sim_tick", 0.5)
	check_approx(sim.clock.tick_seconds, 0.5, 0.0001, "tick size applies live")
	config.set_value("sim_speed", 4.0)
	check_approx(sim.clock.speed, 4.0, 0.0001, "speed multiplier applies live")
	config.set_value("base_preparation_time_sec", 6.0)
	config.set_value("preparation_time_randomness_pct", 0.0)
	config.set_value("bar_speed_level", 0)
	var group := make_group(config, sim.state, layout, "medium", 1)
	group.state = GuestGroup.State.SEATED
	var bar := layout.get_bar()
	group.seat_object_id = bar.id
	group.seat_kind = "bar"
	sim.state.groups[group.id] = group
	var order := make_order(sim.state, group, bar.id, Order.State.QUEUED, 10.0)
	sim.bar_manager.enqueue(order)
	sim.bar_manager.tick(0.1)
	check_approx(order.prep_time, 6.0, 0.001, "preparation time slider affects the next order")
	check_eq(order.state, Order.State.PREPARING, "order enters preparation with live values")

	config.set_value("popularity", 33.0)
	check_approx(sim.state.popularity, 33.0, 0.0001, "developer popularity override applies immediately")
	check_approx(sim.state.sim_time, 0.0, 0.0001, "popularity override does not reset the clock")


# --- 20. Config profiles ----------------------------------------------------

func test_config_profiles() -> void:
	var profile_name := "automated_test_profile"
	var profile_path := "user://developer_profiles/%s.json" % profile_name
	var export_path := "user://exports/%s.json" % profile_name
	var broken_path := "user://developer_profiles/automated_broken.json"
	_remove_if_exists(profile_path)
	_remove_if_exists(export_path)
	_remove_if_exists(broken_path)
	var default_before := FileAccess.get_file_as_string(DEFAULT_CONFIG)

	var config := make_config()
	config.set_value("popularity", 77.0)
	config.set_segment_value("poor", "budget_mean", 33.0)
	var layout := LayoutManager.new(config)
	layout.add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	layout.add_object(VenueObject.Type.TABLE, Vector2i(10, 5))
	config.set_layout_snapshot(layout.to_dict())
	var save_result := config.save_profile(profile_name)
	check(bool(save_result.get("ok", false)), "profile saves to user://")
	check(FileAccess.file_exists(profile_path), "profile file exists after save")
	check_eq(FileAccess.get_file_as_string(DEFAULT_CONFIG), default_before,
		"saving a profile does not modify the default config file")

	config.set_value("popularity", 10.0)
	config.set_segment_value("poor", "budget_mean", 10.0)
	config.set_layout_snapshot({})
	var load_result := config.load_profile(profile_name)
	check(bool(load_result.get("ok", false)), "profile loads back")
	check_approx(config.get_float("popularity"), 77.0, 0.0001, "profile restores parameters")
	check_approx(float(config.get_segment_by_id("poor")["budget_mean"]), 33.0, 0.0001,
		"profile restores segment values")
	var restored_layout: Dictionary = config.get_layout_snapshot()
	check(not restored_layout.is_empty(), "profile restores the layout snapshot")
	var loaded_layout := LayoutManager.new(config)
	loaded_layout.from_dict(restored_layout)
	check_eq(loaded_layout.objects.size(), 2, "restored layout contains both objects")

	var export_result := config.export_profile_to(export_path)
	check(bool(export_result.get("ok", false)), "profile exports to a file")
	config.set_value("popularity", 5.0)
	var import_result := config.import_profile_from(export_path)
	check(bool(import_result.get("ok", false)), "exported profile imports back")
	check_approx(config.get_float("popularity"), 77.0, 0.0001, "import restores parameters")

	check(config.set_value("popularity", 500.0), "out-of-range value is accepted and clamped")
	check_approx(config.get_float("popularity"), 100.0, 0.0001, "out-of-range value is clamped to the schema maximum")
	check(not config.set_value("not_a_real_parameter", 1.0), "unknown parameter is rejected")
	check(not config.set_value("popularity", "high"), "wrong value type is rejected")
	var before_invalid := config.get_float("popularity")
	check_approx(before_invalid, 100.0, 0.0001, "invalid value leaves the previous value intact")

	var broken_file := FileAccess.open(broken_path, FileAccess.WRITE)
	broken_file.store_string("{not valid json")
	broken_file.close()
	var broken_result := config.load_profile("automated_broken")
	check(not bool(broken_result.get("ok", true)), "invalid profile JSON fails cleanly")

	var invalid_value_path := "user://developer_profiles/automated_invalid_value.json"
	var invalid_file := FileAccess.open(invalid_value_path, FileAccess.WRITE)
	invalid_file.store_string(JSON.stringify({
		"version": 1,
		"parameters": {"popularity": "not a number", "sim_tick": 0.25},
		"segments": config.get_segments(),
	}))
	invalid_file.close()
	var invalid_result := config.load_profile("automated_invalid_value")
	check(bool(invalid_result.get("ok", false)), "profile with one invalid value still loads")
	check(not (invalid_result.get("warnings", []) as Array).is_empty(),
		"invalid profile values produce warnings")
	check_approx(config.get_float("popularity"), 10.0, 0.0001,
		"invalid profile value falls back to the schema default")

	check(not bool(config.load_profile("definitely_missing_profile").get("ok", true)),
		"loading a missing profile fails cleanly")
	check_eq(FileAccess.get_file_as_string(DEFAULT_CONFIG), default_before,
		"profile load/import never rewrites the default config file")

	_remove_if_exists(profile_path)
	_remove_if_exists(export_path)
	_remove_if_exists(broken_path)
	_remove_if_exists(invalid_value_path)


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
