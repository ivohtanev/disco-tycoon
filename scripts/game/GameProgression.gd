class_name GameProgression
extends RefCounted

## Player-facing progression for the game mode. It owns upgrade levels,
## applies their effects to the central ConfigManager, places purchased
## furniture in the venue and exposes unified upgrade info for the shop UI.

signal changed()

const FURNITURE_IDS: Array[String] = ["table", "vip", "dj"]

var config: ConfigManager
var layout: LayoutManager
var state: SimulationState
var logger: DecisionLogger
var furniture: ProgressionManager
var levels: Dictionary = {}


func _init(config_manager: ConfigManager, layout_manager: LayoutManager, simulation_state: SimulationState,
		decision_logger: DecisionLogger) -> void:
	config = config_manager
	layout = layout_manager
	state = simulation_state
	logger = decision_logger
	furniture = ProgressionManager.new(config, layout, state, logger)


## Applies the game-mode baseline, clears every bought level and re-applies
## nothing else. Call after the layout has been cleared and before resetting
## the simulation.
func start_new_game() -> void:
	levels.clear()
	_apply_base_values()
	_sync_unlocks()
	changed.emit()


func _apply_base_values() -> void:
	config.set_value("starting_money", 25.0)
	config.set_value("base_preparation_time_sec", 12.0)
	config.set_value("order_spend_fraction_pct", 40.0)
	config.set_value("bar_speed_per_level_pct", 10.0)
	config.set_value("waitress_count", 0)
	config.set_value("dj_purchased", false)
	config.set_value("bartender_count", 1)
	config.set_value("bar_speed_level", 0)
	config.set_value("bar_standing_capacity", 10)
	config.set_value("menu_level", 0)
	config.set_value("order_value_multiplier", 1.0)
	config.set_value("additional_order_chance_pct", 20.0)
	config.set_value("table_capacity", 3)
	config.set_value("vip_capacity", 6)
	config.set_value("pickup_capacity", 1)
	config.set_value("delivery_capacity", 1)
	config.set_value("service_experience_level", 1)
	config.set_value("waitress_movement_speed_pct", 100.0)
	config.set_value("sound_system_level", 0)
	config.set_value("dj_equipment_level", 0)
	config.set_value("dj_experience_level", 0)
	config.set_value("available_soundtrack_count", 1)
	config.set_value("track_rotation_interval_min", 10.0)
	config.set_value("base_visit_probability_pct", 85.0)
	config.set_value("pop_loss_unhappy", -0.04)
	config.set_value("pop_gain_positive", 0.10)
	config.set_value("max_active_persons", 30)
	config.set_value("special_guest_chance_pct", 1.0)
	config.set_value("max_ordinary_tables", 6)
	config.set_value("max_vip_booths", 4)
	config.set_value("venue_width_cells", 26)
	config.set_value("venue_height_cells", 16)
	config.set_value("upgrade_table_cost", 60.0)
	config.set_value("upgrade_vip_cost", 300.0)
	config.set_value("upgrade_dj_cost", 400.0)
	config.set_value("upgrade_cost_growth", 1.6)


func get_level(upgrade_id: String) -> int:
	if FURNITURE_IDS.has(upgrade_id):
		var info := furniture.get_upgrade(upgrade_id)
		return int(info.get("level", 0))
	return int(levels.get(upgrade_id, 0))


func get_cost(upgrade_id: String) -> float:
	if FURNITURE_IDS.has(upgrade_id):
		return furniture.upgrade_cost(upgrade_id)
	return UpgradeCatalog.cost_for(upgrade_id, get_level(upgrade_id))


func get_max_level(upgrade_id: String) -> int:
	if FURNITURE_IDS.has(upgrade_id):
		var info := furniture.get_upgrade(upgrade_id)
		return int(info.get("max_level", 0))
	var definition := UpgradeCatalog.get_definition(upgrade_id)
	return int(definition.get("max_level", 0))


func is_unlocked(upgrade_id: String) -> bool:
	var definition := UpgradeCatalog.get_definition(upgrade_id)
	if definition.is_empty():
		return false
	var requirement := str(definition.get("requires", ""))
	match requirement:
		"":
			return true
		"service_unlock", "table":
			return layout.has_ordinary_table()
		"vip":
			return layout.has_vip()
		"dj":
			return config.get_bool("dj_purchased") or layout.has_dj_zone()
		_:
			return get_level(requirement) >= 1


func get_upgrade_info(upgrade_id: String) -> Dictionary:
	var definition := UpgradeCatalog.get_definition(upgrade_id)
	if definition.is_empty():
		return {}
	var level := get_level(upgrade_id)
	var max_level := get_max_level(upgrade_id)
	var cost := get_cost(upgrade_id)
	var unlocked := is_unlocked(upgrade_id)
	var maxed := max_level > 0 and level >= max_level
	var affordable := state.money + 0.0001 >= cost
	var reason := ""
	if not unlocked:
		reason = str(definition.get("requires_text", "Locked."))
	elif maxed:
		reason = "Maximum level reached."
	elif not affordable:
		reason = "Need $%.2f" % maxf(0.0, cost - state.money)
	return {
		"id": upgrade_id,
		"category": str(definition["category"]),
		"name": str(definition["name"]),
		"description": str(definition["description"]),
		"effect_text": str(definition.get("effect_text", "")),
		"level": level,
		"max_level": max_level,
		"cost": cost,
		"unlocked": unlocked,
		"affordable": affordable,
		"maxed": maxed,
		"can_buy": unlocked and not maxed and affordable,
		"reason": reason,
		"furniture": FURNITURE_IDS.has(upgrade_id),
	}


func buy(upgrade_id: String) -> Dictionary:
	var info := get_upgrade_info(upgrade_id)
	if info.is_empty():
		return {"ok": false, "error": "Unknown upgrade: %s" % upgrade_id}
	if not layout.has_bar():
		return {"ok": false, "error": "Place the bar before buying upgrades."}
	if not bool(info["unlocked"]):
		return {"ok": false, "error": str(info["reason"])}
	if bool(info["maxed"]):
		return {"ok": false, "error": "%s is already at its maximum." % str(info["name"])}
	if not bool(info["affordable"]):
		return {"ok": false, "error": "Not enough cash for %s ($%.2f needed)." % [
			str(info["name"]), float(info["cost"])]}
	var result := _buy_furniture(upgrade_id) if bool(info["furniture"]) else _buy_upgrade(upgrade_id)
	if bool(result.get("ok", false)):
		_sync_unlocks()
		changed.emit()
	return result


func _buy_upgrade(upgrade_id: String) -> Dictionary:
	var info := get_upgrade_info(upgrade_id)
	var cost := float(info["cost"])
	var level := int(info["level"]) + 1
	levels[upgrade_id] = level
	state.money = maxf(0.0, state.money - cost)
	_apply_effect(upgrade_id, level)
	logger.log("progression", "upgrade", 0, "Upgrade purchased: %s" % str(info["name"]), {
		"upgrade": upgrade_id,
		"level": level,
		"cost": cost,
		"money_left": state.money,
	})
	return {"ok": true, "error": "", "upgrade": upgrade_id, "level": level, "cost": cost}


func _buy_furniture(upgrade_id: String) -> Dictionary:
	var info := get_upgrade_info(upgrade_id)
	var object_type := _furniture_type(upgrade_id)
	var placement := _find_furniture_cell(upgrade_id, object_type)
	if not bool(placement.get("ok", false)):
		return {"ok": false, "error": str(placement.get("error", "No free space in the venue."))}
	var cost := float(info["cost"])
	var placed := layout.add_object(object_type, placement["cell"])
	if not bool(placed.get("ok", false)):
		return {"ok": false, "error": str(placed.get("error", "Placement failed."))}
	state.money = maxf(0.0, state.money - cost)
	if upgrade_id == "dj":
		config.set_value("dj_purchased", true)
	var venue_object: VenueObject = placed["object"]
	logger.log("progression", "upgrade", venue_object.id, "Furniture purchased: %s" % str(info["name"]), {
		"upgrade": upgrade_id,
		"cost": cost,
		"money_left": state.money,
		"cell": venue_object.cell,
	})
	return {"ok": true, "error": "", "object": venue_object, "upgrade": upgrade_id, "cost": cost}


func _furniture_type(upgrade_id: String) -> int:
	match upgrade_id:
		"table":
			return VenueObject.Type.TABLE
		"vip":
			return VenueObject.Type.VIP
		"dj":
			return VenueObject.Type.DJ
	return VenueObject.Type.TABLE


func _find_furniture_cell(upgrade_id: String, object_type: int) -> Dictionary:
	for slot in furniture.static_slots(upgrade_id):
		if layout.can_place(object_type, slot):
			return {"ok": true, "cell": slot}
	# The player may place the bar over a static slot, so fall back to any
	# free cell that keeps the venue walkable.
	for y in layout.height:
		for x in layout.width:
			var cell := Vector2i(x, y)
			if layout.can_place(object_type, cell):
				return {"ok": true, "cell": cell}
	return {"ok": false, "error": "No free space left for %s." % upgrade_id}


func next_goal() -> String:
	if not layout.has_ordinary_table():
		return "Buy your first table to unlock the waitress service."
	if not config.get_bool("dj_purchased"):
		return "Buy the DJ booth to unlock the music upgrades."
	if not layout.has_vip():
		return "Add a VIP booth for the wealthiest guests."
	if config.get_int("bartender_count") < 2:
		return "Hire a second bartender to serve the crowd faster."
	return "Keep upgrading: higher popularity brings richer guests."


func _sync_unlocks() -> void:
	# The first ordinary table unlocks the service and includes the first
	# waitress, so a bought table is never a useless purchase.
	if layout.has_ordinary_table() and int(levels.get("service_waitress", 0)) < 1:
		levels["service_waitress"] = 1
		_apply_effect("service_waitress", 1)
	if layout.has_dj_zone() and not config.get_bool("dj_purchased"):
		config.set_value("dj_purchased", true)


func _apply_effect(upgrade_id: String, level: int) -> void:
	match upgrade_id:
		"bar_bartenders":
			config.set_value("bartender_count", 1 + level)
		"bar_speed":
			config.set_value("bar_speed_level", level)
		"bar_capacity":
			config.set_value("bar_standing_capacity", 10 + level * 4)
		"menu_alcohol":
			config.set_value("order_value_multiplier", 1.0 + float(level) * 0.05)
		"menu_food":
			config.set_value("menu_level", level)
		"menu_cocktails":
			config.set_value("additional_order_chance_pct", 20.0 + float(level) * 3.0)
		"service_waitress":
			config.set_value("waitress_count", level)
		"service_pickup":
			config.set_value("pickup_capacity", 1 + level)
		"service_delivery":
			config.set_value("delivery_capacity", 1 + level)
		"service_experience":
			config.set_value("service_experience_level", 1 + level)
		"service_speed":
			config.set_value("waitress_movement_speed_pct", 100.0 + float(level) * 25.0)
		"table_capacity":
			config.set_value("table_capacity", 3 + level)
		"vip_capacity":
			config.set_value("vip_capacity", 6 + level * 2)
		"dj_sound":
			config.set_value("sound_system_level", level)
		"dj_equipment":
			config.set_value("dj_equipment_level", level)
		"dj_experience":
			config.set_value("dj_experience_level", level)
		"dj_library":
			config.set_value("available_soundtrack_count", 1 + level)
		"dj_rotation":
			config.set_value("track_rotation_interval_min", maxf(1.0, 10.0 - float(level) * 1.5))
		"promo_ads":
			config.set_value("base_visit_probability_pct", 85.0 + float(level) * 3.0)
		"promo_capacity":
			config.set_value("max_active_persons", 30 + level * 10)
		"promo_hype":
			config.set_value("special_guest_chance_pct", 1.0 + float(level))
		_:
			pass
