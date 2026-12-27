extends SceneTree

## Acceptance tests for the player-facing game layer: upgrade catalog,
## unlock rules, pricing, effects and furniture placement. Run with:
##   godot --headless --path . --script res://tests/run_game_tests.gd

var _test_failures: int = 0
var _total_failures: int = 0
var _test_checks: int = 0
var _current_test: String = ""
var _failed_tests: Array[String] = []


func _initialize() -> void:
	var tests: Array[String] = [
		"test_catalog_integrity",
		"test_new_game_base_state",
		"test_start_requires_bar",
		"test_table_unlocks_payments",
		"test_bar_upgrades",
		"test_menu_upgrades",
		"test_dj_lock_and_unlock",
		"test_vip_lock_and_capacity",
		"test_furniture_caps",
		"test_insufficient_funds",
		"test_upgrade_cost_growth",
		"test_promo_upgrades",
		"test_disco_lights_upgrade",
		"test_every_upgrade_purchasable",
	]
	print("Running %d game test groups." % tests.size())
	for test_name in tests:
		_run_test(test_name)
	print("")
	if _failed_tests.is_empty():
		print("ALL GAME TESTS PASSED  (%d checks)" % _test_checks)
		quit(0)
	else:
		print("FAILED GAME TESTS (%d): %s" % [_failed_tests.size(), ", ".join(_failed_tests)])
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


func check_approx(actual: float, expected: float, tolerance: float, message: String) -> void:
	check(absf(actual - expected) <= tolerance, "%s (expected %.4f, got %.4f)" % [message, expected, actual])


func check_gt(actual: float, minimum: float, message: String) -> void:
	check(actual > minimum, "%s (expected > %s, got %s)" % [message, str(minimum), str(actual)])


# --- World helpers -----------------------------------------------------------

func make_world(money: float = 0.0) -> Dictionary:
	var config := ConfigManager.new()
	var layout := LayoutManager.new(config)
	var sim := SimulationController.new(config, layout)
	var progression := GameProgression.new(config, layout, sim.state, sim.logger)
	progression.start_new_game()
	sim.reset()
	sim.state.money = money
	return {"config": config, "layout": layout, "sim": sim, "progression": progression}


func with_bar(world: Dictionary) -> void:
	var layout: LayoutManager = world["layout"]
	var sim: SimulationController = world["sim"]
	var money := sim.state.money
	layout.add_object(VenueObject.Type.BAR, layout.centered_bar_cell())
	sim.reset()
	(world["progression"] as GameProgression).start_new_game()
	sim.state.money = money


# --- 1. Catalog integrity ----------------------------------------------------

func test_catalog_integrity() -> void:
	for category_id in UpgradeCatalog.CATEGORY_ORDER:
		check(UpgradeCatalog.CATEGORIES.has(category_id), "category '%s' is defined" % category_id)
		var upgrades := UpgradeCatalog.get_category_upgrades(category_id)
		check(not upgrades.is_empty(), "category '%s' has upgrades" % category_id)
	for upgrade_id in UpgradeCatalog.UPGRADES:
		var definition: Dictionary = UpgradeCatalog.UPGRADES[upgrade_id]
		check(UpgradeCatalog.CATEGORIES.has(str(definition["category"])),
			"'%s' belongs to a known category" % upgrade_id)
		check(not str(definition["name"]).is_empty(), "'%s' has a name" % upgrade_id)
		check(not str(definition["description"]).is_empty(), "'%s' has a description" % upgrade_id)
		check(int(definition["max_level"]) >= 0, "'%s' has a non-negative max level" % upgrade_id)
		if not UpgradeCatalog.is_furniture(upgrade_id):
			check(int(definition["max_level"]) >= 1, "'%s' is buyable" % upgrade_id)
			check(float(definition["base_cost"]) > 0.0, "'%s' has a positive base cost" % upgrade_id)
			check(float(definition["cost_growth"]) >= 1.0, "'%s' never gets cheaper" % upgrade_id)
	check_eq(UpgradeCatalog.get_category_upgrades("bar").size(), 1, "the bar category has one upgrade")
	check(UpgradeCatalog.has_upgrade("dj_sound"), "the DJ upgrade line exists")
	check(not UpgradeCatalog.has_upgrade("nope"), "unknown upgrades are rejected")


# --- 2. New game baseline ----------------------------------------------------

func test_new_game_base_state() -> void:
	var world := make_world()
	var config: ConfigManager = world["config"]
	var sim: SimulationController = world["sim"]
	var progression: GameProgression = world["progression"]
	check(not config.get_bool("dj_purchased"), "a new game has no DJ")
	check_approx(config.get_float("payment_interval_sec"), 5.0, 0.0001, "payments start every five seconds")
	check_approx(config.get_float("payment_value_multiplier"), 1.0, 0.0001, "payments start at face value")
	check_eq(config.get_int("table_capacity"), 3, "game tables start with three seats")
	check_approx(sim.state.money, 0.0, 0.0001, "a new game starts with no cash")
	check(progression.levels.is_empty(), "no upgrades are owned at the start")
	check_eq(config.get_int("max_ordinary_tables"), 6, "the game allows six ordinary tables")


# --- 3. Start gate -----------------------------------------------------------

func test_start_requires_bar() -> void:
	var world := make_world()
	var sim: SimulationController = world["sim"]
	var result := sim.start()
	check(not bool(result.get("ok", true)), "the simulation cannot start without a bar")
	var layout: LayoutManager = world["layout"]
	layout.add_object(VenueObject.Type.BAR, layout.centered_bar_cell())
	sim.reset()
	result = sim.start()
	check(bool(result.get("ok", false)), "the simulation starts once the bar exists")


# --- 4. First table unlocks service ------------------------------------------

func test_table_unlocks_payments() -> void:
	var world := make_world(1000.0)
	with_bar(world)
	var sim: SimulationController = world["sim"]
	var progression: GameProgression = world["progression"]
	var layout: LayoutManager = world["layout"]
	check(not progression.is_unlocked("service_interval"), "payments are locked before the first table")
	sim.state.money = 1000.0
	var result := progression.buy("table")
	check(bool(result.get("ok", false)), "the first table can be bought")
	check_eq(layout.objects_of_type(VenueObject.Type.TABLE).size(), 1, "the table is placed")
	check(progression.is_unlocked("service_interval"), "the table unlocks payment upgrades")
	var second := progression.buy("table")
	check(bool(second.get("ok", false)), "a second table can be bought")
	check_eq(layout.objects_of_type(VenueObject.Type.TABLE).size(), 2, "the second table is placed")


# --- 5. Bar upgrades --------------------------------------------------------

func test_bar_upgrades() -> void:
	var world := make_world(10000.0)
	with_bar(world)
	var config: ConfigManager = world["config"]
	var sim: SimulationController = world["sim"]
	var progression: GameProgression = world["progression"]
	var first_cost := float(progression.get_upgrade_info("bar_capacity")["cost"])
	var money_before := sim.state.money
	var result := progression.buy("bar_capacity")
	check(bool(result.get("ok", false)), "the bar capacity upgrade can be bought")
	check_eq(config.get_int("bar_standing_capacity"), 14, "the bar space upgrade adds standing room")
	check_approx(sim.state.money, money_before - first_cost, 0.0001, "the bar upgrade price is deducted")
	check_gt(float(progression.get_upgrade_info("bar_capacity")["cost"]), first_cost,
		"the next bar level costs more")


# --- 6. Menu upgrades -------------------------------------------------------

func test_menu_upgrades() -> void:
	var world := make_world(10000.0)
	with_bar(world)
	var config: ConfigManager = world["config"]
	var progression: GameProgression = world["progression"]
	progression.buy("menu_alcohol")
	check_approx(config.get_float("payment_value_multiplier"), 1.05, 0.0001, "alcohol raises payment value")
	progression.buy("menu_food")
	check_eq(config.get_int("menu_level"), 1, "food raises the menu level")
	progression.buy("menu_cocktails")
	check_approx(config.get_float("payment_randomness_pct"), 22.0, 0.0001,
		"cocktails reduce payment randomness")


# --- 7. DJ lock and unlock ---------------------------------------------------

func test_dj_lock_and_unlock() -> void:
	var world := make_world(20000.0)
	with_bar(world)
	var config: ConfigManager = world["config"]
	var progression: GameProgression = world["progression"]
	check(not progression.is_unlocked("dj_sound"), "DJ upgrades start locked")
	var locked := progression.buy("dj_sound")
	check(not bool(locked.get("ok", true)), "a locked DJ upgrade cannot be bought")
	check_eq(config.get_int("sound_system_level"), 0, "a refused DJ upgrade changes nothing")
	var booth := progression.buy("dj")
	check(bool(booth.get("ok", false)), "the DJ booth can be bought")
	check(config.get_bool("dj_purchased"), "the DJ booth enables the DJ system")
	check(progression.is_unlocked("dj_sound"), "the DJ booth unlocks DJ upgrades")
	var sound := progression.buy("dj_sound")
	check(bool(sound.get("ok", false)), "the sound system can be bought")
	check_eq(config.get_int("sound_system_level"), 1, "the sound level reaches the config")
	progression.buy("dj_library")
	check_eq(config.get_int("available_soundtrack_count"), 2, "the library adds one soundtrack")
	progression.buy("dj_rotation")
	check_approx(config.get_float("track_rotation_interval_min"), 8.5, 0.0001,
		"the rotation upgrade shortens the interval")


# --- 8. VIP lock and capacity ------------------------------------------------

func test_vip_lock_and_capacity() -> void:
	var world := make_world(20000.0)
	with_bar(world)
	var config: ConfigManager = world["config"]
	var progression: GameProgression = world["progression"]
	check(not progression.is_unlocked("vip_capacity"), "VIP seating starts locked")
	var booth := progression.buy("vip")
	check(bool(booth.get("ok", false)), "a VIP booth can be bought")
	check(progression.is_unlocked("vip_capacity"), "the VIP booth unlocks VIP seating")
	progression.buy("vip_capacity")
	check_eq(config.get_int("vip_capacity"), 8, "VIP seating adds two seats per level")


# --- 9. Furniture caps ------------------------------------------------------

func test_furniture_caps() -> void:
	var world := make_world(1000000.0)
	with_bar(world)
	var config: ConfigManager = world["config"]
	var layout: LayoutManager = world["layout"]
	var progression: GameProgression = world["progression"]
	var max_tables := config.get_int("max_ordinary_tables")
	var bought := 0
	for i in 20:
		if bool(progression.buy("table").get("ok", false)):
			bought += 1
	check_eq(bought, max_tables, "the table purchase cap is respected")
	check_eq(layout.objects_of_type(VenueObject.Type.TABLE).size(), max_tables,
		"all bought tables are placed")
	check(bool(progression.get_upgrade_info("table")["maxed"]), "the table line reports maxed")
	check(not bool(progression.buy("table").get("ok", true)), "no table beyond the cap")
	var dj := progression.buy("dj")
	check(bool(dj.get("ok", false)), "the DJ booth can be bought once")
	check(not bool(progression.buy("dj").get("ok", true)), "the DJ booth cannot be bought twice")


# --- 10. Insufficient funds --------------------------------------------------

func test_insufficient_funds() -> void:
	var world := make_world(0.0)
	with_bar(world)
	var sim: SimulationController = world["sim"]
	var progression: GameProgression = world["progression"]
	sim.state.money = 0.0
	var result := progression.buy("bar_capacity")
	check(not bool(result.get("ok", true)), "an upgrade cannot be bought without cash")
	check_eq(progression.get_level("bar_capacity"), 0, "a refused upgrade stays at level zero")
	check(not bool(progression.get_upgrade_info("bar_capacity")["can_buy"]), "the shop reports it as unbuyable")


# --- 11. Cost growth --------------------------------------------------------

func test_upgrade_cost_growth() -> void:
	var world := make_world(100000.0)
	with_bar(world)
	var progression: GameProgression = world["progression"]
	var previous := float(progression.get_upgrade_info("bar_capacity")["cost"])
	check_gt(previous, 0.0, "the first level costs something")
	for i in 3:
		progression.buy("bar_capacity")
		var current := float(progression.get_upgrade_info("bar_capacity")["cost"])
		check_gt(current, previous, "each level costs more than the previous one")
		previous = current


# --- 12. Promo upgrades -----------------------------------------------------

func test_promo_upgrades() -> void:
	var world := make_world(10000.0)
	with_bar(world)
	var config: ConfigManager = world["config"]
	var progression: GameProgression = world["progression"]
	progression.buy("promo_ads")
	check_approx(config.get_float("base_visit_probability_pct"), 88.0, 0.0001,
		"flyers raise the visit probability")
	progression.buy("promo_capacity")
	check_eq(config.get_int("max_active_persons"), 40, "floor expansion raises guest capacity")
	progression.buy("promo_hype")
	check_approx(config.get_float("special_guest_chance_pct"), 2.0, 0.0001,
		"influencers raise the special guest chance")


# --- 13. Disco lights upgrade ------------------------------------------------

func test_disco_lights_upgrade() -> void:
	var world := make_world(100000.0)
	with_bar(world)
	var config: ConfigManager = world["config"]
	var progression: GameProgression = world["progression"]
	check(UpgradeCatalog.CATEGORIES.has("lights"), "the lights category exists")
	check(UpgradeCatalog.has_upgrade("disco_lights"), "the disco lights upgrade exists")
	check_eq(config.get_int("disco_lights_level"), 0, "a new game starts without disco lights")
	var info := progression.get_upgrade_info("disco_lights")
	check_eq(str(info.get("category", "")), "lights", "disco lights live in the lights category")
	check_eq(int(info.get("max_level", 0)), 5, "disco lights have five upgrade levels")
	check(bool(info.get("unlocked", false)), "disco lights are unlocked from the start")
	for level in range(1, 6):
		var result := progression.buy("disco_lights")
		check(bool(result.get("ok", false)), "disco lights level %d can be bought" % level)
		check_eq(progression.get_level("disco_lights"), level,
			"disco lights upgrade reaches level %d" % level)
		check_eq(config.get_int("disco_lights_level"), level,
			"the config spawns %d disco lights" % level)
	check(bool(progression.get_upgrade_info("disco_lights")["maxed"]),
		"disco lights report maxed at level five")
	var extra := progression.buy("disco_lights")
	check(not bool(extra.get("ok", true)), "a sixth light cannot be bought")
	check_eq(config.get_int("disco_lights_level"), 5, "the light count stays capped at five")


# --- 14. Every upgrade can be bought ----------------------------------------

func test_every_upgrade_purchasable() -> void:
	var world := make_world(10000000.0)
	with_bar(world)
	var progression: GameProgression = world["progression"]
	# Buy furniture first so all dependent lines unlock.
	progression.buy("table")
	progression.buy("vip")
	progression.buy("dj")
	for upgrade_id in UpgradeCatalog.UPGRADES:
		var info := progression.get_upgrade_info(str(upgrade_id))
		check(bool(info["unlocked"]), "'%s' is unlocked in the full build" % upgrade_id)
		if bool(info["unlocked"]) and not bool(info["maxed"]):
			var result := progression.buy(str(upgrade_id))
			check(bool(result.get("ok", false)), "'%s' can be bought" % upgrade_id)
