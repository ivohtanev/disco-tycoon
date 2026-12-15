class_name GameModeController
extends Control

## Player-facing game controller. It owns the config, layout, simulation
## and game progression, handles the initial bar placement and forwards
## UI actions. All balance and progression decisions live in the managers.

@onready var canvas: VenueCanvas = $VenueCanvas
@onready var ui_root: Control = $UiRoot

var config: ConfigManager
var layout: LayoutManager
var simulation: SimulationController
var progression: GameProgression

var hud: GameHud
var shop: ShopPanel
var shop_modal: ModalPopup
var hint_label: Label
var overlay_label: Label
var menu_row: HBoxContainer
var pause_button: Button
var speed_button: Button
var shop_button: Button

var placing_bar: bool = true

const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
var speed_index: int = 0


func _ready() -> void:
	theme = NeonTheme.build()

	config = ConfigManager.new()
	layout = LayoutManager.new(config)
	simulation = SimulationController.new(config, layout)
	progression = GameProgression.new(config, layout, simulation.state, simulation.logger)
	progression.changed.connect(_on_progression_changed)

	canvas.setup(config, layout, simulation)
	canvas.minimal_labels = true
	canvas.placement_center = true
	canvas.show_debug_overlay = false
	canvas.cell_clicked.connect(_on_cell_clicked)
	_build_ui()
	_start_new_game()


func _build_ui() -> void:
	hud = GameHud.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hud.offset_bottom = 50
	ui_root.add_child(hud)
	hud.setup(self)

	menu_row = HBoxContainer.new()
	menu_row.add_theme_constant_override("separation", 2)
	ui_root.add_child(menu_row)

	speed_button = Button.new()
	speed_button.text = "1x"
	speed_button.flat = true
	speed_button.tooltip_text = "Cycle simulation speed."
	speed_button.custom_minimum_size = Vector2(44, 36)
	speed_button.add_theme_font_size_override("font_size", 14)
	speed_button.pressed.connect(_on_speed_pressed)
	menu_row.add_child(speed_button)

	pause_button = UiIcons.make_button("pause", "Pause or resume the club.", _on_pause_pressed)
	menu_row.add_child(pause_button)
	shop_button = UiIcons.make_button("shop", "Shop and upgrades", _on_shop_pressed, 20, NeonTheme.CYAN)
	menu_row.add_child(shop_button)
	menu_row.add_child(UiIcons.make_button("menu", "Return to the main menu.", _on_menu_pressed,
		20, NeonTheme.MUTED))
	menu_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 10)

	hint_label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 13)
	hint_label.add_theme_color_override("font_color", NeonTheme.MUTED)
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint_label.offset_top = -32
	hint_label.offset_bottom = -6
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(hint_label)

	overlay_label = Label.new()
	overlay_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay_label.add_theme_font_size_override("font_size", 24)
	overlay_label.add_theme_color_override("font_color", NeonTheme.CYAN)
	overlay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(overlay_label)

	shop = ShopPanel.new()
	shop_modal = ModalPopup.new()
	ui_root.add_child(shop_modal)
	shop_modal.configure("SHOP & UPGRADES", "shop", shop)
	shop.setup(self)


func _process(delta: float) -> void:
	if simulation != null:
		simulation.advance(delta)
	if hud != null:
		hud.refresh()


func get_simulation() -> SimulationController:
	return simulation


func get_progression() -> GameProgression:
	return progression


func can_start_simulation() -> bool:
	return not placing_bar


func _start_new_game() -> void:
	simulation.pause()
	layout.remove_all()
	progression.start_new_game()
	layout.set_entrance(layout.default_entrance_cell())
	simulation.reset()
	placing_bar = true
	overlay_label.visible = true
	overlay_label.text = "CLICK INSIDE THE CLUB TO PLACE YOUR BAR"
	canvas.set_editor_state("place_bar", -1, layout.default_footprint(VenueObject.Type.BAR))
	_set_hint("The bar is the heart of the club. Place it and the first guests walk in.")
	shop.refresh()
	hud.refresh()
	_refresh_playback_buttons()


func _on_cell_clicked(cell: Vector2i, button: int) -> void:
	if button != 1:
		return
	if placing_bar:
		_try_place_bar(cell)


func _try_place_bar(cell: Vector2i) -> void:
	var footprint := layout.default_footprint(VenueObject.Type.BAR)
	var origin := cell - footprint / 2
	var result := layout.add_object(VenueObject.Type.BAR, origin)
	if not bool(result.get("ok", false)):
		_set_hint("The bar does not fit there: %s" % str(result.get("error", "invalid position")))
		return
	placing_bar = false
	overlay_label.visible = false
	canvas.set_editor_state("", -1, Vector2i.ZERO)
	simulation.reset()
	simulation.start()
	_set_hint("The club is open. %s" % progression.next_goal())
	shop.refresh()
	hud.refresh()
	_refresh_playback_buttons()


func buy_upgrade(upgrade_id: String) -> Dictionary:
	var result := progression.buy(upgrade_id)
	if bool(result.get("ok", false)):
		_set_hint("Bought %s. Next: %s" % [_upgrade_name(upgrade_id), progression.next_goal()])
	else:
		_set_hint("Cannot buy: %s" % str(result.get("error", "unknown error")))
	shop.refresh()
	hud.refresh()
	return result


func _upgrade_name(upgrade_id: String) -> String:
	var definition := UpgradeCatalog.get_definition(upgrade_id)
	return str(definition.get("name", upgrade_id))


func toggle_pause() -> void:
	if placing_bar:
		return
	if simulation.is_running():
		simulation.pause()
	else:
		simulation.start()
	_refresh_playback_buttons()


func set_simulation_speed(speed: float) -> void:
	config.set_value("sim_speed", speed)


func return_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main/MainMenu.tscn")


func _on_progression_changed() -> void:
	shop.refresh()
	hud.refresh()
	canvas.queue_redraw()


func _set_hint(text: String) -> void:
	if hint_label != null:
		hint_label.text = text


func _refresh_playback_buttons() -> void:
	if pause_button == null:
		return
	var running := simulation.is_running()
	pause_button.icon = UiIcons.get_icon("pause" if running else "play")
	pause_button.disabled = placing_bar
	speed_button.text = "%dx" % int(SPEEDS[speed_index])


func _on_shop_pressed() -> void:
	shop.refresh()
	shop_modal.open()


func _on_pause_pressed() -> void:
	toggle_pause()


func _on_speed_pressed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()
	set_simulation_speed(SPEEDS[speed_index])
	_refresh_playback_buttons()


func _on_menu_pressed() -> void:
	return_to_menu()
