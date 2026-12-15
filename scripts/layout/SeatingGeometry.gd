class_name SeatingGeometry
extends RefCounted

## Pure geometry helpers that place individual guests around venue objects.
## Coordinates use navigation cells, the same space as group positions.

const BAR_EDGE_MARGIN := 0.42
const TABLE_SEAT_MARGIN := 0.5
const TABLE_MARGIN_PER_EXTRA_SEAT := 0.05


static func bar_slot_count(bar: VenueObject) -> int:
	if bar == null:
		return 0
	return maxi(1, bar.capacity)


static func bar_slot_positions(bar: VenueObject) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if bar == null:
		return result
	var count := bar_slot_count(bar)
	var x0 := float(bar.cell.x) - BAR_EDGE_MARGIN
	var y0 := float(bar.cell.y) - BAR_EDGE_MARGIN
	var x1 := float(bar.cell.x + bar.footprint.x) + BAR_EDGE_MARGIN
	var y1 := float(bar.cell.y + bar.footprint.y) + BAR_EDGE_MARGIN
	var width := x1 - x0
	var height := y1 - y0
	var perimeter := 2.0 * (width + height)
	for i in count:
		var distance := (float(i) + 0.5) * perimeter / float(count)
		result.append(_perimeter_point(distance, x0, y0, x1, y1, width, height))
	return result


static func nearest_bar_slot_index(bar: VenueObject, point_cells: Vector2,
		slots_override: Array[Vector2] = []) -> int:
	var slots: Array[Vector2] = slots_override if not slots_override.is_empty() else bar_slot_positions(bar)
	if slots.is_empty():
		return -1
	var best_index := 0
	var best_distance := INF
	for i in slots.size():
		var distance := slots[i].distance_squared_to(point_cells)
		if distance < best_distance:
			best_distance = distance
			best_index = i
	return best_index


static func table_slot_positions(venue_object: VenueObject, total_persons: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if venue_object == null or total_persons <= 0:
		return result
	var count := maxi(1, total_persons)
	var margin := TABLE_SEAT_MARGIN + maxf(0.0, float(count - 6)) * TABLE_MARGIN_PER_EXTRA_SEAT
	var rx := float(venue_object.footprint.x) * 0.5 + margin
	var ry := float(venue_object.footprint.y) * 0.5 + margin
	var center := venue_object.center_cells()
	for i in count:
		# Start at the bottom edge and walk evenly around the table.
		var angle := TAU * float(i) / float(count) + PI * 0.5
		result.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return result


static func _perimeter_point(distance: float, x0: float, y0: float, x1: float, y1: float,
		width: float, height: float) -> Vector2:
	var d := fposmod(distance, 2.0 * (width + height))
	if d <= width:
		return Vector2(x0 + d, y0)
	d -= width
	if d <= height:
		return Vector2(x1, y0 + d)
	d -= height
	if d <= width:
		return Vector2(x1 - d, y1)
	d -= width
	return Vector2(x0, y1 - d)
