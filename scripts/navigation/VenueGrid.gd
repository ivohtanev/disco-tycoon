class_name VenueGrid
extends RefCounted

## Grid representation of the venue. Owns the AStarGrid2D instance used
## for all guest and waitress navigation.

var width: int = 34
var height: int = 20
var cell_size_px: int = 32
var diagonal_movement: bool = true
var astar: AStarGrid2D
var blocked: Dictionary = {}


func setup(p_width: int, p_height: int, p_cell_size: int, p_diagonal: bool) -> void:
	width = maxi(4, p_width)
	height = maxi(4, p_height)
	cell_size_px = maxi(4, p_cell_size)
	diagonal_movement = p_diagonal
	blocked.clear()
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, width, height)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_AT_LEAST_ONE_WALKABLE if diagonal_movement else AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()


func set_blocked_cell(cell: Vector2i, solid: bool = true) -> void:
	if not is_inside(cell):
		return
	if solid:
		blocked[cell] = true
	else:
		blocked.erase(cell)
	if astar and astar.is_in_boundsv(cell):
		astar.set_point_solid(cell, solid)


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func is_walkable(cell: Vector2i) -> bool:
	return is_inside(cell) and not blocked.has(cell)


func nearest_walkable(cell: Vector2i, max_radius: int = 6) -> Vector2i:
	if is_walkable(cell):
		return cell
	for radius in range(1, max_radius + 1):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var candidate := cell + Vector2i(dx, dy)
				if is_walkable(candidate):
					return candidate
	return Vector2i(-1, -1)


func pixel_to_cell(pixel: Vector2) -> Vector2i:
	return Vector2i(floori(pixel.x / cell_size_px), floori(pixel.y / cell_size_px))


func cell_to_pixel(cell: Vector2i) -> Vector2:
	return Vector2(cell) * cell_size_px


func cell_center_pixel(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * cell_size_px


func pixel_size() -> Vector2:
	return Vector2(width, height) * cell_size_px
