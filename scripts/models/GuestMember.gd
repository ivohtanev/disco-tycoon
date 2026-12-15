class_name GuestMember
extends RefCounted

## One individual guest inside a group. The group shares its budget and
## preferences, but every member walks its own path to its own seat slot.

var index: int = 0
var segment_id: String = ""
var position: Vector2 = Vector2.ZERO
var prev_position: Vector2 = Vector2.ZERO
var path: Array[Vector2i] = []
var path_index: int = 0
var target_position: Vector2 = Vector2.ZERO
var seat_slot: int = -1
var arrived: bool = false
var speed_factor: float = 1.0
var start_delay: float = 0.0
var stuck_time: float = 0.0
var travel_time: float = 0.0

# Independent payments once the person is seated.
var remaining_budget: float = 0.0
var paid_total: float = 0.0
var payment_timer: float = 0.0


func has_route() -> bool:
	return not path.is_empty() or seat_slot >= 0


func reset_route() -> void:
	path.clear()
	path_index = 0
	arrived = false
	start_delay = 0.0


static func hash01(a: int, b: int) -> float:
	# Deterministic per-member variation without touching the simulation RNG.
	return float(hash(Vector2i(a, b)) & 0x7fffffff) / 2147483647.0
