class_name Waitress
extends RefCounted

## Waitress state machine data. One instance per hired waitress; upgrades
## are global and read from the configuration at decision time.

enum State {
	IDLE,
	SELECT_TASK,
	WALK_TO_TABLE,
	TAKE_ORDER,
	WALK_TO_BAR,
	REGISTER_ORDER,
	WAIT_FOR_READY,
	PICKUP_BATCH,
	DELIVER_BATCH,
	COLLECT_NEXT_ORDERS,
	BLOCKED,
}

const STATE_NAMES := {
	State.IDLE: "Idle",
	State.SELECT_TASK: "Select task",
	State.WALK_TO_TABLE: "Walk to table",
	State.TAKE_ORDER: "Take order",
	State.WALK_TO_BAR: "Walk to bar",
	State.REGISTER_ORDER: "Register order",
	State.WAIT_FOR_READY: "Wait for ready",
	State.PICKUP_BATCH: "Pickup batch",
	State.DELIVER_BATCH: "Deliver batch",
	State.COLLECT_NEXT_ORDERS: "Collect next orders",
	State.BLOCKED: "Blocked",
}

var id: int = 0
var state: int = State.IDLE
var position: Vector2 = Vector2.ZERO
var prev_position: Vector2 = Vector2.ZERO
var cell: Vector2i = Vector2i.ZERO
var idle_cell: Vector2i = Vector2i(-1, -1)
var path: Array[Vector2i] = []
var path_index: int = 0
var speed_cells_per_sec: float = 2.5
var target_object_id: int = -1
var target_order_id: int = -1
var bar_task_mode: String = ""
var timer: float = 0.0
var collecting_orders: Array[int] = []
var waiting_order_ids: Array[int] = []
var carrying: Array[int] = []
var delivered_tables: Array[int] = []
var blocked_reason: String = ""
var last_task_scores: Array[Dictionary] = []


func state_name() -> String:
	return STATE_NAMES.get(state, "Unknown")


func is_busy() -> bool:
	return state != State.IDLE and state != State.SELECT_TASK


func carry_count() -> int:
	return carrying.size()
