class_name GameModeController
extends Control

## Player-facing game controller. It owns the config, layout, simulation
## and game progression, handles the initial bar placement and hosts the
## always-accessible side Upgrade Shop alongside the live venue canvas.

@onready var canvas: VenueCanvas = $VenueCanvas
@onready var ui_root: Control = $UiRoot

var config: ConfigManager
var layout: LayoutManager
var simulation: SimulationController
var progression: GameProgression

var playfield_ui: Control
var shop_drawer: PanelContainer
var hud: GameHud
var shop: ShopPanel
var hint_label: Label
var overlay_label: Label
var left_row: HBoxContainer
var right_column: VBoxContainer
var pause_button: Button
var speed_button: Button
var shop_button: Button
var menu_button: Button

var placing_bar: bool = true
var sidebar_open: bool = true

const SIDEBAR_WIDTH := 384.0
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
	canvas.content_padding = Vector4(20.0, 66.0, 82.0, 52.0)
	canvas.cell_clicked.connect(_on_cell_clicked)
	_build_ui()
	_apply_sidebar_layout()
	_start_new_game()


func _build_ui() -> void:
	playfield_ui = Control.new()
	playfield_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	playfield_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(playfield_ui)

	var hud_wrap := CenterContainer.new()
	hud_wrap.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hud_wrap.offset_top = 8
	hud_wrap.offset_bottom = 54
	hud_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	playfield_ui.add_child(hud_wrap)

	var hud_pill := PanelContainer.new()
	hud_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_pill.add_theme_stylebox_override("panel", _glass_pill_style(Color(0.18, 0.55, 0.82, 0.55), 20))
	hud_wrap.add_child(hud_pill)

	hud = GameHud.new()
	hud_pill.add_child(hud)
	hud.setup(self)

	left_row = HBoxContainer.new()
	left_row.add_theme_constant_override("separation", 10)
	playfield_ui.add_child(left_row)

	pause_button = _make_playback_button("pause", "Pause or resume the club.", _on_pause_pressed)
	left_row.add_child(pause_button)

	speed_button = Button.new()
	speed_button.text = "1x"
	speed_button.tooltip_text = "Cycle simulation speed."
	speed_button.custom_minimum_size = Vector2(54, 46)
	speed_button.add_theme_font_size_override("font_size", 18)
	speed_button.add_theme_stylebox_override("normal", _round_button_style(46.0,
		Color(0.04, 0.06, 0.14, 0.85), Color(0.22, 0.48, 0.82, 0.75)))
	speed_button.add_theme_stylebox_override("hover", _round_button_style(46.0,
		Color(0.06, 0.14, 0.28, 0.92), NeonTheme.CYAN))
	speed_button.add_theme_stylebox_override("pressed", _round_button_style(46.0,
		Color(0.03, 0.08, 0.18, 0.95), NeonTheme.CYAN))
	speed_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	speed_button.pressed.connect(_on_speed_pressed)
	left_row.add_child(speed_button)

	right_column = VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 10)
	playfield_ui.add_child(right_column)

	menu_button = _make_main_button("menu", "Return to the main menu.", _on_menu_pressed)
	right_column.add_child(menu_button)
	shop_button = _make_main_button("shop", "Show upgrades sidebar", _on_shop_pressed)
	right_column.add_child(shop_button)

	left_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	right_column.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)

	var hint_wrap := CenterContainer.new()
	hint_wrap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint_wrap.offset_top = -42
	hint_wrap.offset_bottom = -8
	hint_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	playfield_ui.add_child(hint_wrap)

	var hint_pill := PanelContainer.new()
	hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_pill.add_theme_stylebox_override("panel", _glass_pill_style(Color(0.20, 0.30, 0.52, 0.45), 14))
	hint_wrap.add_child(hint_pill)

	hint_label = Label.new()
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 13)
	hint_label.add_theme_color_override("font_color", Color("#cbd5e1"))
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_pill.add_child(hint_label)

	overlay_label = Label.new()
	overlay_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay_label.add_theme_font_size_override("font_size", 24)
	overlay_label.add_theme_color_override("font_color", NeonTheme.CYAN)
	overlay_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	overlay_label.add_theme_constant_override("shadow_offset_y", 2)
	overlay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	playfield_ui.add_child(overlay_label)

	# Always-accessible docked right upgrades sidebar
	shop_drawer = PanelContainer.new()
	shop_drawer.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	shop_drawer.offset_left = -SIDEBAR_WIDTH
	shop_drawer.add_theme_stylebox_override("panel", _drawer_style())
	ui_root.add_child(shop_drawer)

	shop = ShopPanel.new()
	shop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop.collapse_requested.connect(_toggle_sidebar)
	shop_drawer.add_child(shop)
	shop.setup(self)


func _apply_sidebar_layout() -> void:
	var right_inset := -SIDEBAR_WIDTH if sidebar_open else 0.0
	if canvas != null:
		canvas.offset_right = right_inset
	if playfield_ui != null:
		playfield_ui.offset_right = right_inset
	if shop_drawer != null:
		shop_drawer.visible = sidebar_open
	if shop_button != null:
		shop_button.visible = not sidebar_open


func _toggle_sidebar() -> void:
	sidebar_open = not sidebar_open
	_apply_sidebar_layout()
	if canvas != null:
		canvas.queue_redraw()


func _process(delta: float) -> void:
	if simulation != null:
		simulation.advance(delta)
	if hud != null:
		hud.refresh()


func get_simulation() -> SimulationController:
	return simulation


func get_progression() -> GameProgression:
	return progression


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


func _make_playback_button(icon_id: String, tooltip: String, callback: Callable) -> Button:
	var diameter := 46.0
	var button := Button.new()
	button.icon = UiIcons.get_icon(icon_id)
	button.expand_icon = true
	button.custom_minimum_size = Vector2(diameter, diameter)
	button.tooltip_text = tooltip
	button.add_theme_stylebox_override("normal", _round_button_style(diameter,
		Color(0.04, 0.06, 0.14, 0.85), Color(0.22, 0.48, 0.82, 0.75)))
	button.add_theme_stylebox_override("hover", _round_button_style(diameter,
		Color(0.06, 0.14, 0.28, 0.92), NeonTheme.CYAN))
	button.add_theme_stylebox_override("pressed", _round_button_style(diameter,
		Color(0.03, 0.08, 0.18, 0.95), NeonTheme.CYAN))
	button.add_theme_stylebox_override("disabled", _round_button_style(diameter,
		Color(0.03, 0.04, 0.08, 0.55), Color(0.14, 0.18, 0.28, 0.45)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(callback)
	return button


func _make_main_button(icon_id: String, tooltip: String, callback: Callable) -> Button:
	var diameter := 56.0
	var button := Button.new()
	button.icon = UiIcons.get_icon(icon_id)
	button.expand_icon = true
	button.tooltip_text = tooltip
	button.custom_minimum_size = Vector2(diameter, diameter)
	button.add_theme_stylebox_override("normal", _round_button_style(diameter,
		Color(0.03, 0.07, 0.18, 0.86), Color(0.16, 0.48, 0.82, 0.85)))
	button.add_theme_stylebox_override("hover", _round_button_style(diameter,
		Color(0.05, 0.15, 0.32, 0.94), NeonTheme.CYAN))
	button.add_theme_stylebox_override("pressed", _round_button_style(diameter,
		Color(0.02, 0.06, 0.14, 0.96), NeonTheme.CYAN))
	button.add_theme_stylebox_override("disabled", _round_button_style(diameter,
		Color(0.02, 0.03, 0.06, 0.6), Color(0.1, 0.12, 0.18, 0.6)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(callback)
	return button


func _glass_pill_style(border: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.12, 0.84)
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	style.shadow_size = 10
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _drawer_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.045, 0.10, 0.96)
	style.border_color = Color(0.18, 0.45, 0.72, 0.6)
	style.border_width_left = 2
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style


func _round_button_style(diameter: float, background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(int(diameter * 0.5))
	var inset := diameter * 0.24
	style.content_margin_left = inset
	style.content_margin_right = inset
	style.content_margin_top = inset
	style.content_margin_bottom = inset
	return style


func _refresh_playback_buttons() -> void:
	if pause_button == null:
		return
	var running := simulation.is_running()
	pause_button.icon = UiIcons.get_icon("pause" if running else "play")
	pause_button.disabled = placing_bar
	speed_button.text = "%dx" % int(SPEEDS[speed_index])


func _on_shop_pressed() -> void:
	sidebar_open = true
	_apply_sidebar_layout()
	shop.refresh()


func _on_pause_pressed() -> void:
	toggle_pause()


func _on_speed_pressed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()
	set_simulation_speed(SPEEDS[speed_index])
	_refresh_playback_buttons()


func _on_menu_pressed() -> void:
	return_to_menu()
