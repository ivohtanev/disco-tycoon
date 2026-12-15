class_name GuestGroup
extends RefCounted

## One incoming guest group. The group keeps its shared budget and
## preferences while individual members are rendered as separate dots.

enum State {
	WALKING_IN,
	WAITING_FOR_SEAT,
	WALKING_TO_SEAT,
	SEATED,
	STANDING_AT_BAR,
	LEAVING,
	DEPARTED,
	REFUSED,
}

const STATE_NAMES := {
	State.WALKING_IN: "Walking in",
	State.WAITING_FOR_SEAT: "Waiting for seat",
	State.WALKING_TO_SEAT: "Walking to seat",
	State.SEATED: "Seated",
	State.STANDING_AT_BAR: "Standing at bar",
	State.LEAVING: "Leaving",
	State.DEPARTED: "Departed",
	State.REFUSED: "Refused",
}

var id: int = 0
var segment_id: String = ""
var size: int = 1
var budget_per_person: float = 0.0
var remaining_budget: float = 0.0
var preferences: Dictionary = {"bar": 0.5, "table": 0.5, "vip": 0.5}
var wealth_norm: float = 0.0
var share_willing: bool = false
var patience_total: float = 0.0
var patience_remaining: float = 0.0
var stay_total: float = 0.0
var stay_remaining: float = 0.0
var satisfaction: float = 1.0
var state: int = State.WALKING_IN
var seat_object_id: int = -1
var seat_kind: String = ""
var seat_access_point: Vector2i = Vector2i(-1, -1)
var bar_slot_indices: Array[int] = []
var table_slot_indices: Array[int] = []
var members: Array[GuestMember] = []
var slot_index: int = -1
var seat_target_position: Vector2 = Vector2.ZERO
var created_at: float = 0.0
var seated_at: float = -1.0
var wait_started_at: float = -1.0
var total_wait_time: float = 0.0
var next_patience_check: float = 0.0
var active_orders: Array[int] = []
var next_order_in: float = 0.0
var times_ordered: int = 0
var happy_departure: bool = true
var special: bool = false
var last_decision: Dictionary = {}
var is_shared_table: bool = false

# Rendering and movement (positions are expressed in navigation cells).
var position: Vector2 = Vector2.ZERO
var prev_position: Vector2 = Vector2.ZERO
var path: Array[Vector2i] = []
var path_index: int = 0
var speed_cells_per_sec: float = 1.8
var blocked_path: bool = false


func state_name() -> String:
	return STATE_NAMES.get(state, "Unknown")


func persons() -> int:
	return size


func ensure_members(default_segment_id: String = "") -> void:
	if members.size() == size:
		return
	var previous := members.duplicate()
	members.clear()
	var fallback := default_segment_id if not default_segment_id.is_empty() else segment_id
	for i in size:
		var member: GuestMember = previous[i] if i < previous.size() else GuestMember.new()
		member.index = i
		if member.segment_id.is_empty():
			member.segment_id = fallback
		if member.position == Vector2.ZERO:
			member.position = position
			member.prev_position = position
		members.append(member)


func member_segment_id(member_index: int) -> String:
	if member_index >= 0 and member_index < members.size():
		return members[member_index].segment_id
	return segment_id


func has_active_members() -> bool:
	if members.size() != size:
		return false
	for member in members:
		if member.has_route():
			return true
	return false


func all_members_arrived() -> bool:
	if members.size() != size:
		return true
	for member in members:
		if not member.arrived:
			return false
	return true


func member_positions() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for member in members:
		result.append(member.position)
	return result


func is_inside() -> bool:
	return state != State.DEPARTED and state != State.REFUSED


func is_waiting() -> bool:
	return state == State.WAITING_FOR_SEAT


func is_seated() -> bool:
	return state == State.SEATED or state == State.STANDING_AT_BAR


func has_pending_order(orders: Dictionary) -> bool:
	for order_id in active_orders:
		if orders.has(order_id):
			var order: Order = orders[order_id]
			if order.is_open():
				return true
	return false


func cancel_all_orders(orders: Dictionary) -> void:
	for order_id in active_orders:
		if orders.has(order_id):
			var order: Order = orders[order_id]
			if order.is_open():
				order.state = Order.State.CANCELLED
	active_orders.clear()
