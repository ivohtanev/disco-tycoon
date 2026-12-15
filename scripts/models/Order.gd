class_name Order
extends RefCounted

## A drink/food order. Table orders travel through the waitress service
## loop; direct bar orders skip the waitress steps.

enum State {
	REQUESTED,
	QUEUED,
	PREPARING,
	READY,
	PICKED_UP,
	DELIVERED,
	PAID,
	CANCELLED,
}

const STATE_NAMES := {
	State.REQUESTED: "Requested",
	State.QUEUED: "Queued",
	State.PREPARING: "Preparing",
	State.READY: "Ready",
	State.PICKED_UP: "Picked up",
	State.DELIVERED: "Delivered",
	State.PAID: "Paid",
	State.CANCELLED: "Cancelled",
}

var id: int = 0
var group_id: int = 0
var object_id: int = -1
var source: String = "table"
var value: float = 0.0
var state: int = State.REQUESTED
var prep_time: float = 0.0
var prep_remaining: float = 0.0
var created_at: float = 0.0
var ready_at: float = -1.0
var picked_up_at: float = -1.0
var delivered_at: float = -1.0
var waitress_id: int = -1
var bar_slot: int = -1
var queued_at: float = -1.0
var pickup_at: float = -1.0


func state_name() -> String:
	return STATE_NAMES.get(state, "Unknown")


func is_open() -> bool:
	return state != State.PAID and state != State.CANCELLED


func is_ready() -> bool:
	return state == State.READY


func total_wait(now: float) -> float:
	return maxf(0.0, now - created_at)
