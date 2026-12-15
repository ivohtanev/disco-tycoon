extends SceneTree

## Balance probe: runs the game progression headless with a greedy upgrade
## strategy and prints cash / revenue milestones. Developer tool, not a test.
##   godot --headless --path . --script res://tests/balance_probe.gd

const PRIORITY: Array[String] = [
	"table",
	"service_pickup",
	"bar_bartenders",
	"bar_speed",
	"service_pickup",
	"service_delivery",
	"bar_capacity",
	"menu_alcohol",
	"service_waitress",
	"dj",
	"menu_food",
	"menu_cocktails",
	"table_capacity",
	"service_experience",
	"service_speed",
	"vip",
	"dj_experience",
	"dj_sound",
	"dj_equipment",
	"dj_library",
	"dj_rotation",
	"vip_capacity",
	"promo_ads",
	"promo_capacity",
	"promo_hype",
]

const MINUTES := 60


func _initialize() -> void:
	var config := ConfigManager.new()
	var layout := LayoutManager.new(config)
	layout.remove_all()
	layout.set_entrance(layout.default_entrance_cell())
	layout.add_object(VenueObject.Type.BAR, layout.centered_bar_cell())
	var sim := SimulationController.new(config, layout)
	var progression := GameProgression.new(config, layout, sim.state, sim.logger)
	progression.start_new_game()
	sim.reset()
	sim.start()

	var ticks_per_minute := int(60.0 / sim.clock.tick_seconds)
	var purchased: Array[String] = []
	for minute in MINUTES:
		for i in ticks_per_minute:
			sim.clock.step_once()
		var bought := _buy_next(progression, purchased)
		while not bought.is_empty():
			purchased.append(str(bought["upgrade"]))
			bought = _buy_next(progression, purchased)
		if (minute + 1) % 5 == 0:
			print("t=%2d min  cash=%8.2f  revenue=%8.2f  pop=%5.1f  guests=%2d  purchases=%d" % [
				minute + 1, sim.state.money, sim.state.total_revenue, sim.state.popularity,
				sim.state.active_persons(), purchased.size()])
	print("final purchases: ", ", ".join(purchased))
	quit(0)


func _buy_next(progression: GameProgression, purchased: Array[String]) -> Dictionary:
	# Buy the highest priority affordable upgrade, at most twice per id before
	# moving on, so the probe does not dump everything into one line.
	for upgrade_id in PRIORITY:
		var count := purchased.count(upgrade_id)
		if count >= 2 and upgrade_id != "table":
			continue
		var info := progression.get_upgrade_info(upgrade_id)
		if info.is_empty() or not bool(info["can_buy"]):
			continue
		var result := progression.buy(upgrade_id)
		if bool(result.get("ok", false)):
			return result
	return {}
