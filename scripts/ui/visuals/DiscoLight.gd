class_name DiscoLight
extends Node2D

## One reusable roaming disco light. It cycles through true red, green and
## blue spotlight projections in the shapes square, circle and triangle while
## drifting smoothly across the whole venue frame. The rig flips the light
## between a normal and a fast effect mode via set_fast_mode().

const LIGHT_SHADER: Shader = preload("res://assets/shaders/disco_light_spot.gdshader")
const SPOT_SIZE := 190.0

const COLOR_NAMES: Array[String] = ["red", "green", "blue"]
const SHAPE_NAMES: Array[String] = ["square", "circle", "triangle"]
const COLORS: Array[Color] = [
	Color("#e51a1a"),
	Color("#19b33c"),
	Color("#1a3fe0"),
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
var direction_changes: int = 0

var _shape_timer: float = 0.0
var _color_timer: float = 0.0
var _target: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()
var _material: ShaderMaterial
var _spot: ColorRect


func _init() -> void:
	_material = ShaderMaterial.new()
	_material.shader = LIGHT_SHADER
	_spot = ColorRect.new()
	_spot.size = Vector2(SPOT_SIZE, SPOT_SIZE)
	_spot.position = Vector2(-SPOT_SIZE, -SPOT_SIZE) * 0.5
	_spot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spot.color = Color.WHITE
	_spot.material = _material
	add_child(_spot)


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
	direction_changes = 0
	_sync_visual()


func set_bounds(roam_bounds: Rect2) -> void:
	bounds = _sanitize_bounds(roam_bounds)
	position = _clamp_to_bounds(position)
	_pick_target()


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


func movement_direction() -> Vector2:
	var to_target := _target - position
	if to_target.length_squared() < 0.0001:
		return Vector2.ZERO
	return to_target.normalized()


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
	if fast_mode:
		_turn_to_new_direction()
	_sync_visual()


func _select_next_color() -> void:
	color_index = _pick_different_index(color_index, COLOR_NAMES.size())
	color_changes += 1
	_sync_visual()


func _pick_different_index(current: int, count: int) -> int:
	if count <= 1:
		return current
	var offset := _rng.randi_range(1, count - 1)
	return (current + offset) % count


func _sync_visual() -> void:
	if _material == null:
		return
	_material.set_shader_parameter("light_color", current_color())
	_material.set_shader_parameter("shape_type", shape_index)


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


func _turn_to_new_direction() -> void:
	var previous_direction := movement_direction()
	var min_span := minf(bounds.size.x, bounds.size.y)
	var min_distance := min_span * 0.35
	var chosen := _random_point_in_bounds()
	var best_alignment := 2.0
	for _attempt in 16:
		var candidate := _random_point_in_bounds()
		if candidate.distance_to(position) < min_distance:
			continue
		var candidate_direction := (candidate - position).normalized()
		var alignment := candidate_direction.dot(previous_direction)
		if alignment < best_alignment:
			best_alignment = alignment
			chosen = candidate
		if alignment <= -0.25:
			chosen = candidate
			break
	_target = chosen
	direction_changes += 1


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
