class_name GuestSegment
extends RefCounted

## Data-driven guest segment definition. Segment behaviour is fully
## described by configuration; adding a segment does not require code
## changes.

var id: String = ""
var display_name: String = ""
var color: Color = Color(0.58, 0.64, 0.71)
var budget_mean: float = 50.0
var weight_low_pop: float = 10.0
var weight_high_pop: float = 10.0
var stay_min_min: float = 5.0
var stay_max_min: float = 10.0
var stay_multiplier: float = 1.0
var patience_min_sec: float = 180.0
var patience_max_sec: float = 300.0
var bar_pref: float = 0.5
var table_pref: float = 0.5
var vip_pref: float = 0.5
var special: bool = false


static func from_dict(data: Dictionary) -> GuestSegment:
	var segment := GuestSegment.new()
	segment.id = str(data.get("id", ""))
	segment.display_name = str(data.get("name", segment.id))
	segment.color = Color.from_string(str(data.get("color", "#94a3b8")), Color("#94a3b8"))
	segment.budget_mean = float(data.get("budget_mean", 50.0))
	segment.weight_low_pop = float(data.get("weight_low_pop", 10.0))
	segment.weight_high_pop = float(data.get("weight_high_pop", 10.0))
	segment.stay_min_min = float(data.get("stay_min_min", 5.0))
	segment.stay_max_min = float(data.get("stay_max_min", 10.0))
	segment.stay_multiplier = maxf(0.05, float(data.get("stay_multiplier", 1.0)))
	segment.patience_min_sec = float(data.get("patience_min_sec", 180.0))
	segment.patience_max_sec = float(data.get("patience_max_sec", 300.0))
	segment.bar_pref = float(data.get("bar_pref", 0.5))
	segment.table_pref = float(data.get("table_pref", 0.5))
	segment.vip_pref = float(data.get("vip_pref", 0.5))
	segment.special = bool(data.get("special", false))
	return segment


func get_preference(kind: String) -> float:
	match kind:
		"bar":
			return bar_pref
		"table":
			return table_pref
		"vip":
			return vip_pref
	return 0.5
