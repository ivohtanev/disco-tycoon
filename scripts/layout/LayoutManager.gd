class_name LayoutManager
extends RefCounted

## Owns the venue layout (bar, tables, VIP booths, DJ zone, entrance) and
## keeps the navigation grid in sync. All placement validation lives here.

signal layout_changed()
signal layout_rejected(reason: String)

const LAYOUT_VERSION := 1
const FOOTPRINTS := {
	VenueObject.Type.BAR: Vector2i(5, 2),
	VenueObject.Type.TABLE: Vector2i(2, 2),
	VenueObject.Type.VIP: Vector2i(3, 2),
	VenueObject.Type.DJ: Vector2i(2, 2),
}

var config: ConfigManager
var venue_grid: VenueGrid
var pathfinding: PathfindingService
var objects: Array[VenueObject] = []
var _objects_by_id: Dictionary[int, VenueObject] = {}
var _objects_by_cell: Dictionary[Vector2i, VenueObject] = {}
var entrance: Vector2i = Vector2i(17, 19)
var next_object_id: int = 1
var width: int = 34
var height: int = 20
var cell_size_px: int = 32
var diagonal_movement: bool = true
var obstacle_clearance: int = 1


func _init(config_manager: ConfigManager) -> void:
	config = config_manager
	apply_config_dimensions()
	rebuild()


func apply_config_dimensions() -> void:
	width = config.get_int("venue_width_cells")
	height = config.get_int("venue_height_cells")
	cell_size_px = config.get_int("grid_cell_size_px")
	diagonal_movement = config.get_bool("allow_diagonal_movement")
	obstacle_clearance = config.get_int("obstacle_clearance_cells")
	if entrance.x >= width or entrance.y >= height:
		entrance = Vector2i(width / 2, height - 1)


func rebuild() -> void:
	apply_config_dimensions()
	objects.assign(objects.filter(func(venue_object: VenueObject) -> bool:
		return _footprint_in_bounds(venue_object.cell, venue_object.footprint)))
	_rebuild_object_index()
	_update_capacities()
	_rebuild_navigation()
	layout_changed.emit()


func _rebuild_object_index() -> void:
	_objects_by_id.clear()
	_objects_by_cell.clear()
	for venue_object in objects:
		_objects_by_id[venue_object.id] = venue_object
		for cell in venue_object.cells():
			_objects_by_cell[cell] = venue_object


func _rebuild_navigation() -> void:
	venue_grid = VenueGrid.new()
	venue_grid.setup(width, height, cell_size_px, diagonal_movement)
	pathfinding = PathfindingService.new(venue_grid)

	var occupied: Dictionary = {}
	for venue_object in objects:
		for cell in venue_object.cells():
			occupied[cell] = venue_object.id
			venue_grid.set_blocked_cell(cell, true)

	if obstacle_clearance > 0:
		for venue_object in objects:
			for cell in _ring_cells(venue_object, obstacle_clearance):
				if occupied.has(cell):
					continue
				venue_grid.set_blocked_cell(cell, true)

	_refresh_access_points()

	# Access points and the entrance always remain walkable, unless another
	# footprint occupies the cell.
	for venue_object in objects:
		for access_point in venue_object.access_points:
			if not occupied.has(access_point):
				venue_grid.set_blocked_cell(access_point, false)
	if not occupied.has(entrance):
		venue_grid.set_blocked_cell(entrance, false)


func _ring_cells(venue_object: VenueObject, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var footprint_rect := Rect2i(venue_object.cell, venue_object.footprint)
	var ring := footprint_rect.grow(radius)
	for x in range(ring.position.x, ring.end.x):
		for y in range(ring.position.y, ring.end.y):
			var cell := Vector2i(x, y)
			if not venue_grid.is_inside(cell):
				continue
			if footprint_rect.has_point(cell):
				continue
			result.append(cell)
	return result


func _refresh_access_points() -> void:
	var occupied: Dictionary = {}
	for venue_object in objects:
		for cell in venue_object.cells():
			occupied[cell] = true
	for venue_object in objects:
		var points: Array[Vector2i] = []
		for cell in _ring_cells(venue_object, 1):
			if occupied.has(cell):
				continue
			points.append(cell)
		# Stable ordering makes decisions reproducible and renderer predictable.
		points.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			if a.y == b.y:
				return a.x < b.x
			return a.y < b.y
		)
		venue_object.access_points = points


func _update_capacities() -> void:
	for venue_object in objects:
		match venue_object.type:
			VenueObject.Type.BAR:
				venue_object.capacity = config.get_int("bar_standing_capacity")
			VenueObject.Type.TABLE:
				venue_object.capacity = config.get_int("table_capacity")
			VenueObject.Type.VIP:
				venue_object.capacity = config.get_int("vip_capacity")
			_:
				venue_object.capacity = 0


func apply_live_capacities() -> void:
	_update_capacities()
	layout_changed.emit()


func default_footprint(type: int) -> Vector2i:
	return FOOTPRINTS.get(type, Vector2i(2, 2))


func add_object(type: int, cell: Vector2i, footprint: Vector2i = Vector2i.ZERO) -> Dictionary:
	if footprint == Vector2i.ZERO:
		footprint = default_footprint(type)
	var validation := _validate_placement(type, cell, footprint, -1)
	if not validation["ok"]:
		layout_rejected.emit(validation["error"])
		return validation
	var venue_object := VenueObject.new()
	venue_object.id = next_object_id
	next_object_id += 1
	venue_object.type = type
	venue_object.cell = cell
	venue_object.footprint = footprint
	objects.append(venue_object)
	rebuild()
	return {"ok": true, "object": venue_object, "error": ""}


func move_object(object_id: int, new_cell: Vector2i) -> Dictionary:
	var venue_object := find_object(object_id)
	if venue_object == null:
		return {"ok": false, "error": "Object not found."}
	var validation := _validate_placement(venue_object.type, new_cell, venue_object.footprint, object_id)
	if not validation["ok"]:
		layout_rejected.emit(validation["error"])
		return validation
	venue_object.cell = new_cell
	rebuild()
	return {"ok": true, "object": venue_object, "error": ""}


func resize_object(object_id: int, footprint: Vector2i) -> Dictionary:
	var venue_object := find_object(object_id)
	if venue_object == null:
		return {"ok": false, "error": "Object not found."}
	footprint = Vector2i(maxi(1, footprint.x), maxi(1, footprint.y))
	var validation := _validate_placement(venue_object.type, venue_object.cell, footprint, object_id)
	if not validation["ok"]:
		layout_rejected.emit(validation["error"])
		return validation
	venue_object.footprint = footprint
	rebuild()
	return {"ok": true, "object": venue_object, "error": ""}


func remove_object(object_id: int, emit_change: bool = true) -> bool:
	for i in objects.size():
		if objects[i].id == object_id:
			objects.remove_at(i)
			if emit_change:
				rebuild()
			return true
	return false


func remove_all() -> void:
	objects.clear()
	next_object_id = 1
	rebuild()


func set_entrance(cell: Vector2i) -> Dictionary:
	if not venue_grid.is_inside(cell):
		return {"ok": false, "error": "Entrance is outside the venue."}
	if object_at(cell) != null:
		return {"ok": false, "error": "Entrance cannot be inside a venue object."}
	entrance = cell
	_rebuild_navigation()
	layout_changed.emit()
	return {"ok": true, "error": ""}


func _validate_placement(type: int, cell: Vector2i, footprint: Vector2i, ignore_id: int) -> Dictionary:
	if not _footprint_in_bounds(cell, footprint):
		return {"ok": false, "error": "Object does not fit inside the venue."}
	if _footprint_contains(cell, footprint, entrance):
		return {"ok": false, "error": "Object would block the entrance."}
	if type == VenueObject.Type.BAR:
		for venue_object in objects:
			if venue_object.id != ignore_id and venue_object.type == VenueObject.Type.BAR:
				return {"ok": false, "error": "Only one bar can be placed."}
	if type == VenueObject.Type.DJ:
		for venue_object in objects:
			if venue_object.id != ignore_id and venue_object.type == VenueObject.Type.DJ:
				return {"ok": false, "error": "Only one DJ zone can be placed."}
	for venue_object in objects:
		if venue_object.id == ignore_id:
			continue
		if _footprints_overlap(cell, footprint, venue_object.cell, venue_object.footprint):
			return {"ok": false, "error": "Object overlaps %s #%d." % [venue_object.type_name(), venue_object.id]}
	return {"ok": true, "error": ""}


func _footprint_in_bounds(cell: Vector2i, footprint: Vector2i) -> bool:
	return Rect2i(Vector2i.ZERO, Vector2i(width, height)).encloses(Rect2i(cell, footprint))


func _footprints_overlap(a_cell: Vector2i, a_size: Vector2i, b_cell: Vector2i, b_size: Vector2i) -> bool:
	return Rect2i(a_cell, a_size).intersects(Rect2i(b_cell, b_size))


func _footprint_contains(cell: Vector2i, footprint: Vector2i, target: Vector2i) -> bool:
	return Rect2i(cell, footprint).has_point(target)


func object_at(cell: Vector2i) -> VenueObject:
	return _objects_by_cell.get(cell)


func find_object(object_id: int) -> VenueObject:
	return _objects_by_id.get(object_id)


func has_bar() -> bool:
	for venue_object in objects:
		if venue_object.type == VenueObject.Type.BAR:
			return true
	return false


func get_bar() -> VenueObject:
	for venue_object in objects:
		if venue_object.type == VenueObject.Type.BAR:
			return venue_object
	return null


func has_ordinary_table() -> bool:
	for venue_object in objects:
		if venue_object.type == VenueObject.Type.TABLE:
			return true
	return false


func has_vip() -> bool:
	for venue_object in objects:
		if venue_object.type == VenueObject.Type.VIP:
			return true
	return false


func has_dj_zone() -> bool:
	for venue_object in objects:
		if venue_object.type == VenueObject.Type.DJ:
			return true
	return false


func objects_of_type(type: int) -> Array[VenueObject]:
	var result: Array[VenueObject] = []
	for venue_object in objects:
		if venue_object.type == type:
			result.append(venue_object)
	return result


func reset_occupancy() -> void:
	for venue_object in objects:
		venue_object.group_ids.clear()
		venue_object.occupied_persons = 0
		venue_object.shared_assignments = 0


func default_entrance_cell() -> Vector2i:
	return Vector2i(width / 2, height - 1)


func to_dict() -> Dictionary:
	var object_data: Array[Dictionary] = []
	for venue_object in objects:
		object_data.append({
			"id": venue_object.id,
			"type": venue_object.type,
			"cell": [venue_object.cell.x, venue_object.cell.y],
			"footprint": [venue_object.footprint.x, venue_object.footprint.y],
			"capacity": venue_object.capacity,
		})
	return {
		"version": LAYOUT_VERSION,
		"width": width,
		"height": height,
		"entrance": [entrance.x, entrance.y],
		"objects": object_data,
	}


func from_dict(data: Dictionary) -> Dictionary:
	var warnings: Array[String] = []
	remove_all()
	width = config.get_int("venue_width_cells")
	height = config.get_int("venue_height_cells")
	cell_size_px = config.get_int("grid_cell_size_px")
	if data.get("entrance") is Array and (data["entrance"] as Array).size() >= 2:
		entrance = Vector2i(int(data["entrance"][0]), int(data["entrance"][1]))
	else:
		entrance = default_entrance_cell()
	if not venue_grid.is_inside(entrance):
		entrance = default_entrance_cell()
		warnings.append("Entrance was outside the venue; moved to default position.")

	if data.get("objects") is Array:
		var used_ids: Dictionary[int, bool] = {}
		for raw in data["objects"]:
			if not raw is Dictionary:
				warnings.append("Skipped invalid layout object.")
				continue
			var type_id := int(raw.get("type", VenueObject.Type.TABLE))
			if type_id < VenueObject.Type.BAR or type_id > VenueObject.Type.DJ:
				warnings.append("Skipped object with unknown type.")
				continue
			var cell_data: Variant = raw.get("cell", [0, 0])
			var footprint_data: Variant = raw.get("footprint", [])
			if not (cell_data is Array and (cell_data as Array).size() >= 2):
				warnings.append("Skipped object with invalid cell.")
				continue
			var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
			var footprint := default_footprint(type_id)
			if footprint_data is Array and (footprint_data as Array).size() >= 2:
				footprint = Vector2i(int(footprint_data[0]), int(footprint_data[1]))
			var validation := _validate_placement(type_id, cell, footprint, -1)
			if not validation["ok"]:
				warnings.append("Skipped %s at %s: %s" % [VenueObject.TYPE_NAMES[type_id], cell, validation["error"]])
				continue
			var venue_object := VenueObject.new()
			venue_object.id = int(raw.get("id", next_object_id))
			if used_ids.has(venue_object.id):
				venue_object.id = next_object_id
			used_ids[venue_object.id] = true
			next_object_id = maxi(next_object_id, venue_object.id + 1)
			venue_object.type = type_id
			venue_object.cell = cell
			venue_object.footprint = footprint
			objects.append(venue_object)
	rebuild()
	return {"ok": true, "warnings": warnings}


func centered_bar_cell() -> Vector2i:
	var footprint := default_footprint(VenueObject.Type.BAR)
	return Vector2i(
		maxi(0, (width - footprint.x) / 2),
		maxi(0, (height - footprint.y) / 2))


func can_place(type: int, cell: Vector2i, footprint: Vector2i = Vector2i.ZERO) -> bool:
	if footprint == Vector2i.ZERO:
		footprint = default_footprint(type)
	return bool(_validate_placement(type, cell, footprint, -1).get("ok", false))


func with_starting_layout() -> void:
	remove_all()
	entrance = default_entrance_cell()
	add_object(VenueObject.Type.BAR, centered_bar_cell())


func with_demo_layout() -> void:
	remove_all()
	entrance = default_entrance_cell()
	add_object(VenueObject.Type.BAR, Vector2i(2, 2))
	add_object(VenueObject.Type.TABLE, Vector2i(14, 5))
	add_object(VenueObject.Type.TABLE, Vector2i(18, 5))
	add_object(VenueObject.Type.TABLE, Vector2i(14, 10))
	add_object(VenueObject.Type.TABLE, Vector2i(18, 10))
	add_object(VenueObject.Type.VIP, Vector2i(24, 4))
	add_object(VenueObject.Type.VIP, Vector2i(24, 9))
	add_object(VenueObject.Type.DJ, Vector2i(9, 15))
