class_name UpgradesPanel
extends Control

## Player-facing progression UI for the first playable slice. It only
## displays ProgressionManager data and forwards buy clicks; all pricing
## and static placement decisions live in ProgressionManager.

var controller: Node
var cash_label: Label
var hint_label: Label
var rows_box: VBoxContainer
var rows: Dictionary[String, Dictionary] = {}
var refresh_timer: Timer
const REFRESH_INTERVAL := 0.25


func _ready() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	margin.add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	vbox.add_child(header_row)

	var title := Label.new()
	title.text = "UPGRADES"
	title.add_theme_font_size_override("font_size", 13)
	header_row.add_child(title)

	cash_label = Label.new()
	cash_label.add_theme_font_size_override("font_size", 12)
	cash_label.modulate = Color(0.55, 1.0, 0.65)
	header_row.add_child(cash_label)

	hint_label = Label.new()
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.modulate = Color(0.75, 0.82, 0.9)
	hint_label.text = "Earn cash from bar orders, then buy furniture that is placed automatically at fixed spots."
	vbox.add_child(hint_label)

	rows_box = VBoxContainer.new()
	rows_box.add_theme_constant_override("separation", 3)
	rows_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(rows_box)

	refresh_timer = Timer.new()
	refresh_timer.wait_time = REFRESH_INTERVAL
	refresh_timer.timeout.connect(refresh)
	add_child(refresh_timer)
	refresh_timer.start()


func setup(developer_controller: Node) -> void:
	controller = developer_controller
	_build_rows()
	refresh()


func _build_rows() -> void:
	for child in rows_box.get_children():
		child.queue_free()
	rows.clear()
	if controller == null:
		return
	var simulation: SimulationController = controller.get_simulation()
	if simulation == null or simulation.progression == null:
		return
	for upgrade in simulation.progression.get_upgrades():
		var upgrade_id := str(upgrade["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		rows_box.add_child(row)

		var text_box := VBoxContainer.new()
		text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_box.add_theme_constant_override("separation", 0)
		row.add_child(text_box)

		var name_label := Label.new()
		name_label.add_theme_font_size_override("font_size", 12)
		text_box.add_child(name_label)

		var description_label := Label.new()
		description_label.add_theme_font_size_override("font_size", 10)
		description_label.modulate = Color(0.72, 0.78, 0.86)
		text_box.add_child(description_label)

		var buy_button := Button.new()
		buy_button.custom_minimum_size = Vector2(150, 0)
		buy_button.add_theme_font_size_override("font_size", 11)
		buy_button.pressed.connect(func() -> void: _on_buy_pressed(upgrade_id))
		row.add_child(buy_button)

		rows[upgrade_id] = {
			"name": name_label,
			"description": description_label,
			"button": buy_button,
		}


func refresh() -> void:
	if controller == null:
		return
	var simulation: SimulationController = controller.get_simulation()
	if simulation == null or simulation.progression == null:
		return
	cash_label.text = "Cash: $%.2f" % simulation.state.money
	if simulation.layout.objects_of_type(VenueObject.Type.TABLE).is_empty():
		hint_label.text = "No tables yet: guests fill the bar, then leave when it is full. Earn cash to buy the first table."
	else:
		hint_label.text = "Tables are served by the waitress, who returns to the bar after every delivery. Buy more upgrades with earned cash."
	for upgrade in simulation.progression.get_upgrades():
		var upgrade_id := str(upgrade["id"])
		if not rows.has(upgrade_id):
			continue
		var row: Dictionary = rows[upgrade_id]
		var name_label: Label = row["name"]
		var description_label: Label = row["description"]
		var buy_button: Button = row["button"]
		name_label.text = "%s  (%d/%d)" % [
			str(upgrade["name"]), int(upgrade["level"]), int(upgrade["max_level"])]
		description_label.text = str(upgrade["description"])
		if bool(upgrade["maxed"]):
			buy_button.text = "Owned" if int(upgrade["level"]) > 0 else "Unavailable"
			buy_button.disabled = true
			buy_button.tooltip_text = str(upgrade["reason"])
		elif not bool(upgrade["slot_available"]):
			buy_button.text = "No slot"
			buy_button.disabled = true
			buy_button.tooltip_text = str(upgrade["reason"])
		else:
			buy_button.text = "Buy $%.2f" % float(upgrade["cost"])
			buy_button.disabled = not bool(upgrade["can_buy"])
			buy_button.tooltip_text = str(upgrade["reason"]) if not bool(upgrade["can_buy"]) \
				else "Buy %s and place it at the next static slot." % str(upgrade["name"])


func _on_buy_pressed(upgrade_id: String) -> void:
	if controller == null:
		return
	controller.buy_upgrade(upgrade_id)
	refresh()
