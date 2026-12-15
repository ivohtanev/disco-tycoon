class_name SimulationState
extends RefCounted

## All mutable runtime data produced by the simulation. UI and renderer
## read this object; they never own or mutate simulation decisions.

var sim_time: float = 0.0
var money: float = 0.0
var total_revenue: float = 0.0
var popularity: float = 10.0
var popularity_last_delta: float = 0.0
var popularity_last_reason: String = ""

var groups: Dictionary = {}
var orders: Dictionary = {}
var waitresses: Dictionary = {}
var counters: Dictionary = {}
var markers: Array[Dictionary] = []
var revenue_events: Array[Dictionary] = []
var stats_snapshot: Dictionary = {}
var selection: Dictionary = {}

var next_group_id: int = 1
var next_order_id: int = 1
var next_waitress_id: int = 1

var negative_popularity_streak: int = 0
var last_telemetry_at: float = -1.0


func reset() -> void:
	sim_time = 0.0
	money = 0.0
	total_revenue = 0.0
	popularity = 10.0
	popularity_last_delta = 0.0
	popularity_last_reason = ""
	groups.clear()
	orders.clear()
	waitresses.clear()
	counters.clear()
	markers.clear()
	revenue_events.clear()
	stats_snapshot.clear()
	selection.clear()
	next_group_id = 1
	next_order_id = 1
	next_waitress_id = 1
	negative_popularity_streak = 0
	last_telemetry_at = -1.0


func counter(key: String) -> float:
	return float(counters.get(key, 0.0))


func add_counter(key: String, amount: float = 1.0) -> void:
	counters[key] = counter(key) + amount


func set_counter(key: String, value: float) -> void:
	counters[key] = value


func active_groups() -> Array[GuestGroup]:
	var result: Array[GuestGroup] = []
	for group in groups.values():
		var guest_group: GuestGroup = group
		if guest_group.is_inside():
			result.append(guest_group)
	return result


func active_persons() -> int:
	var total := 0
	for group in active_groups():
		total += group.size
	return total


func add_marker(group_id: int, position: Vector2, text: String, duration: float,
		style: String = "feedback") -> void:
	markers.append({
		"group_id": group_id,
		"position": position,
		"text": text,
		"style": style,
		"ttl": duration,
		"max_ttl": duration,
	})


func add_revenue_marker(group_id: int, position: Vector2, amount: float, duration: float) -> void:
	if amount <= 0.0:
		return
	# A batch delivery can pay several orders for the same group in one tick;
	# merge them into one popup and refresh its lifetime.
	for marker in markers:
		if str(marker.get("style", "")) != "revenue" or int(marker.get("group_id", -1)) != group_id:
			continue
		marker["amount"] = float(marker.get("amount", 0.0)) + amount
		marker["text"] = "+$%.2f" % float(marker["amount"])
		marker["position"] = position
		marker["ttl"] = duration
		marker["max_ttl"] = duration
		return
	markers.append({
		"group_id": group_id,
		"position": position,
		"amount": amount,
		"text": "+$%.2f" % amount,
		"style": "revenue",
		"ttl": duration,
		"max_ttl": duration,
	})


func tick_markers(delta: float) -> void:
	var remaining: Array[Dictionary] = []
	for marker in markers:
		var ttl: float = float(marker["ttl"]) - delta
		if ttl > 0.0:
			marker["ttl"] = ttl
			remaining.append(marker)
	markers = remaining


func record_revenue(amount: float, reason: String) -> void:
	money += amount
	total_revenue += amount
	revenue_events.append({"time": sim_time, "amount": amount, "reason": reason})


func revenue_since(since_time: float) -> float:
	var total := 0.0
	for event in revenue_events:
		if float(event["time"]) >= since_time:
			total += float(event["amount"])
	return total
