extends SceneTree

## Visual capture tool: opens the menu and the game scene, plays a short
## scripted session and saves screenshots for inspection. Requires a display.
##   godot --path . --script res://tests/capture_screens.gd

const OUT_DIR := "/tmp/opencode"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	await process_frame
	await process_frame

	var menu: PackedScene = load("res://scenes/main/MainMenu.tscn")
	var menu_instance := menu.instantiate()
	root.add_child(menu_instance)
	await _settle()
	_save("menu.png")
	menu_instance.queue_free()
	await process_frame

	var game: PackedScene = load("res://scenes/game/GameMain.tscn")
	var game_instance := game.instantiate()
	root.add_child(game_instance)
	await _settle()
	_save("game_bar_placement.png")

	var app := game_instance as GameModeController
	app._on_cell_clicked(Vector2i(app.layout.width / 2, app.layout.height / 2), 1)
	app.get_simulation().state.money = 400.0
	app.buy_upgrade("table")
	app.buy_upgrade("bar_capacity")
	app.buy_upgrade("menu_alcohol")
	for i in 1600:
		app.get_simulation().clock.step_once()
	await _settle()
	_save("game_running.png")

	app.get_simulation().state.money = 5000.0
	app.buy_upgrade("table")
	app.buy_upgrade("table")
	app.buy_upgrade("vip")
	app.buy_upgrade("dj")
	app.buy_upgrade("dj_sound")
	app.buy_upgrade("dj_equipment")
	for i in 1200:
		app.get_simulation().clock.step_once()
	await _settle()
	_save("game_full_club.png")

	app.shop._select_category("dj")
	app._on_shop_pressed()
	await _settle()
	_save("game_shop_dj.png")
	game_instance.queue_free()
	await process_frame

	var dev_packed: PackedScene = load("res://scenes/developer/DeveloperMain.tscn")
	var dev := dev_packed.instantiate()
	root.add_child(dev)
	await _settle()
	_save("developer_main.png")
	dev._on_settings_pressed()
	await _settle()
	_save("developer_settings.png")

	quit(0)


func _settle() -> void:
	for i in 5:
		await process_frame


func _save(file_name: String) -> void:
	var image := root.get_texture().get_image()
	if image == null:
		print("no image for ", file_name)
		return
	var path := OUT_DIR + "/" + file_name
	var error := image.save_png(path)
	print("saved %s (error %d)" % [path, error])
