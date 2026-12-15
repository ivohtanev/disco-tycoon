class_name ProgressionManager
extends RefCounted

## First playable progression slice. A new run starts with a single bar
## placed in the middle of the venue. Furniture upgrades are bought with
## earned cash and are placed automatically at fixed static slots; the
## player never edits the layout by hand.

var config: ConfigManager
var layout: LayoutManager
var state: SimulationState
var logger: DecisionLogger

const UPGRADE_IDS: Array[String] = ["table", "vip", "dj"]

const UPGRADES := {
	"table": {
		"name": "Ordinary table",
		"description": "Adds a table where the waitress can serve seated guests.",
		"object_type": VenueObject.Type.TABLE,
		"cost_param": "upgrade_table_cost",
		"max_param": "max_ordinary_tables",
		"max_fixed": -1,
	},
	"vip": {
		"name": "VIP booth",
		"description": "Adds a VIP booth for wealthier guests with a high budget.",
		"object_type": VenueObject.Type.VIP,
		"cost_param": "upgrade_vip_cost",
		"max_param": "max_vip_booths",
		"max_fixed": -1,
	},
	"dj": {
		"name": "DJ booth",
		"description": "Adds the DJ booth and enables the DJ and soundtrack system.",
		"object_type": VenueObject.Type.DJ,
		"cost_param": "upgrade_dj_cost",
		"max_param": "",
		"max_fixed": 1,
	},
}


func _init(config_manager: ConfigManager, layout_manager: LayoutManager, simulation_state: SimulationState,
		decision_logger: DecisionLogger) -> void:
	config = config_manager
	layout = layout_manager
	state = simulation_state
	logger = decision_logger


func start_new_run() -> void:
	layout.remove_all()
	layout.set_entrance(layout.default_entrance_cell())
	layout.add_object(VenueObject.Type.BAR, layout.centered_bar_cell())
	if config.get_bool("dj_purchased"):
		config.set_value("dj_purchased", false)
	logger.log("progression", "venue", 0, "New run started: single centered bar", {
		"bar_cell": layout.get_bar().cell if layout.get_bar() != null else Vector2i(-1, -1),
	})


func sync_from_layout() -> void:
	# Ownership is derived from the layout so developer edits, purchases and
	# profile loads always agree on whether the DJ system is active.
	var has_dj := layout.has_dj_zone()
	if config.get_bool("dj_purchased") != has_dj:
		config.set_value("dj_purchased", has_dj)


func get_upgrade(upgrade_id: String) -> Dictionary:
	if not UPGRADES.has(upgrade_id):
		return {}
	var definition: Dictionary = UPGRADES[upgrade_id]
	var object_type: int = definition["object_type"]
	var level := layout.objects_of_type(object_type).size()
	var max_level := _max_level(upgrade_id)
	var cost := upgrade_cost(upgrade_id)
	var affordable := state.money + 0.0001 >= cost
	var slot_available := _has_free_slot(upgrade_id)
	var maxed := level >= max_level
	var reason := ""
	if maxed:
		reason = "Maximum owned"
	elif not slot_available:
		reason = "No free slot"
	elif not affordable:
		reason = "Need $%.2f" % maxf(0.0, cost - state.money)
	return {
		"id": upgrade_id,
		"name": definition["name"],
		"description": definition["description"],
		"level": level,
		"max_level": max_level,
		"cost": cost,
		"affordable": affordable,
		"slot_available": slot_available,
		"maxed": maxed,
		"can_buy": not maxed and affordable and slot_available,
		"reason": reason,
	}


func get_upgrades() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for upgrade_id in UPGRADE_IDS:
		result.append(get_upgrade(upgrade_id))
	return result


func upgrade_cost(upgrade_id: String) -> float:
	var definition := get_definition(upgrade_id)
	if definition.is_empty():
		return 0.0
	var base_cost := config.get_float(str(definition["cost_param"]))
	var multiplier := config.get_float("base_upgrade_cost_multiplier")
	var growth := config.get_float("upgrade_cost_growth")
	var level := layout.objects_of_type(int(definition["object_type"])).size()
	return snappedf(maxf(0.0, base_cost * multiplier * pow(growth, level)), 0.01)


func get_definition(upgrade_id: String) -> Dictionary:
	if not UPGRADES.has(upgrade_id):
		return {}
	return UPGRADES[upgrade_id]


func buy(upgrade_id: String) -> Dictionary:
	var info := get_upgrade(upgrade_id)
	if info.is_empty():
		return {"ok": false, "error": "Unknown upgrade: %s" % upgrade_id}
	if bool(info["maxed"]):
		return {"ok": false, "error": "%s is already at its maximum." % str(info["name"])}
	if not bool(info["slot_available"]):
		return {"ok": false, "error": "No free static slot for %s." % str(info["name"])}
	if not bool(info["affordable"]):
		return {"ok": false, "error": "Not enough cash for %s ($%.2f needed)." % [
			str(info["name"]), float(info["cost"])]}
	var placed := _place_at_static_slot(upgrade_id)
	if not bool(placed.get("ok", false)):
		return {"ok": false, "error": str(placed.get("error", "Placement failed."))}
	var cost := float(info["cost"])
	state.money = maxf(0.0, state.money - cost)
	var venue_object: VenueObject = placed["object"]
	if upgrade_id == "dj" and not config.get_bool("dj_purchased"):
		config.set_value("dj_purchased", true)
	logger.log("progression", "upgrade", venue_object.id, "Upgrade purchased: %s" % str(info["name"]), {
		"upgrade": upgrade_id,
		"cost": cost,
		"money_left": state.money,
		"cell": venue_object.cell,
	})
	return {
		"ok": true,
		"error": "",
		"object": venue_object,
		"cost": cost,
		"upgrade": upgrade_id,
	}


func _max_level(upgrade_id: String) -> int:
	var definition := get_definition(upgrade_id)
	if definition.is_empty():
		return 0
	var fixed := int(definition["max_fixed"])
	if fixed >= 0:
		return fixed
	var max_param := str(definition["max_param"])
	if max_param.is_empty():
		return 0
	return maxi(0, config.get_int(max_param))


func _has_free_slot(upgrade_id: String) -> bool:
	var definition := get_definition(upgrade_id)
	if definition.is_empty():
		return false
	var object_type: int = definition["object_type"]
	for slot in static_slots(upgrade_id):
		if layout.can_place(object_type, slot):
			return true
	return false


func _place_at_static_slot(upgrade_id: String) -> Dictionary:
	var definition := get_definition(upgrade_id)
	var object_type: int = definition["object_type"]
	var last_error := "No static slot defined for this upgrade."
	for slot in static_slots(upgrade_id):
		var result := layout.add_object(object_type, slot)
		if bool(result.get("ok", false)):
			return result
		last_error = str(result.get("error", last_error))
	return {"ok": false, "error": last_error}


func static_slots(upgrade_id: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var w := layout.width
	var h := layout.height
	match upgrade_id:
		"table":
			result.append(Vector2i(6, 4))
			result.append(Vector2i(w - 8, 4))
			result.append(Vector2i(6, h - 8))
			result.append(Vector2i(w - 8, h - 8))
		"vip":
			result.append(Vector2i(2, h / 2 - 1))
			result.append(Vector2i(w - 5, h / 2 - 1))
		"dj":
			result.append(Vector2i(w / 2 - 1, 1))
	return result
