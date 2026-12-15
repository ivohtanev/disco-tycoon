class_name VenueObject
extends RefCounted

## A placed venue object (bar, table, VIP booth, DJ zone). Occupancy for
## tables is tracked in persons, while the bar tracks standing groups.

enum Type { BAR, TABLE, VIP, DJ }

const TYPE_NAMES := {
	Type.BAR: "Bar",
	Type.TABLE: "Table",
	Type.VIP: "VIP",
	Type.DJ: "DJ",
}

const KIND_NAMES := {
	Type.BAR: "bar",
	Type.TABLE: "table",
	Type.VIP: "vip",
	Type.DJ: "dj",
}

var id: int = 0
var type: int = Type.TABLE
var cell: Vector2i = Vector2i.ZERO
var footprint: Vector2i = Vector2i(2, 2)
var capacity: int = 0
var access_points: Array[Vector2i] = []
var group_ids: Array[int] = []
var occupied_persons: int = 0
var shared_assignments: int = 0


func type_name() -> String:
	return TYPE_NAMES.get(type, "Object")


func kind() -> String:
	return KIND_NAMES.get(type, "object")


func is_table() -> bool:
	return type == Type.TABLE or type == Type.VIP


func is_seating() -> bool:
	return type == Type.BAR or is_table()


func free_capacity() -> int:
	if type == Type.DJ:
		return 0
	return maxi(0, capacity - occupied_persons)


func is_full() -> bool:
	return free_capacity() <= 0


func cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for x in footprint.x:
		for y in footprint.y:
			result.append(cell + Vector2i(x, y))
	return result


func center_cells() -> Vector2:
	return Vector2(cell) + Vector2(footprint) * 0.5


func can_fit(persons: int) -> bool:
	return type != Type.DJ and free_capacity() >= persons


func add_group(group_id: int, persons: int) -> void:
	if not group_ids.has(group_id):
		group_ids.append(group_id)
		occupied_persons += persons
		if occupied_persons > 0 and group_ids.size() > 1:
			shared_assignments += 1


func remove_group(group_id: int, persons: int) -> void:
	if group_ids.has(group_id):
		group_ids.erase(group_id)
		occupied_persons = maxi(0, occupied_persons - persons)
