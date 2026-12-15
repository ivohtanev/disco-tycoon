extends SceneTree

## UI smoke test: instantiates the Developer Mode scene, exercises the
## toolbar, layout editor, settings and profile flows, then quits.

func _initialize() -> void:
	await process_frame
	var packed: PackedScene = load("res://scenes/developer/DeveloperMain.tscn")
	if packed == null:
		print("FAIL: could not load main scene")
		quit(1)
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	var app := scene as DeveloperModeController
	print("app ready: ", app != null)
	print("bar: ", app.layout.has_bar(), " objects: ", app.layout.objects.size(),
		" waitresses: ", app.get_simulation().state.waitresses.size())

	var start_result := app.get_simulation().start()
	print("start: ", start_result)
	for i in 400:
		app.get_simulation().clock.step_once()
	print("sim time: ", app.get_simulation().state.sim_time,
		" groups: ", app.get_simulation().state.active_groups().size(),
		" revenue: ", app.get_simulation().state.total_revenue)
	app.stats_panel.refill()
	app.log_panel._refresh_log()
	app.inspector_panel.refill()
	var inspected_order := -1
	for raw_order_id in app.get_simulation().state.orders.keys():
		inspected_order = int(raw_order_id)
		break
	if inspected_order >= 0:
		app.set_selection("order", inspected_order)
		app.inspector_panel.refill()
		print("inspected order: ", inspected_order, " chars: ",
			app.inspector_panel.text_label.text.length())
	else:
		print("WARNING: no order to inspect")

	app._on_reset()
	print("after reset time: ", app.get_simulation().state.sim_time,
		" groups: ", app.get_simulation().state.groups.size())

	# Progression: buy a table through the Upgrades panel path.
	app.get_simulation().state.money = 100.0
	var buy_result := app.buy_upgrade("table")
	print("buy table: ", buy_result, " tables: ",
		app.layout.objects_of_type(VenueObject.Type.TABLE).size(),
		" cash: ", app.get_simulation().state.money)

	# Layout editor: place a table, select it, resize it, move it.
	app._set_tool("place_table")
	app._on_cell_clicked(Vector2i(26, 14), 1)
	app._set_tool("select")
	app._on_cell_clicked(Vector2i(26, 14), 1)
	print("selection: ", app.get_selection(), " selected object: ", app.selected_object_id)
	app.footprint_width.set_value_no_signal(3)
	app.footprint_height.set_value_no_signal(2)
	app._on_resize_selected()
	app._set_tool("move")
	app._on_cell_clicked(Vector2i(26, 14), 1)
	app._on_cell_clicked(Vector2i(8, 8), 1)

	# Settings and profiles.
	app.settings_panel._on_config_value_changed("popularity", 42.0)
	app.config.set_value("popularity", 42.0)
	print("popularity config: ", app.config.get_float("popularity"))
	var save_result := app.save_profile("ui_smoke")
	print("save: ", save_result)
	var export_path := "user://exports/ui_smoke_export.json"
	var export_result := app.export_profile(export_path)
	print("export: ", export_result)
	app.config.set_value("popularity", 5.0)
	var load_result := app.load_profile("ui_smoke")
	print("load: ", load_result, " popularity: ", app.config.get_float("popularity"))
	app.config.set_value("popularity", 7.0)
	var import_result := app.import_profile(export_path)
	print("import: ", import_result, " popularity: ", app.config.get_float("popularity"))

	# Toggle DJ to exercise the manager and telemetry.
	app.config.set_value("dj_purchased", true)
	app.get_simulation().force_music_refresh()
	app.get_simulation().reset()
	for i in 80:
		app.get_simulation().clock.step_once()
	print("dj active: ", app.get_simulation().dj_manager.is_active(),
		" tracks: ", app.get_simulation().dj_manager.effective_track_count())

	app._on_new_run()
	print("after new run: objects=", app.layout.objects.size(),
		" tables=", app.layout.objects_of_type(VenueObject.Type.TABLE).size(),
		" waitresses=", app.get_simulation().state.waitresses.size(),
		" cash=", app.get_simulation().state.money)
	print("UI smoke done: sim_time=", app.get_simulation().state.sim_time)
	quit(0)
