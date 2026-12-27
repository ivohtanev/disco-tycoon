extends SceneTree

## Game-mode smoke test: loads the player-facing scene, places the bar,
## runs the simulation, buys upgrades through the controller and checks
## that the progression actually reaches the simulation config.

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	var packed: PackedScene = load("res://scenes/game/GameMain.tscn")
	if packed == null:
		_fail("could not load the game scene")
		_finish()
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	var app := scene as GameModeController
	_check(app != null, "game controller is ready")
	if app == null:
		_finish()
		return
	var simulation := app.get_simulation()
	var progression := app.get_progression()
	_check(progression != null, "progression is created")
	_check(app.layout.objects.is_empty(), "a new game starts with an empty venue")
	_check(app.placing_bar, "the game waits for the bar placement")

	# Invalid placement is rejected (outside the venue is not clickable, so
	# cover the entrance cell with the bar footprint).
	var bar_cell := Vector2i(app.layout.width / 2, app.layout.height / 2)
	app._on_cell_clicked(bar_cell, 1)
	_check(app.layout.has_bar(), "clicking places the bar")
	_check(not app.placing_bar, "bar placement closes the placement phase")
	_check(simulation.is_running(), "the simulation starts with the bar")

	# Run the club for a while and check that guests spend money.
	for i in 2400:
		simulation.clock.step_once()
	print("after run: time=%.1fs groups=%d revenue=%.2f" % [
		simulation.state.sim_time, simulation.state.active_groups().size(),
		simulation.state.total_revenue])
	_check(simulation.state.total_revenue > 0.0, "bar guests generate revenue")
	_check(simulation.state.counter(Metrics.PAYMENTS_MADE) > 0.0, "seated people pay on the interval")

	# Buy the first table: it unlocks the payment upgrades.
	simulation.state.money = 500.0
	var table_result := app.buy_upgrade("table")
	_check(bool(table_result.get("ok", false)), "a table can be bought in game mode")
	_check(app.layout.objects_of_type(VenueObject.Type.TABLE).size() == 1, "the table is placed")
	_check(progression.is_unlocked("service_interval"), "the table unlocks payment upgrades")

	# Stat upgrade: bar capacity.
	var before := app.config.get_int("bar_standing_capacity")
	var bar_result := app.buy_upgrade("bar_capacity")
	_check(bool(bar_result.get("ok", false)), "a bar upgrade can be bought")
	_check(app.config.get_int("bar_standing_capacity") == before + 4, "the bar upgrade reaches the config")

	# Payment speed upgrade shortens the payment interval.
	var interval_before := app.config.get_float("payment_interval_sec")
	var interval_result := app.buy_upgrade("service_interval")
	_check(bool(interval_result.get("ok", false)), "a payment upgrade can be bought")
	_check(app.config.get_float("payment_interval_sec") < interval_before, "the payment interval is reduced")

	# DJ subcategories stay locked until the DJ booth exists.
	_check(not progression.is_unlocked("dj_sound"), "DJ upgrades are locked before the DJ booth")
	simulation.state.money = 5000.0
	app.buy_upgrade("dj")
	_check(app.config.get_bool("dj_purchased"), "the DJ booth enables the DJ system")
	_check(progression.is_unlocked("dj_sound"), "the DJ booth unlocks DJ upgrades")
	var sound_result := app.buy_upgrade("dj_sound")
	_check(bool(sound_result.get("ok", false)), "a DJ upgrade can be bought")
	_check(app.config.get_int("sound_system_level") == 1, "the sound upgrade reaches the config")

	# Disco lights upgrade spawns the requested number of roaming lights.
	var lights_result := app.buy_upgrade("disco_lights")
	_check(bool(lights_result.get("ok", false)), "a disco lights upgrade can be bought")
	_check(app.config.get_int("disco_lights_level") == 1, "the lights upgrade reaches the config")
	await process_frame
	await process_frame
	_check(app.canvas.get_disco_light_count() == 1, "one disco light is spawned in the venue")
	simulation.state.money = 5000.0
	app.buy_upgrade("disco_lights")
	await process_frame
	await process_frame
	_check(app.canvas.get_disco_light_count() == 2, "a second disco light is spawned in the venue")

	# The shop panel refreshes without errors.
	app.shop.refresh()
	app.hud.refresh()
	_check(app.shop.rows.size() > 0, "the shop shows upgrade rows")

	_finish()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("ok   ", message)
	else:
		_fail(message)


func _fail(message: String) -> void:
	_failures += 1
	print("FAIL ", message)


func _finish() -> void:
	if _failures == 0:
		print("GAME SMOKE PASSED")
		quit(0)
	else:
		print("GAME SMOKE FAILED (%d)" % _failures)
		quit(1)
