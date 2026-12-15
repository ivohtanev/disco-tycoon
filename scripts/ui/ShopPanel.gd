class_name ShopPanel
extends VBoxContainer

## Player-facing upgrade shop, shown inside one large modal with a tab per
## category. It renders UpgradeCatalog data from GameProgression and forwards
## buy clicks; pricing, unlocks and effects live in GameProgression.

const REFRESH_INTERVAL := 0.25
const TAB_ICONS := {
	"bar": "bar",
	"menu": "menu_card",
	"service": "service",
	"tables": "tables",
	"vip": "vip",
	"dj": "dj",
	"promo": "promo",
}

var controller: Node
var cash_label: Label
var hint_label: Label
var tabs: TabContainer
var rows: Dictionary[String, Dictionary] = {}
var category_buttons: Dictionary[String, Button] = {}
var current_category: String = "bar"
var refresh_timer: Timer


func _ready() -> void:
	add_theme_constant_override("separation", 10)

	var title := Label.new()
	title.text = "SHOP & UPGRADES"
	title.add_theme_font_override("font", NeonTheme.font())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", NeonTheme.CYAN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)

	cash_label = Label.new()
	cash_label.add_theme_font_size_override("font_size", 18)
	cash_label.add_theme_color_override("font_color", NeonTheme.GOLD)
	cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(cash_label)

	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", 17)
	add_child(tabs)
	var index := 0
	for category_id in UpgradeCatalog.CATEGORY_ORDER:
		var definition := UpgradeCatalog.get_category(category_id)
		var scroll := ScrollContainer.new()
		scroll.name = str(definition.get("name", category_id))
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		var rows_box := VBoxContainer.new()
		rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows_box.add_theme_constant_override("separation", 8)
		scroll.add_child(rows_box)
		for upgrade_id in UpgradeCatalog.get_category_upgrades(category_id):
			_build_row(rows_box, str(upgrade_id))
		tabs.set_tab_icon(index, UiIcons.get_icon(str(TAB_ICONS.get(category_id, "shop"))))
		index += 1
	tabs.tab_changed.connect(_on_tab_changed)

	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 13)
	hint_label.add_theme_color_override("font_color", NeonTheme.MUTED)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint_label)

	refresh_timer = Timer.new()
	refresh_timer.wait_time = REFRESH_INTERVAL
	refresh_timer.timeout.connect(refresh)
	add_child(refresh_timer)
	refresh_timer.start()


func setup(game_controller: Node) -> void:
	controller = game_controller
	_select_category("bar")


func _build_row(parent: VBoxContainer, upgrade_id: String) -> void:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = NeonTheme.PANEL_LIGHT
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	panel.add_child(row)

	var top := HBoxContainer.new()
	row.add_child(top)
	var name_label := Label.new()
	name_label.add_theme_font_size_override("font_size", 18)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var level_label := Label.new()
	level_label.add_theme_font_size_override("font_size", 14)
	level_label.add_theme_color_override("font_color", NeonTheme.CYAN)
	top.add_child(level_label)

	var description_label := Label.new()
	description_label.add_theme_font_size_override("font_size", 13)
	description_label.add_theme_color_override("font_color", NeonTheme.MUTED)
	description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(description_label)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	row.add_child(bottom)
	var effect_label := Label.new()
	effect_label.add_theme_font_size_override("font_size", 13)
	effect_label.add_theme_color_override("font_color", NeonTheme.LIME)
	effect_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(effect_label)
	var buy_button := Button.new()
	buy_button.add_theme_font_size_override("font_size", 14)
	buy_button.custom_minimum_size = Vector2(150, 34)
	buy_button.pressed.connect(func() -> void: _on_buy_pressed(upgrade_id))
	bottom.add_child(buy_button)

	rows[upgrade_id] = {
		"name": name_label,
		"level": level_label,
		"description": description_label,
		"effect": effect_label,
		"button": buy_button,
	}


func _on_tab_changed(index: int) -> void:
	if index < 0 or index >= UpgradeCatalog.CATEGORY_ORDER.size():
		return
	current_category = UpgradeCatalog.CATEGORY_ORDER[index]
	var category := UpgradeCatalog.get_category(current_category)
	if hint_label != null:
		hint_label.text = str(category.get("hint", ""))
	_refresh_rows()


func _select_category(category_id: String) -> void:
	current_category = category_id
	var index := UpgradeCatalog.CATEGORY_ORDER.find(category_id)
	if index >= 0 and tabs != null:
		tabs.current_tab = index
		_on_tab_changed(index)


func refresh() -> void:
	if controller == null:
		return
	var progression: GameProgression = controller.get_progression()
	var simulation: SimulationController = controller.get_simulation()
	if progression == null or simulation == null:
		return
	cash_label.text = "Cash: $%.2f" % simulation.state.money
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
