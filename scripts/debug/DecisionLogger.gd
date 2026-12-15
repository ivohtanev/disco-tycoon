class_name DecisionLogger
extends RefCounted

## Bounded decision/event log with optional per-category filtering.

signal entry_added(entry: Dictionary)
signal log_reset()

const MAX_FORMAT_DEPTH := 2

var config: ConfigManager
var entries: Array[Dictionary] = []
var current_time: float = 0.0
var sequence: int = 0


func _init(config_manager: ConfigManager) -> void:
	config = config_manager


func set_time(sim_time: float) -> void:
	current_time = sim_time


func reset() -> void:
	entries.clear()
	current_time = 0.0
	sequence = 0
	log_reset.emit()


func log(category: String, entity_type: String, entity_id: int, message: String, data: Dictionary = {}) -> void:
	if config != null and not config.get_bool("log_enabled"):
		return
	sequence += 1
	var entry := {
		"seq": sequence,
		"time": current_time,
		"category": category,
		"entity_type": entity_type,
		"entity_id": entity_id,
		"message": message,
		"data": _compact(data),
	}
	entries.append(entry)
	var max_entries := 500
	if config != null:
		max_entries = config.get_int("log_max_entries")
	if entries.size() > max_entries:
		entries.assign(entries.slice(entries.size() - max_entries))
	entry_added.emit(entry)


func get_entries(category: String = "", entity_id: int = -1) -> Array[Dictionary]:
	if category.is_empty() and entity_id < 0:
		return entries.duplicate()
	var result: Array[Dictionary] = []
	for entry in entries:
		if not category.is_empty() and entry["category"] != category:
			continue
		if entity_id >= 0 and int(entry["entity_id"]) != entity_id:
			continue
		result.append(entry)
	return result


func get_categories() -> Array[String]:
	var result: Array[String] = []
	for entry in entries:
		var category: String = entry["category"]
		if not result.has(category):
			result.append(category)
	result.sort()
	return result


func format_entry(entry: Dictionary) -> String:
	var line := "[%s] %s #%d %s" % [
		format_time(float(entry["time"])),
		str(entry["entity_type"]),
		int(entry["entity_id"]),
		str(entry["message"]),
	]
	var data: Dictionary = entry["data"]
	if not data.is_empty():
		var parts: Array[String] = []
		for key in data.keys():
			parts.append("%s=%s" % [str(key), _format_value(data[key])])
		line += "  (" + ", ".join(parts) + ")"
	return line


func format_time(seconds: float) -> String:
	return SimulationClock.format_clock(seconds)


func _compact(data: Dictionary) -> Dictionary:
	var result := {}
	for key in data.keys():
		var value: Variant = data[key]
		if value is Vector2i or value is Vector2:
			result[key] = "(%s,%s)" % [int(value.x), int(value.y)]
		elif value is float:
			result[key] = snappedf(value, 0.01)
		else:
			result[key] = value
	return result


func _format_value(value: Variant) -> String:
	if value is float:
		return "%.2f" % value
	if value is Array:
		var parts: Array[String] = []
		for item in value:
			parts.append(str(item))
		return "[" + ", ".join(parts) + "]"
	if value is Dictionary:
		return str(value)
	return str(value)
