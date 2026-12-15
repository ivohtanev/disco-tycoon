class_name SimulationController
extends RefCounted

## Orchestrates the fixed-step simulation. Managers own their decisions;
## this controller only wires dependencies and defines tick order.

signal reset_completed()
signal tick_processed(sim_time: float)
signal run_state_changed(running: bool)

var config: ConfigManager
var layout: LayoutManager
var state: SimulationState
var rng: SimulationRng
var clock: SimulationClock
var logger: DecisionLogger

var guest_generator: GuestGenerator
var arrival_manager: ArrivalManager
var seating_manager: SeatingManager
var popularity_manager: PopularityManager
var economy_manager: EconomyManager
var order_manager: OrderManager
var bar_manager: BarManager
var waitress_manager: WaitressManager
var guest_behavior: GuestBehaviorManager
var dj_manager: DJManager
var progression: ProgressionManager
var telemetry: TelemetryCollector


func _init(config_manager: ConfigManager, layout_manager: LayoutManager) -> void:
	config = config_manager
	layout = layout_manager

	state = SimulationState.new()
	rng = SimulationRng.new(config.get_int("random_seed"))
	clock = SimulationClock.new()
	clock.set_tick_seconds(config.get_float("sim_tick"))
	clock.set_speed(config.get_float("sim_speed"))
	logger = DecisionLogger.new(config)

	guest_generator = GuestGenerator.new(config, rng)
	popularity_manager = PopularityManager.new(config, state, logger)
	economy_manager = EconomyManager.new(config, rng, state, logger)
	order_manager = OrderManager.new(config, rng, state, economy_manager, logger)
	bar_manager = BarManager.new(config, rng, state, economy_manager, logger)
	order_manager.set_bar_manager(bar_manager)
	waitress_manager = WaitressManager.new(config, rng, state, layout, logger, order_manager, bar_manager, economy_manager)
	guest_behavior = GuestBehaviorManager.new(config, rng, state, layout, logger, order_manager, popularity_manager)
	arrival_manager = ArrivalManager.new(config, rng, state, guest_generator, layout, logger)
	seating_manager = SeatingManager.new(config, rng, state, layout, logger)
	dj_manager = DJManager.new(config, rng, logger)
	telemetry = TelemetryCollector.new(config, state, layout)
	telemetry.dj = dj_manager
	progression = ProgressionManager.new(config, layout, state, logger)

	guest_behavior.group_departed.connect(telemetry.record_departure)
	clock.ticked.connect(_on_tick)
	clock.run_state_changed.connect(_on_run_state_changed)
	config.value_changed.connect(_on_config_value_changed)

	reset()


func reset() -> void:
	clock.pause()
	clock.set_tick_seconds(config.get_float("sim_tick"))
	clock.set_speed(config.get_float("sim_speed"))
	clock.reset()

	rng.reseed(config.get_int("random_seed"))
	state.reset()
	state.sim_time = 0.0
	state.popularity = clampf(config.get_float("popularity"), 0.0, 100.0)
	layout.reset_occupancy()
	layout.rebuild()

	logger.reset()
	logger.set_time(0.0)

	guest_generator.refresh_segments()
	popularity_manager.reset()
	economy_manager.reset()
	order_manager.bar_manager = bar_manager
	bar_manager.reset()
	waitress_manager.reset()
	guest_behavior.reset()
	arrival_manager.reset()
	seating_manager.reset()
	dj_manager.reset()
	_apply_music_quality()
	telemetry.reset()

	logger.log("simulation", "venue", 0, "Simulation reset", {
		"seed": rng.base_seed,
		"tick": clock.tick_seconds,
		"popularity": state.popularity,
		"bar": layout.has_bar(),
		"ordinary_tables": layout.objects_of_type(VenueObject.Type.TABLE).size(),
		"vip": layout.objects_of_type(VenueObject.Type.VIP).size(),
		"dj_zone": layout.has_dj_zone(),
	})
	reset_completed.emit()


func start_new_run() -> void:
	progression.start_new_run()
	reset()


func has_bar() -> bool:
	return layout.has_bar()


func start() -> Dictionary:
	if not has_bar():
		return {"ok": false, "error": "Place a valid bar before starting the simulation."}
	if clock.running:
		return {"ok": true, "error": ""}
	clock.start()
	logger.log("simulation", "venue", 0, "Simulation started", {"time": state.sim_time})
	return {"ok": true, "error": ""}


func pause() -> void:
	clock.pause()
	logger.log("simulation", "venue", 0, "Simulation paused", {"time": state.sim_time})


func resume() -> Dictionary:
	return start()


func step() -> Dictionary:
	if not has_bar():
		return {"ok": false, "error": "Place a valid bar before stepping the simulation."}
	if clock.running:
		clock.pause()
	clock.step_once()
	return {"ok": true, "error": ""}


func advance(real_delta: float) -> void:
	clock.advance(real_delta)


func is_running() -> bool:
	return clock.running


func _on_run_state_changed(running: bool) -> void:
	run_state_changed.emit(running)


func _on_tick() -> void:
	state.sim_time = clock.sim_time
	logger.set_time(state.sim_time)
	_apply_music_quality()
	var tick := clock.tick_seconds

	# Age existing markers first so a marker created during this tick keeps its
	# full lifetime (and its popup animation starts from zero).
	state.tick_markers(tick)
	arrival_manager.tick(tick)
	seating_manager.process_pending_groups()
	guest_behavior.tick(tick)
	seating_manager.process_waiting_groups(state.sim_time)
	bar_manager.tick(tick)
	waitress_manager.tick(tick)
	dj_manager.tick(tick)
	telemetry.update(state.sim_time)

	tick_processed.emit(state.sim_time)


func _apply_music_quality() -> void:
	var quality := dj_manager.music_quality()
	arrival_manager.music_quality = quality
	seating_manager.music_quality = quality


func _on_config_value_changed(id: String, value: Variant) -> void:
	match id:
		"sim_tick":
			clock.set_tick_seconds(float(value))
		"sim_speed":
			clock.set_speed(float(value))
		"popularity":
			if not is_equal_approx(state.popularity, float(value)):
				popularity_manager.set_popularity(float(value), "developer override")
		"bar_standing_capacity", "table_capacity", "vip_capacity":
			layout.apply_live_capacities()
		"venue_width_cells", "venue_height_cells", "grid_cell_size_px", "allow_diagonal_movement", "obstacle_clearance_cells":
			if state.active_groups().is_empty():
				layout.rebuild()
			else:
				logger.log("config", "venue", 0, "Venue size change deferred until reset", {
					"parameter": id,
					"active_groups": state.active_groups().size(),
				})
		"waitress_count":
			waitress_manager.sync_waitresses()
		"dj_purchased", "sound_system_level", "dj_equipment_level", "dj_experience_level", "menu_level":
			_apply_music_quality()
		"random_seed":
			logger.log("config", "venue", 0, "Random seed will apply on Reset", {"seed": int(value)})
		_:
			pass
	if id != "sim_speed" and id != "sim_tick":
		logger.log("config", "config", 0, "Config changed: %s" % id, {"value": value})


func force_music_refresh() -> void:
	_apply_music_quality()
