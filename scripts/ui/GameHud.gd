class_name GameHud
extends HBoxContainer

## Top status bar for the game mode: cash, popularity, crowd, clock and
## playback controls. Display only; the controller owns the simulation.

var controller: Node

var cash_label: Label
var popularity_label: Label
var guests_label: Label
var clock_label: Label
var fps_label: Label
var pause_button: Button
var speed_button: Button
var menu_button: Button

const SPEEDS: Array[float] = [1.0, 2.0, 4.0]
var speed_index: int = 0


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	custom_minimum_size = Vector2(0, 52)

	var title := Label.new()
	title.text = "NIGHTCLUB TYCOON"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", NeonTheme.CYAN)
	add_child(title)

	cash_label = _make_value_label(NeonTheme.GOLD, 20)
	popularity_label = _make_value_label(NeonTheme.MAGENTA, 15)
	guests_label = _make_value_label(NeonTheme.TEXT, 14)
	clock_label = _make_value_label(NeonTheme.MUTED, 14)
	fps_label = _make_value_label(NeonTheme.MUTED, 12)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(spacer)

	speed_button = _make_button("1x", "Cycle simulation speed.", _on_speed_pressed)
	add_child(speed_button)
	pause_button = _make_button("Pause", "Pause or resume the club.", _on_pause_pressed)
	add_child(pause_button)
	menu_button = _make_button("Menu", "Return to the main menu.", _on_menu_pressed)
	add_child(menu_button)


func setup(game_controller: Node) -> void:
	controller = game_controller
	refresh()


func _make_value_label(color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(120, 0)
	add_child(label)
	return label


func _make_button(text: String, tooltip: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.add_theme_font_size_override("font_size", 12)
	button.pressed.connect(callback)
	return button


func refresh() -> void:
	if controller == null:
		return
	var simulation: SimulationController = controller.get_simulation()
	if simulation == null:
		return
	cash_label.text = "$%.2f" % simulation.state.money
	popularity_label.text = "POP %.1f" % simulation.state.popularity
	guests_label.text = "%d guests" % simulation.state.active_persons()
	clock_label.text = SimulationClock.format_clock(simulation.state.sim_time)
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	var running := simulation.is_running()
	pause_button.text = "Pause" if running else "Resume"
	pause_button.disabled = not controller.can_start_simulation()
	speed_button.text = "%dx" % int(SPEEDS[speed_index])


func _on_pause_pressed() -> void:
	if controller == null:
		return
	controller.toggle_pause()
	refresh()


func _on_speed_pressed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()
	if controller != null:
		controller.set_simulation_speed(SPEEDS[speed_index])
	refresh()


func _on_menu_pressed() -> void:
	if controller != null:
		controller.return_to_menu()
