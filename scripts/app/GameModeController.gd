class_name GameModeController
extends Control

## Player-facing game controller. It owns the config, layout, simulation
## and game progression, handles the initial bar placement and forwards
## UI actions. All balance and progression decisions live in the managers.

@onready var hud: GameHud = $RootVBox/Hud/HudRow
@onready var canvas: VenueCanvas = $RootVBox/MainSplit/CanvasStack/VenueCanvas
@onready var shop: ShopPanel = $RootVBox/MainSplit/Shop
@onready var hint_label: Label = $RootVBox/HintBar/HintLabel
@onready var overlay_label: Label = $RootVBox/MainSplit/CanvasStack/OverlayLabel

var config: ConfigManager
var layout: LayoutManager
var simulation: SimulationController
var progression: GameProgression

var placing_bar: bool = true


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
	canvas.cell_clicked.connect(_on_cell_clicked)
	hud.setup(self)
	shop.setup(self)

	_start_new_game()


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
