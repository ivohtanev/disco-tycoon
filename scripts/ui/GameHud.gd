class_name GameHud
extends HBoxContainer

## Centered status bar for the game mode. Every resource is an icon + value
## pill; playback and menu controls live in the top-right icon row.

var controller: Node

var cash_pill: StatusPill
var fame_pill: StatusPill
var guests_pill: StatusPill
var clock_pill: StatusPill
var fps_pill: StatusPill


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 24)
	custom_minimum_size = Vector2(0, 34)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	cash_pill = StatusPill.new("cash", NeonTheme.GOLD, 18)
	fame_pill = StatusPill.new("fame", NeonTheme.MAGENTA, 16)
	guests_pill = StatusPill.new("guests", NeonTheme.TEXT, 15)
	clock_pill = StatusPill.new("clock", NeonTheme.MUTED, 15)
	fps_pill = StatusPill.new("fps", NeonTheme.MUTED, 13)
	for pill in [cash_pill, fame_pill, guests_pill, clock_pill, fps_pill]:
		add_child(pill)


func setup(game_controller: Node) -> void:
	controller = game_controller
	refresh()


func refresh() -> void:
	if controller == null:
		return
	var simulation: SimulationController = controller.get_simulation()
	if simulation == null:
		return
	cash_pill.set_value("$%.2f" % simulation.state.money)
	fame_pill.set_value("FAME %.1f" % simulation.state.popularity)
	guests_pill.set_value("%d guests" % simulation.state.active_persons())
	clock_pill.set_value(SimulationClock.format_clock(simulation.state.sim_time))
	fps_pill.set_value("%d FPS" % Engine.get_frames_per_second())
