class_name DiscoLight
extends Node2D

## One reusable roaming disco light. It cycles through three neon colors
## (red, green, blue) and three geometric shapes (square, circle, triangle)
## while drifting smoothly across the whole venue frame. The rig flips the
## light between a normal and a fast effect mode via set_fast_mode().

const COLOR_NAMES: Array[String] = ["red", "green", "blue"]
const SHAPE_NAMES: Array[String] = ["square", "circle", "triangle"]
const COLORS: Array[Color] = [
	Color("#ff3b52"),
	Color("#2ee66b"),
	Color("#3b9cff"),
]

const NORMAL_SHAPE_INTERVAL := 1.0
const NORMAL_COLOR_INTERVAL := 1.5
const FAST_SHAPE_INTERVAL := 0.2
const FAST_COLOR_INTERVAL := 0.4
const FAST_SPEED_MULTIPLIER := 3.0
const BASE_SPEED := 82.0

var bounds: Rect2 = Rect2(0.0, 0.0, 100.0, 100.0)
var color_index: int = 0
var shape_index: int = 0
var fast_mode: bool = false
var shape_changes: int = 0
var color_changes: int = 0

var _shape_timer: float = 0.0
var _color_timer: float = 0.0
var _target: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	var additive := CanvasItemMaterial.new()
	additive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = additive


func setup(seed_value: int, roam_bounds: Rect2, start_position: Vector2 = Vector2.INF) -> void:
	_rng.seed = seed_value
	bounds = _sanitize_bounds(roam_bounds)
	shape_index = _rng.randi_range(0, SHAPE_NAMES.size() - 1)
	color_index = _rng.randi_range(0, COLOR_NAMES.size() - 1)
	if start_position == Vector2.INF:
		position = _random_point_in_bounds()
	else:
		position = _clamp_to_bounds(start_position)
	_pick_target()
	_shape_timer = 0.0
	_color_timer = 0.0
	shape_changes = 0
	color_changes = 0
	queue_redraw()


func set_bounds(roam_bounds: Rect2) -> void:
	bounds = _sanitize_bounds(roam_bounds)
	position = _clamp_to_bounds(position)
	_pick_target()
	queue_redraw()


func set_fast_mode(enabled: bool) -> void:
	if fast_mode == enabled:
		return
	fast_mode = enabled
	# Restart both cadence timers so the new tempo begins immediately.
	_shape_timer = 0.0
	_color_timer = 0.0


func current_color_name() -> String:
	return COLOR_NAMES[color_index]


func current_shape_name() -> String:
	return SHAPE_NAMES[shape_index]


func current_color() -> Color:
	return COLORS[color_index]


func current_speed() -> float:
	return BASE_SPEED * (FAST_SPEED_MULTIPLIER if fast_mode else 1.0)


func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_advance_timers(delta)
	_advance_movement(delta)


func _advance_timers(delta: float) -> void:
	var shape_interval := FAST_SHAPE_INTERVAL if fast_mode else NORMAL_SHAPE_INTERVAL
	var color_interval := FAST_COLOR_INTERVAL if fast_mode else NORMAL_COLOR_INTERVAL
	_shape_timer += delta
	while _shape_timer >= shape_interval:
		_shape_timer -= shape_interval
		_select_next_shape()
	_color_timer += delta
	while _color_timer >= color_interval:
		_color_timer -= color_interval
		_select_next_color()


func _select_next_shape() -> void:
	shape_index = _pick_different_index(shape_index, SHAPE_NAMES.size())
	shape_changes += 1
	queue_redraw()


func _select_next_color() -> void:
	color_index = _pick_different_index(color_index, COLOR_NAMES.size())
	color_changes += 1
	queue_redraw()


func _pick_different_index(current: int, count: int) -> int:
	if count <= 1:
		return current
	var offset := _rng.randi_range(1, count - 1)
	return (current + offset) % count


func _advance_movement(delta: float) -> void:
	var remaining := current_speed() * delta
	var guard := 0
	while remaining > 0.0 and guard < 64:
		guard += 1
		var to_target := _target - position
		var distance := to_target.length()
		if distance <= 0.0001:
			_pick_target()
			continue
		if distance <= remaining:
			position = _target
			remaining -= distance
			_pick_target()
		else:
			position += to_target / distance * remaining
			remaining = 0.0


func _sanitize_bounds(rect: Rect2) -> Rect2:
	return Rect2(rect.position, Vector2(maxf(1.0, rect.size.x), maxf(1.0, rect.size.y)))


func _random_point_in_bounds() -> Vector2:
	return Vector2(
		bounds.position.x + _rng.randf() * bounds.size.x,
		bounds.position.y + _rng.randf() * bounds.size.y
	)


func _clamp_to_bounds(point: Vector2) -> Vector2:
	return Vector2(
		clampf(point.x, bounds.position.x, bounds.end.x),
		clampf(point.y, bounds.position.y, bounds.end.y)
	)


func _pick_target() -> void:
	var min_span := minf(bounds.size.x, bounds.size.y)
	var min_distance := min_span * 0.35
	var candidate := _random_point_in_bounds()
	for _attempt in 6:
		if candidate.distance_to(position) >= min_distance:
			break
		candidate = _random_point_in_bounds()
	_target = candidate


func _draw() -> void:
	var base := current_color()
	var bright := base.lightened(0.55)
	# Soft additive halo reads as a blurred glow under the crisp shape.
	draw_circle(Vector2.ZERO, 52.0, Color(base.r, base.g, base.b, 0.08))
	draw_circle(Vector2.ZERO, 38.0, Color(base.r, base.g, base.b, 0.13))
	draw_circle(Vector2.ZERO, 27.0, Color(base.r, base.g, base.b, 0.22))
	var fill := Color(base.r, base.g, base.b, 0.78)
	match shape_index:
		0:
			var square := Rect2(-19.0, -19.0, 38.0, 38.0)
			draw_rect(square, fill, true)
			draw_rect(square, bright, false, 3.0, true)
		1:
			draw_circle(Vector2.ZERO, 21.0, fill)
			draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 40, bright, 3.0, true)
		2:
			var points := PackedVector2Array([
				Vector2(0.0, -24.0),
				Vector2(21.0, 17.0),
				Vector2(-21.0, 17.0),
			])
			draw_colored_polygon(points, fill)
			draw_polyline(PackedVector2Array([points[0], points[1], points[2], points[0]]),
				bright, 3.0, true)
	draw_circle(Vector2.ZERO, 5.0, Color(1.0, 1.0, 1.0, 0.72))
