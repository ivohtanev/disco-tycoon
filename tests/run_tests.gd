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
		"test_payment_signal",
		"test_progression_upgrades",
		"test_dj_unlock",
		"test_special_guest",
		"test_popularity_isolation",
		"test_budgets",
		"test_shared_table",
		"test_seat_selection_randomness",
		"test_vip_refusal",
		"test_patience_ranges",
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
	check(not layout.has_ordinary_table(), "bar-only layout has no ordinary table")

	var result := sim.start()
	check(bool(result.get("ok", false)), "simulation starts with a bar")
	step_simulation(sim, 2400)
	check_gt(sim.state.counter(Metrics.ARRIVALS), 0.0, "guests arrive at the bar-only venue")
	check_gt(sim.state.counter(Metrics.BAR_ASSIGNMENTS), 0.0, "guests stand at the bar")
	check_gt(sim.state.counter(Metrics.PAYMENTS_MADE), 0.0, "standing guests pay their tab")
	check_gt(sim.state.total_revenue, 0.0, "payments fill the venue budget")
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


# --- 1d. Independent per-person payments -------------------------------------

func test_payment_signal() -> void:
	var config := make_config()
	config.set_value("payment_interval_sec", 5.0)
	config.set_value("payment_randomness_pct", 0.0)
	var layout := LayoutManager.new(config)
	layout.with_starting_layout()
	var sim := SimulationController.new(config, layout)
	var group := make_group(config, sim.state, layout, "medium", 3)
	sim.state.groups[group.id] = group
	sim.seating_manager.assign_seat(group)
	check_eq(group.seat_kind, "bar", "the paying group stands at the bar")
	sim.guest_behavior._on_reached_seat(group)
	check(group.is_seated(), "the group is seated")
	check_eq(group.members.size(), 3, "every person pays separately")

	var payments: Array[Dictionary] = []
	sim.economy_manager.payment_made.connect(func(group_id: int, position: Vector2, amount: float) -> void:
		payments.append({"group": group_id, "position": position, "amount": amount})
	)
	for member in group.members:
		member.payment_timer = 5.0
	var money_before := sim.state.money
	sim.economy_manager.tick(4.9)
	check(payments.is_empty(), "no payment before the interval elapses")
	sim.economy_manager.tick(0.2)
	check_eq(payments.size(), 1, "one popup per group per tick")
	check_gt(float(payments[0]["amount"]), 0.0, "the group pays a positive amount")
	check_approx(sim.state.money, money_before + float(payments[0]["amount"]), 0.0001,
		"the payment reaches the venue budget")
	var paid_members := 0
	for member in group.members:
		if member.paid_total > 0.0:
			paid_members += 1
	check_eq(paid_members, 3, "every person paid something")
	config.set_value("payment_interval_sec", 2.0)
	check_approx(sim.economy_manager.payment_interval(), 2.0, 0.0001,
		"the payment interval follows the config, not a hardcoded five seconds")

	# Richer guests pay more per interval than poorer ones.
	group.state = GuestGroup.State.LEAVING
	var poor := make_group(config, sim.state, layout, "poor", 1)
	sim.state.groups[poor.id] = poor
	poor.ensure_members()
	poor.state = GuestGroup.State.SEATED
	poor.stay_remaining = 300.0
	poor.members[0].payment_timer = 0.0
	payments.clear()
	sim.economy_manager.tick(5.0)
	var poor_amount := float(payments[0]["amount"]) if not payments.is_empty() else 0.0
	poor.state = GuestGroup.State.LEAVING
	var rich := make_group(config, sim.state, layout, "wealthy", 1)
	sim.state.groups[rich.id] = rich
	rich.ensure_members()
	rich.state = GuestGroup.State.SEATED
	rich.stay_remaining = 300.0
	rich.members[0].payment_timer = 0.0
	payments.clear()
	sim.economy_manager.tick(5.0)
	var rich_amount := float(payments[0]["amount"]) if not payments.is_empty() else 0.0
	check_gt(rich_amount, poor_amount, "richer guests pay more per interval")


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
	check_approx(config.get_float("payment_interval_sec"), 5.0, 0.0001,
		"the new run starts with a five second payment interval")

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
	config.set_value("payment_interval_sec", 2.0)
	check_approx(sim.economy_manager.payment_interval(), 2.0, 0.0001, "payment interval applies live")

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
