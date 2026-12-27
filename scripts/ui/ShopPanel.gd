class_name ShopPanel
extends VBoxContainer

## Always-accessible tycoon side shop. Supports an "All" continuous-buying
## feed (affordable/unlocked upgrades at the top) as well as quick category
## filters, compact progress cards, and 1-click purchases.

signal collapse_requested()

const REFRESH_INTERVAL := 0.2
const CATEGORY_ICONS := {
	"all": "shop",
	"bar": "bar",
	"menu": "menu_card",
	"service": "service",
	"tables": "tables",
	"vip": "vip",
	"dj": "dj",
	"lights": "lights",
	"promo": "promo",
}

var controller: Node
var cash_label: Label
var goal_label: Label
var hint_label: Label
var filter_grid: GridContainer
var rows_box: VBoxContainer
var scroll: ScrollContainer
var rows: Dictionary[String, Dictionary] = {}
var category_buttons: Dictionary[String, Button] = {}
var current_category: String = "all"
var refresh_timer: Timer
var collapse_button: Button


func _ready() -> void:
	var panel_theme := Theme.new()
	panel_theme.default_font = ThemeDB.fallback_font
	panel_theme.default_font_size = 13
	theme = panel_theme

	add_theme_constant_override("separation", 8)

	# Header bar: Title + Collapse button
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	add_child(header)

	header.add_child(UiIcons.make_icon("shop", 20.0, NeonTheme.CYAN))

	var title := Label.new()
	title.text = "UPGRADES"
	title.add_theme_font_override("font", NeonTheme.font())
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", NeonTheme.CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	cash_label = Label.new()
	cash_label.add_theme_font_size_override("font_size", 16)
	cash_label.add_theme_color_override("font_color", NeonTheme.GOLD)
	header.add_child(cash_label)

	collapse_button = Button.new()
	collapse_button.text = "›"
	collapse_button.tooltip_text = "Hide or show upgrades sidebar"
	collapse_button.custom_minimum_size = Vector2(28, 28)
	collapse_button.add_theme_font_size_override("font_size", 16)
	collapse_button.pressed.connect(func() -> void: collapse_requested.emit())
	header.add_child(collapse_button)

	# Next suggested tycoon goal banner
	var goal_panel := PanelContainer.new()
	var goal_style := StyleBoxFlat.new()
	goal_style.bg_color = Color(0.06, 0.14, 0.24, 0.75)
	goal_style.border_color = Color(0.16, 0.65, 0.85, 0.45)
	goal_style.set_border_width_all(1)
	goal_style.set_corner_radius_all(6)
	goal_style.content_margin_left = 10
	goal_style.content_margin_right = 10
	goal_style.content_margin_top = 6
	goal_style.content_margin_bottom = 6
	goal_panel.add_theme_stylebox_override("panel", goal_style)
	add_child(goal_panel)

	goal_label = Label.new()
	goal_label.add_theme_font_size_override("font_size", 12)
	goal_label.add_theme_color_override("font_color", Color("#bae6fd"))
	goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal_panel.add_child(goal_label)

	# Quick category filter grid (3 columns x 3 rows)
	filter_grid = GridContainer.new()
	filter_grid.columns = 3
	filter_grid.add_theme_constant_override("h_separation", 4)
	filter_grid.add_theme_constant_override("v_separation", 4)
	add_child(filter_grid)

	_add_filter_button("all", "All")
	for category_id in UpgradeCatalog.CATEGORY_ORDER:
		var definition := UpgradeCatalog.get_category(category_id)
		_add_filter_button(category_id, str(definition.get("name", category_id)))

	# Scrollable upgrade cards list
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	rows_box = VBoxContainer.new()
	rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_box.add_theme_constant_override("separation", 7)
	scroll.add_child(rows_box)

	for category_id in UpgradeCatalog.CATEGORY_ORDER:
		for upgrade_id in UpgradeCatalog.get_category_upgrades(category_id):
			_build_row(rows_box, str(upgrade_id), category_id)

	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", NeonTheme.MUTED)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint_label)

	refresh_timer = Timer.new()
	refresh_timer.wait_time = REFRESH_INTERVAL
	refresh_timer.timeout.connect(refresh)
	add_child(refresh_timer)
	refresh_timer.start()


func _add_filter_button(category_id: String, label_text: String) -> void:
	var btn := Button.new()
	btn.text = label_text
	btn.icon = UiIcons.get_icon(str(CATEGORY_ICONS.get(category_id, "shop")))
	btn.expand_icon = false
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 11)
	btn.custom_minimum_size = Vector2(0, 28)
	btn.pressed.connect(func() -> void: _select_category(category_id))
	filter_grid.add_child(btn)
	category_buttons[category_id] = btn


func setup(game_controller: Node) -> void:
	controller = game_controller
	_select_category("all")


func _build_row(parent: VBoxContainer, upgrade_id: String, category_id: String) -> void:
	var panel := PanelContainer.new()
	var style := _card_style(false, false)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	col.add_child(top)
	top.add_child(UiIcons.make_icon(str(CATEGORY_ICONS.get(category_id, "shop")), 15.0, NeonTheme.CYAN))

	var name_label := Label.new()
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", NeonTheme.TEXT)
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
	col.add_child(description_label)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	col.add_child(bottom)

	var effect_label := Label.new()
	effect_label.add_theme_font_size_override("font_size", 12)
	effect_label.add_theme_color_override("font_color", NeonTheme.LIME)
	effect_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(effect_label)

	var buy_button := Button.new()
	buy_button.add_theme_font_size_override("font_size", 12)
	buy_button.custom_minimum_size = Vector2(106, 30)
	buy_button.pressed.connect(func() -> void: _on_buy_pressed(upgrade_id))
	bottom.add_child(buy_button)

	var progress := ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 4)
	progress.max_value = 1.0
	progress.value = 0.0
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.08, 0.09, 0.16, 1.0)
	bg_sb.set_corner_radius_all(2)
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = NeonTheme.CYAN
	fill_sb.set_corner_radius_all(2)
	progress.add_theme_stylebox_override("background", bg_sb)
	progress.add_theme_stylebox_override("fill", fill_sb)
	col.add_child(progress)

	rows[upgrade_id] = {
		"panel": panel,
		"category": category_id,
		"name": name_label,
		"level": level_label,
		"description": description_label,
		"effect": effect_label,
		"button": buy_button,
		"progress": progress,
		"fill_style": fill_sb,
	}


func _select_category(category_id: String) -> void:
	current_category = category_id
	for id in category_buttons:
		var btn: Button = category_buttons[id]
		var active := (id == category_id)
		btn.add_theme_stylebox_override("normal", _filter_style(active))
		btn.add_theme_stylebox_override("hover", _filter_style(true))
		btn.add_theme_color_override("font_color", Color("#ecfeff") if active else NeonTheme.MUTED)
	if hint_label != null:
		if category_id == "all":
			hint_label.text = "Showing all upgrades — affordable items glow cyan."
		else:
			var category := UpgradeCatalog.get_category(category_id)
			hint_label.text = str(category.get("hint", ""))
	if scroll != null:
		scroll.scroll_vertical = 0
	_refresh_rows()


func refresh() -> void:
	if controller == null:
		return
	var progression: GameProgression = controller.get_progression()
	var simulation: SimulationController = controller.get_simulation()
	if progression == null or simulation == null:
		return
	cash_label.text = "$%.2f" % simulation.state.money
	if goal_label != null:
		goal_label.text = "Next: %s" % progression.next_goal()
	_refresh_rows()


func _refresh_rows() -> void:
	if controller == null:
		return
	var progression: GameProgression = controller.get_progression()
	if progression == null:
		return

	var sorted_ready: Array[Control] = []
	var sorted_waiting: Array[Control] = []
	var sorted_locked: Array[Control] = []
	var sorted_maxed: Array[Control] = []

	for upgrade_id in rows.keys():
		var row: Dictionary = rows[upgrade_id]
		var panel: PanelContainer = row["panel"]
		var cat: String = str(row["category"])
		var visible_in_cat := (current_category == "all" or cat == current_category)
		panel.visible = visible_in_cat
		if not visible_in_cat:
			continue

		var info := progression.get_upgrade_info(str(upgrade_id))
		if info.is_empty():
			continue
		var name_label: Label = row["name"]
		var level_label: Label = row["level"]
		var description_label: Label = row["description"]
		var effect_label: Label = row["effect"]
		var buy_button: Button = row["button"]
		var progress: ProgressBar = row["progress"]
		var fill_style: StyleBoxFlat = row["fill_style"]

		name_label.text = str(info["name"])
		var max_level := int(info["max_level"])
		var level := int(info["level"])
		if max_level <= 1:
			level_label.text = "Owned" if level >= 1 else "Unlock"
		else:
			level_label.text = "Lv %d/%d" % [level, max_level]
		description_label.text = str(info["description"])
		effect_label.text = str(info["effect_text"])

		var unlocked := bool(info["unlocked"])
		var maxed := bool(info["maxed"])
		var can_buy := bool(info["can_buy"])

		progress.value = clampf(float(level) / float(maxi(1, max_level)), 0.0, 1.0)

		if not unlocked:
			buy_button.text = "Locked"
			buy_button.disabled = true
			buy_button.tooltip_text = str(info["reason"])
			effect_label.text = str(info["reason"])
			effect_label.add_theme_color_override("font_color", NeonTheme.MUTED)
			panel.add_theme_stylebox_override("panel", _card_style(false, true))
			panel.modulate = Color(0.76, 0.78, 0.86, 0.82)
			fill_style.bg_color = Color(0.25, 0.28, 0.40, 1.0)
			sorted_locked.append(panel)
		elif maxed:
			buy_button.text = "MAX"
			buy_button.disabled = true
			buy_button.tooltip_text = str(info["reason"])
			effect_label.add_theme_color_override("font_color", NeonTheme.MUTED)
			panel.add_theme_stylebox_override("panel", _card_style(false, false))
			panel.modulate = Color(0.82, 0.86, 0.92, 0.85)
			fill_style.bg_color = NeonTheme.LIME
			sorted_maxed.append(panel)
		else:
			buy_button.text = "Buy $%.0f" % float(info["cost"]) if fmod(float(info["cost"]), 1.0) < 0.01 else "Buy $%.2f" % float(info["cost"])
			buy_button.disabled = not can_buy
			buy_button.tooltip_text = str(info["reason"]) if not can_buy else "Buy %s." % str(info["name"])
			effect_label.add_theme_color_override("font_color", NeonTheme.LIME)
			panel.add_theme_stylebox_override("panel", _card_style(can_buy, false))
			panel.modulate = Color.WHITE
			fill_style.bg_color = NeonTheme.CYAN if can_buy else Color("#6366f1")
			_style_buy_button(buy_button, can_buy)
			if can_buy:
				sorted_ready.append(panel)
			else:
				sorted_waiting.append(panel)

	if current_category == "all" and rows_box != null:
		var order := 0
		for group_list in [sorted_ready, sorted_waiting, sorted_locked, sorted_maxed]:
			for node in group_list:
				rows_box.move_child(node, order)
				order += 1


func _card_style(affordable: bool, locked: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	if affordable:
		s.bg_color = Color(0.06, 0.14, 0.24, 0.95)
		s.border_color = Color(0.18, 0.85, 0.96, 0.85)
		s.set_border_width_all(1)
	elif locked:
		s.bg_color = Color(0.05, 0.055, 0.10, 0.72)
		s.border_color = Color(0.15, 0.17, 0.28, 0.65)
		s.set_border_width_all(1)
	else:
		s.bg_color = Color(0.075, 0.085, 0.16, 0.92)
		s.border_color = Color(0.20, 0.24, 0.42, 0.75)
		s.set_border_width_all(1)
	s.set_corner_radius_all(7)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _filter_style(active: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.07, 0.22, 0.34, 0.95) if active else Color(0.06, 0.07, 0.14, 0.85)
	s.border_color = NeonTheme.CYAN if active else Color(0.18, 0.22, 0.38, 0.75)
	s.set_border_width_all(1)
	s.set_corner_radius_all(5)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s


func _style_buy_button(btn: Button, affordable: bool) -> void:
	if affordable:
		var n := StyleBoxFlat.new()
		n.bg_color = Color(0.07, 0.32, 0.42, 0.98)
		n.border_color = NeonTheme.CYAN
		n.set_border_width_all(1)
		n.set_corner_radius_all(5)
		var h := n.duplicate() as StyleBoxFlat
		h.bg_color = Color(0.10, 0.44, 0.56, 1.0)
		btn.add_theme_stylebox_override("normal", n)
		btn.add_theme_stylebox_override("hover", h)
		btn.add_theme_color_override("font_color", Color("#ecfeff"))
	else:
		btn.remove_theme_stylebox_override("normal")
		btn.remove_theme_stylebox_override("hover")
		btn.remove_theme_color_override("font_color")


func _on_buy_pressed(upgrade_id: String) -> void:
	if controller == null:
		return
	controller.buy_upgrade(upgrade_id)
	refresh()
