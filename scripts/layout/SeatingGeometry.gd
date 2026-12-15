class_name SeatingGeometry
extends RefCounted

## Pure geometry helpers that place individual guests around venue objects.
## Coordinates use navigation cells, the same space as group positions.
## Slots are distributed by equal arc length so neighbours are evenly spaced.

const BAR_EDGE_MARGIN := 0.42
const TABLE_SEAT_MARGIN := 0.5
const TABLE_MARGIN_PER_EXTRA_SEAT := 0.05
const ELLIPSE_SAMPLES := 192

static var _ellipse_cache: Dictionary[Vector2, Curve2D] = {}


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
	var start := width + height + width * 0.5
	for i in count:
		# Start at the front centre so the ring looks centred on the bar.
		var distance := start + float(i) * perimeter / float(count)
		result.append(_perimeter_point(distance, x0, y0, x1, y1, width, height))
	return result


static func nearest_bar_slot_index(bar: VenueObject, point_cells: Vector2,
		slots_override: Array[Vector2] = []) -> int:
	var slots: Array[Vector2] = slots_override if not slots_override.is_empty() else bar_slot_positions(bar)
	return nearest_slot_index(slots, point_cells)


static func nearest_slot_index(slots: Array[Vector2], point_cells: Vector2) -> int:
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


static func pick_ring_slots(slot_count: int, used_indices: Dictionary, anchor: int,
		needed: int) -> Array[int]:
	# Choose free slots closest to the anchor, then forward along the ring so a
	# group occupies adjacent places instead of scattering around the object.
	var chosen: Array[int] = []
	if slot_count <= 0 or needed <= 0:
		return chosen
	var free: Array[int] = []
	for i in slot_count:
		if not used_indices.has(i):
			free.append(i)
	if free.is_empty():
		return chosen
	var wrapped_anchor := posmod(anchor, slot_count)
	free.sort_custom(func(a: int, b: int) -> bool:
		var da := _ring_distance(a, wrapped_anchor, slot_count)
		var db := _ring_distance(b, wrapped_anchor, slot_count)
		if da != db:
			return da < db
		return posmod(a - wrapped_anchor, slot_count) < posmod(b - wrapped_anchor, slot_count)
	)
	for i in mini(needed, free.size()):
		chosen.append(free[i])
	chosen.sort()
	return chosen


static func table_slot_positions(venue_object: VenueObject, total_persons: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if venue_object == null or total_persons <= 0:
		return result
	var count := maxi(1, total_persons)
	var margin := TABLE_SEAT_MARGIN + maxf(0.0, float(count - 6)) * TABLE_MARGIN_PER_EXTRA_SEAT
	var rx := float(venue_object.footprint.x) * 0.5 + margin
	var ry := float(venue_object.footprint.y) * 0.5 + margin
	var center := venue_object.center_cells()
	var perimeter := _ellipse_perimeter(rx, ry)
	for i in count:
		# Start at the bottom of the table and walk by equal arc length.
		var arc := fposmod(perimeter * 0.25 + float(i) * perimeter / float(count), perimeter)
		var angle := _ellipse_angle_at_arc(rx, ry, arc)
		result.append(center + Vector2.from_angle(angle) * Vector2(rx, ry))
	return result


static func formation_offsets(count: int, spacing: float = 0.55, row_offset: float = 0.0) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if count <= 0:
		return result
	var columns := mini(3, count)
	for i in count:
		var column := i % columns
		var row := i / columns
		result.append(Vector2((float(column) - float(columns - 1) * 0.5) * spacing,
			float(row) * spacing + row_offset))
	return result


static func _ring_distance(a: int, anchor: int, count: int) -> int:
	var raw := absi(a - anchor)
	return mini(raw, count - raw)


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


static func _ellipse_curve(rx: float, ry: float) -> Curve2D:
	var key := Vector2(rx, ry)
	if _ellipse_cache.has(key):
		return _ellipse_cache[key]
	var curve := Curve2D.new()
	curve.bake_interval = 0.05
	for k in ELLIPSE_SAMPLES:
		var angle := TAU * float(k) / float(ELLIPSE_SAMPLES)
		curve.add_point(Vector2.from_angle(angle) * key)
	curve.add_point(curve.get_point_position(0))
	_ellipse_cache[key] = curve
	return curve


static func _ellipse_perimeter(rx: float, ry: float) -> float:
	return _ellipse_curve(rx, ry).get_baked_length()


static func _ellipse_angle_at_arc(rx: float, ry: float, target_arc: float) -> float:
	var curve := _ellipse_curve(rx, ry)
	var perimeter := curve.get_baked_length()
	if perimeter <= 0.000001:
		return 0.0
	var point := curve.sample_baked(fposmod(target_arc, perimeter))
	return Vector2(point.x / maxf(rx, 0.0001), point.y / maxf(ry, 0.0001)).angle()
