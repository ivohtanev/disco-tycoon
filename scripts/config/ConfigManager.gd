class_name ConfigManager
extends RefCounted

## Central runtime configuration store with schema validation, segment
## editing and profile persistence. Simulation code only reads values
## through this object (or through SimulationController helpers), so a
## developer can retune everything without restarting.

signal value_changed(id: String, value: Variant)
signal segments_changed()
signal config_reloaded()

const DEFAULT_CONFIG_PATH := "res://config/default_simulation_config.json"
const PROFILE_DIR := "user://developer_profiles"
const EXPORT_DIR := "user://exports"
const PROFILE_VERSION := 1
const CONFIG_EVENT_LIMIT := 200

var values: Dictionary = {}
var segments: Array[Dictionary] = []
var default_values: Dictionary = {}
var default_segments: Array[Dictionary] = []
var config_version: int = 1
var layout_snapshot: Dictionary = {}
var config_events: Array[Dictionary] = []
var last_error: String = ""


func _init() -> void:
	load_defaults()


func load_defaults() -> void:
	last_error = ""
	var text := ""
	if FileAccess.file_exists(DEFAULT_CONFIG_PATH):
		text = FileAccess.get_file_as_string(DEFAULT_CONFIG_PATH)
	if text.is_empty():
		last_error = "Default config file is missing: %s" % DEFAULT_CONFIG_PATH
		return
	var json := JSON.new()
	if json.parse(text) != OK:
		last_error = "Default config JSON error at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		return
	if not json.data is Dictionary:
		last_error = "Default config is not a JSON object."
		return
	var data: Dictionary = json.data
	var warnings: Array[String] = []
	_apply_data(data, true, warnings)
	default_values = values.duplicate(true)
	default_segments = _deep_copy_segments(segments)
	config_reloaded.emit()


func _apply_data(data: Dictionary, use_schema_defaults: bool, warnings: Array[String]) -> void:
	var incoming: Dictionary = {}
	if data.get("parameters") is Dictionary:
		incoming = data["parameters"]
	elif data.has("values") and data["values"] is Dictionary:
		incoming = data["values"]

	var new_values: Dictionary = {}
	for param in ConfigSchema.get_parameters():
		var id: String = param["id"]
		var raw: Variant = incoming.get(id, param["default"] if use_schema_defaults else null)
		if raw == null:
			warnings.append("Missing parameter '%s'; using schema default." % id)
			raw = param["default"]
		var coerced: Dictionary = _coerce_value(param, raw)
		if not coerced["ok"]:
			warnings.append("Invalid value for '%s': %s. Using default." % [id, coerced["error"]])
			coerced = _coerce_value(param, param["default"])
		new_values[id] = coerced["value"]

	values = new_values

	if data.get("segments") is Array and not (data["segments"] as Array).is_empty():
		var loaded_segments: Array[Dictionary] = []
		for raw_segment in data["segments"]:
			if not raw_segment is Dictionary:
				warnings.append("Skipped a non-dictionary guest segment.")
				continue
			var segment_result: Dictionary = _validate_segment(raw_segment)
			if segment_result["ok"]:
				loaded_segments.append(segment_result["segment"])
			else:
				warnings.append("Invalid guest segment: %s" % segment_result["error"])
		if loaded_segments.is_empty():
			segments = _deep_copy_segments(default_segments)
			warnings.append("No valid guest segments loaded; restored defaults.")
		else:
			segments = loaded_segments
	else:
		segments = _deep_copy_segments(default_segments)

	layout_snapshot = {}
	if data.get("layout") is Dictionary:
		layout_snapshot = (data["layout"] as Dictionary).duplicate(true)
	if data.has("version") and (data["version"] is float or data["version"] is int):
		config_version = int(data["version"])


func get_value(id: String) -> Variant:
	if values.has(id):
		return values[id]
	var param := ConfigSchema.get_param(id)
	if not param.is_empty():
		return param["default"]
	return null


func get_float(id: String) -> float:
	return float(get_value(id))


func get_int(id: String) -> int:
	return int(get_value(id))


func get_bool(id: String) -> bool:
	return bool(get_value(id))


func get_param_def(id: String) -> Dictionary:
	return ConfigSchema.get_param(id)


func get_param_defs(category_id: String) -> Array[Dictionary]:
	return ConfigSchema.get_category_params(category_id)


func set_value(id: String, value: Variant, log_change: bool = true) -> bool:
	var param := ConfigSchema.get_param(id)
	if param.is_empty():
		last_error = "Unknown config parameter: %s" % id
		push_warning(last_error)
		return false
	var old_value: Variant = values.get(id, param["default"])
	var coerced: Dictionary = _coerce_value(param, value)
	if not coerced["ok"]:
		last_error = "Invalid value for '%s': %s" % [id, coerced["error"]]
		push_warning(last_error)
		return false
	var new_value: Variant = coerced["value"]
	if _values_equal(old_value, new_value):
		values[id] = new_value
		return true
	values[id] = new_value
	if log_change:
		_log_config_event(id, old_value, new_value)
	value_changed.emit(id, new_value)
	return true


func reset_section(category_id: String) -> void:
	for param in ConfigSchema.get_category_params(category_id):
		var id: String = param["id"]
		values[id] = default_values.get(id, param["default"])
		value_changed.emit(id, values[id])
	if category_id == "segments":
		segments = _deep_copy_segments(default_segments)
		segments_changed.emit()


func reset_all() -> void:
	values = default_values.duplicate(true)
	segments = _deep_copy_segments(default_segments)
	layout_snapshot = {}
	for param in ConfigSchema.get_parameters():
		value_changed.emit(param["id"], values[param["id"]])
	segments_changed.emit()


func _coerce_value(param: Dictionary, raw: Variant) -> Dictionary:
	var type_id: String = param["type"]
	match type_id:
		"float":
			if not (raw is float or raw is int):
				return {"ok": false, "error": "expected a number", "value": 0.0}
			var f := float(raw)
			if is_nan(f) or is_inf(f):
				return {"ok": false, "error": "number is not finite", "value": 0.0}
			f = clampf(f, float(param["min"]), float(param["max"]))
			return {"ok": true, "value": f}
		"int":
			if not (raw is float or raw is int):
				return {"ok": false, "error": "expected an integer", "value": 0}
			var i := int(raw)
			i = clampi(i, int(param["min"]), int(param["max"]))
			return {"ok": true, "value": i}
		"bool":
			if raw is bool:
				return {"ok": true, "value": raw}
			if raw is int or raw is float:
				return {"ok": true, "value": float(raw) != 0.0}
			return {"ok": false, "error": "expected a boolean", "value": false}
		"enum":
			return {"ok": true, "value": str(raw)}
	return {"ok": false, "error": "unknown schema type '%s'" % type_id, "value": null}


func _values_equal(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		# Treat int and float comparisons numerically.
		if (a is int or a is float) and (b is int or b is float):
			return is_equal_approx(float(a), float(b))
		return false
	if a is float and b is float:
		return is_equal_approx(a, b)
	return a == b


# --- Guest segments ----------------------------------------------------------

func get_segments() -> Array[Dictionary]:
	return segments


func get_segment_by_id(segment_id: String) -> Dictionary:
	for segment in segments:
		if segment.get("id", "") == segment_id:
			return segment
	return {}


func set_segment_value(segment_id: String, key: String, value: Variant) -> bool:
	if not ConfigSchema.SEGMENT_KEYS.has(key):
		last_error = "Unknown segment key: %s" % key
		return false
	for i in segments.size():
		if segments[i].get("id", "") != segment_id:
			continue
		var candidate: Dictionary = segments[i].duplicate(true)
		if key == "id" or key == "name" or key == "color":
			candidate[key] = str(value)
		elif key == "special":
			candidate[key] = bool(value)
		else:
			if not (value is float or value is int):
				last_error = "Segment value '%s' must be numeric." % key
				return false
			candidate[key] = float(value)
		var validation: Dictionary = _validate_segment(candidate)
		if not validation["ok"]:
			last_error = validation["error"]
			return false
		segments[i] = validation["segment"]
		segments_changed.emit()
		return true
	last_error = "Unknown segment: %s" % segment_id
	return false


func add_segment() -> String:
	var base: Dictionary = default_segments[0].duplicate(true) if not default_segments.is_empty() else {}
	var index := segments.size() + 1
	var new_id := "segment_%d" % index
	while not get_segment_by_id(new_id).is_empty():
		index += 1
		new_id = "segment_%d" % index
	base["id"] = new_id
	base["name"] = "Segment %d" % index
	base["color"] = "#94a3b8"
	base["special"] = false
	base["weight_low_pop"] = 5.0
	base["weight_high_pop"] = 5.0
	segments.append(base)
	segments_changed.emit()
	return new_id


func remove_segment(segment_id: String) -> bool:
	if segments.size() <= 2:
		last_error = "At least two guest segments must remain."
		return false
	for i in segments.size():
		if segments[i].get("id", "") == segment_id:
			segments.remove_at(i)
			segments_changed.emit()
			return true
	return false


func _validate_segment(raw: Dictionary) -> Dictionary:
	var segment: Dictionary = {}
	var id := str(raw.get("id", "")).strip_edges()
	if id.is_empty():
		return {"ok": false, "error": "id is empty"}
	if not id.is_valid_ascii_identifier() and not _is_safe_id(id):
		return {"ok": false, "error": "id '%s' contains unsupported characters" % id}
	segment["id"] = id
	segment["name"] = str(raw.get("name", id))
	segment["color"] = _normalize_color(str(raw.get("color", "#94a3b8")))
	segment["special"] = bool(raw.get("special", false))

	var numeric_defaults := {
		"budget_mean": 50.0,
		"weight_low_pop": 10.0,
		"weight_high_pop": 10.0,
		"stay_min_min": 5.0,
		"stay_max_min": 10.0,
		"stay_multiplier": 1.0,
		"patience_min_sec": 180.0,
		"patience_max_sec": 300.0,
		"bar_pref": 0.5,
		"table_pref": 0.5,
		"vip_pref": 0.5,
	}
	for key in numeric_defaults.keys():
		var raw_value: Variant = raw.get(key, numeric_defaults[key])
		if not (raw_value is float or raw_value is int):
			return {"ok": false, "error": "'%s' must be numeric" % key}
		var value := float(raw_value)
		match key:
			"budget_mean":
				value = clampf(value, 1.0, 10000.0)
			"weight_low_pop", "weight_high_pop":
				value = clampf(value, 0.0, 100.0)
			"stay_min_min", "stay_max_min":
				value = clampf(value, 0.5, 180.0)
			"stay_multiplier":
				value = clampf(value, 0.05, 5.0)
			"patience_min_sec", "patience_max_sec":
				value = clampf(value, 15.0, 1800.0)
			_:
				value = clampf(value, 0.0, 1.0)
		segment[key] = value

	if segment["stay_max_min"] < segment["stay_min_min"]:
		segment["stay_max_min"] = segment["stay_min_min"]
	if segment["patience_max_sec"] < segment["patience_min_sec"]:
		segment["patience_max_sec"] = segment["patience_min_sec"]
	return {"ok": true, "segment": segment}


func _normalize_color(value: String) -> String:
	if Color.html_is_valid(value):
		return value
	return "#94a3b8"


func _is_safe_id(value: String) -> bool:
	var valid := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"
	for i in value.length():
		if not valid.contains(value[i]):
			return false
	return true


func _deep_copy_segments(source: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for segment in source:
		result.append(segment.duplicate(true))
	return result


# --- Config event log --------------------------------------------------------

func _log_config_event(id: String, old_value: Variant, new_value: Variant) -> void:
	config_events.append({
		"id": id,
		"old": old_value,
		"new": new_value,
		"at": Time.get_time_string_from_system(),
	})
	while config_events.size() > CONFIG_EVENT_LIMIT:
		config_events.pop_front()


# --- Profiles ----------------------------------------------------------------

func set_layout_snapshot(data: Dictionary) -> void:
	layout_snapshot = data.duplicate(true)


func get_layout_snapshot() -> Dictionary:
	return layout_snapshot.duplicate(true)


func sanitize_profile_name(profile_name: String) -> String:
	var clean := profile_name.strip_edges().validate_filename()
	if clean.is_empty():
		clean = "profile"
	return clean


func ensure_profile_dir() -> void:
	DirAccess.make_dir_recursive_absolute(PROFILE_DIR)
	DirAccess.make_dir_recursive_absolute(EXPORT_DIR)


func list_profiles() -> Array[String]:
	ensure_profile_dir()
	var result: Array[String] = []
	for file_name in DirAccess.get_files_at(PROFILE_DIR):
		if file_name.ends_with(".json"):
			result.append(file_name.get_basename())
	result.sort()
	return result


func build_profile_payload() -> Dictionary:
	return {
		"version": PROFILE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"parameters": values.duplicate(true),
		"segments": _deep_copy_segments(segments),
		"layout": layout_snapshot.duplicate(true),
	}


func save_profile(profile_name: String) -> Dictionary:
	var clean := sanitize_profile_name(profile_name)
	ensure_profile_dir()
	var path := PROFILE_DIR.path_join(clean + ".json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write profile: %s" % path}
	file.store_string(JSON.stringify(build_profile_payload(), "\t"))
	file.close()
	return {"ok": true, "path": path, "name": clean}


func load_profile(profile_name: String) -> Dictionary:
	var clean := sanitize_profile_name(profile_name)
	var path := PROFILE_DIR.path_join(clean + ".json")
	var warnings: Array[String] = []
	var result := _load_from_path(path, warnings)
	if result["ok"]:
		result["name"] = clean
	result["warnings"] = warnings
	return result


func export_profile_to(path: String) -> Dictionary:
	var target := path.strip_edges()
	if target.is_empty():
		return {"ok": false, "error": "Export path is empty."}
	if not target.begins_with("res://") and not target.begins_with("user://") and not target.begins_with("absolute:"):
		target = "user://" + target
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not write export file: %s" % target}
	file.store_string(JSON.stringify(build_profile_payload(), "\t"))
	file.close()
	return {"ok": true, "path": target}


func import_profile_from(path: String) -> Dictionary:
	var warnings: Array[String] = []
	var result := _load_from_path(path.strip_edges(), warnings)
	result["warnings"] = warnings
	return result


func _load_from_path(path: String, warnings: Array[String]) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {"ok": false, "error": "Profile file not found: %s" % path}
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "error": "Profile JSON error at %s line %d: %s" % [
			path, json.get_error_line(), json.get_error_message()]}
	if not json.data is Dictionary:
		return {"ok": false, "error": "Profile root is not a JSON object: %s" % path}
	var data: Dictionary = json.data
	var previous_values := values.duplicate(true)
	var previous_segments := _deep_copy_segments(segments)
	var previous_layout := layout_snapshot.duplicate(true)
	layout_snapshot = {}
	_apply_data(data, true, warnings)
	# Refresh dependent UI controls exactly once after a bulk load.
	for param in ConfigSchema.get_parameters():
		value_changed.emit(param["id"], values[param["id"]])
	segments_changed.emit()
	config_reloaded.emit()
	if values == previous_values and segments == previous_segments and layout_snapshot == previous_layout:
		warnings.append("Profile loaded without detected changes.")
	return {"ok": true, "path": path}
