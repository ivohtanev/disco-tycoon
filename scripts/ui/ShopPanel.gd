class_name ShopPanel
extends PanelContainer

## Player-facing upgrade shop. It renders UpgradeCatalog categories from
## GameProgression data and forwards buy clicks; pricing, unlocks and
## effects live in GameProgression.

var controller: Node
var cash_label: Label
var hint_label: Label
var rows_box: VBoxContainer
var category_row: HFlowContainer
var rows: Dictionary[String, Dictionary] = {}
var category_buttons: Dictionary[String, Button] = {}
var current_category: String = "bar"
var refresh_timer: Timer

const REFRESH_INTERVAL := 0.25


func _ready() -> void:
	custom_minimum_size = Vector2(430, 0)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	vbox.add_child(header_row)

	var title := Label.new()
	title.text = "UPGRADES"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", NeonTheme.CYAN)
	header_row.add_child(title)

	cash_label = Label.new()
	cash_label.add_theme_font_size_override("font_size", 15)
	cash_label.add_theme_color_override("font_color", NeonTheme.GOLD)
	header_row.add_child(cash_label)

	category_row = HFlowContainer.new()
	category_row.add_theme_constant_override("h_separation", 4)
	category_row.add_theme_constant_override("v_separation", 4)
	vbox.add_child(category_row)
	_build_category_buttons()

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	rows_box = VBoxContainer.new()
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 6)
	scroll.add_child(rows_box)

	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", NeonTheme.MUTED)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(hint_label)

	refresh_timer = Timer.new()
	refresh_timer.wait_time = REFRESH_INTERVAL
	refresh_timer.timeout.connect(refresh)
	add_child(refresh_timer)
	refresh_timer.start()


func setup(game_controller: Node) -> void:
	controller = game_controller
	_select_category("bar")


func _build_category_buttons() -> void:
	var group := ButtonGroup.new()
	for category_id in UpgradeCatalog.CATEGORY_ORDER:
		var definition := UpgradeCatalog.get_category(category_id)
		var button := Button.new()
		button.text = str(definition.get("name", category_id))
		button.toggle_mode = true
		button.button_group = group
		button.add_theme_font_size_override("font_size", 12)
		button.pressed.connect(func() -> void: _select_category(category_id))
		category_row.add_child(button)
		category_buttons[category_id] = button


func _select_category(category_id: String) -> void:
	current_category = category_id
	if category_buttons.has(category_id):
		(category_buttons[category_id] as Button).set_pressed_no_signal(true)
	_rebuild_rows()


func _rebuild_rows() -> void:
	for child in rows_box.get_children():
		child.queue_free()
	rows.clear()
	if controller == null:
		return
	var progression: GameProgression = controller.get_progression()
	if progression == null:
		return
	for upgrade_id in UpgradeCatalog.get_category_upgrades(current_category):
		var info := progression.get_upgrade_info(upgrade_id)
		if info.is_empty():
			continue
		var panel := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = NeonTheme.PANEL_LIGHT
		style.set_corner_radius_all(5)
		style.content_margin_left = 8
		style.content_margin_right = 8
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		panel.add_theme_stylebox_override("panel", style)
		rows_box.add_child(panel)

		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		panel.add_child(row)

		var top := HBoxContainer.new()
		row.add_child(top)
		var name_label := Label.new()
		name_label.add_theme_font_size_override("font_size", 14)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_label)
		var level_label := Label.new()
		level_label.add_theme_font_size_override("font_size", 12)
		level_label.add_theme_color_override("font_color", NeonTheme.CYAN)
		top.add_child(level_label)

		var description_label := Label.new()
		description_label.add_theme_font_size_override("font_size", 11)
		description_label.add_theme_color_override("font_color", NeonTheme.MUTED)
		description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(description_label)

		var bottom := HBoxContainer.new()
		bottom.add_theme_constant_override("separation", 8)
		row.add_child(bottom)
		var effect_label := Label.new()
		effect_label.add_theme_font_size_override("font_size", 11)
		effect_label.add_theme_color_override("font_color", NeonTheme.LIME)
		effect_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bottom.add_child(effect_label)
		var buy_button := Button.new()
		buy_button.add_theme_font_size_override("font_size", 12)
		buy_button.custom_minimum_size = Vector2(120, 0)
		buy_button.pressed.connect(func() -> void: _on_buy_pressed(upgrade_id))
		bottom.add_child(buy_button)

		rows[upgrade_id] = {
			"name": name_label,
			"level": level_label,
			"description": description_label,
			"effect": effect_label,
			"button": buy_button,
		}
	_refresh_rows()


func refresh() -> void:
	if controller == null:
		return
	var progression: GameProgression = controller.get_progression()
	var simulation: SimulationController = controller.get_simulation()
	if progression == null or simulation == null:
		return
	cash_label.text = "$%.2f" % simulation.state.money
	var category := UpgradeCatalog.get_category(current_category)
	hint_label.text = str(category.get("hint", ""))
	_refresh_rows()


func _refresh_rows() -> void:
	if controller == null:
		return
	var progression: GameProgression = controller.get_progression()
	if progression == null:
		return
	for upgrade_id in rows.keys():
		var row: Dictionary = rows[upgrade_id]
		var info := progression.get_upgrade_info(str(upgrade_id))
		if info.is_empty():
			continue
		var name_label: Label = row["name"]
		var level_label: Label = row["level"]
		var description_label: Label = row["description"]
		var effect_label: Label = row["effect"]
		var buy_button: Button = row["button"]
		name_label.text = str(info["name"])
		var max_level := int(info["max_level"])
		var level := int(info["level"])
		if max_level <= 1:
			level_label.text = "Owned" if level >= 1 else ""
		else:
			level_label.text = "Lv %d/%d" % [level, max_level]
		description_label.text = str(info["description"])
		effect_label.text = str(info["effect_text"])
		if not bool(info["unlocked"]):
			buy_button.text = "Locked"
			buy_button.disabled = true
			buy_button.tooltip_text = str(info["reason"])
			effect_label.text = str(info["reason"])
			effect_label.add_theme_color_override("font_color", NeonTheme.MUTED)
		elif bool(info["maxed"]):
			buy_button.text = "MAX"
			buy_button.disabled = true
			buy_button.tooltip_text = str(info["reason"])
			effect_label.add_theme_color_override("font_color", NeonTheme.MUTED)
		else:
			buy_button.text = "Buy $%.2f" % float(info["cost"])
			buy_button.disabled = not bool(info["can_buy"])
			buy_button.tooltip_text = str(info["reason"]) if not bool(info["can_buy"]) \
				else "Buy %s." % str(info["name"])
			effect_label.add_theme_color_override("font_color", NeonTheme.LIME)


func _on_buy_pressed(upgrade_id: String) -> void:
	if controller == null:
		return
	controller.buy_upgrade(upgrade_id)
	refresh()
