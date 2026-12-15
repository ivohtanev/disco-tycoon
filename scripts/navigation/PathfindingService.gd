class_name PathfindingService
extends RefCounted

## Small wrapper around AStarGrid2D with handling for unreachable targets.

var venue_grid: VenueGrid


func _init(grid: VenueGrid) -> void:
	venue_grid = grid


func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if venue_grid == null:
		return result
	var start := venue_grid.nearest_walkable(from)
	var goal := venue_grid.nearest_walkable(to)
	if start == Vector2i(-1, -1) or goal == Vector2i(-1, -1):
		return result
	if start == goal:
		result.append(goal)
		return result
	var raw: Array[Vector2i] = venue_grid.astar.get_id_path(start, goal)
	for cell in raw:
		result.append(cell)
	return result


func path_to_object(from: Vector2i, venue_object: VenueObject) -> Dictionary:
	var best_path: Array[Vector2i] = []
	var best_target := Vector2i(-1, -1)
	for access_point in venue_object.access_points:
		var path := find_path(from, access_point)
		if path.is_empty():
			continue
		if best_path.is_empty() or path.size() < best_path.size():
			best_path = path
			best_target = access_point
	if best_path.is_empty():
		for access_point in venue_object.access_points:
			var fallback := find_path(from, venue_grid.nearest_walkable(access_point, 3))
			if not fallback.is_empty():
				best_path = fallback
				best_target = fallback[fallback.size() - 1]
				break
	return {
		"path": best_path,
		"target": best_target,
		"length": best_path.size(),
		"reachable": not best_path.is_empty(),
	}


func is_reachable(from: Vector2i, to: Vector2i) -> bool:
	return not find_path(from, to).is_empty()


func path_distance(from: Vector2i, to: Vector2i) -> int:
	var path := find_path(from, to)
	if path.is_empty():
		return 9999
	return path.size()
