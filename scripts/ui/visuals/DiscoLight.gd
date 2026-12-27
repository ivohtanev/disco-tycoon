class_name DiscoLight
extends Node2D

## One reusable disco spotlight actor. Movement, color/shape and brightness
## are updated independently so each layer can follow its own timing. The
## rig acts as director: it switches modes, runs color chases and broadcasts
## coordinated motion patterns; the light keeps its position, velocity and
## smoothly blends every transition without teleporting.

const LIGHT_SHADER: Shader = preload("res://assets/shaders/disco_light_spot.gdshader")
const SPOT_SIZE := 190.0

const COLOR_NAMES: Array[String] = DiscoLightTuning.COLOR_NAMES
const SHAPE_NAMES: Array[String] = DiscoLightTuning.SHAPE_NAMES
const COLORS: Array[Color] = DiscoLightTuning.TRUE_RGB_COLORS

var bounds: Rect2 = Rect2(0.0, 0.0, 100.0, 100.0)
var velocity: Vector2 = Vector2.ZERO
var color_index: int = 0
var shape_index: int = 0
var shape_changes: int = 0
var color_changes: int = 0
var pulse_count: int = 0
var white_accent_count: int = 0
var hold_color_accents: int = 0

var _mode: int = DiscoLightTuning.Mode.FLOW
var _rng := RandomNumberGenerator.new()
var _material: ShaderMaterial
var _spot: ColorRect
var _last_direction: Vector2 = Vector2.RIGHT

var _lane: MotionLane = MotionLane.new()
var _lane_from: MotionLane = MotionLane.new()
var _transitioning: bool = false
var _transition_elapsed: float = 0.0
var _transition_duration: float = 1.0
var _from_mode: int = DiscoLightTuning.Mode.FLOW

var _color_from: Color = Color.RED
var _color_to: Color = Color.RED
var _base_color: Color = Color.RED
var _color_elapsed: float = 0.0
var _color_duration: float = 0.0
var _flow_color_timer: float = 0.0
var _flow_color_enabled: bool = true
var _shape_timer: float = 0.0

var _white_active: bool = false
var _white_elapsed: float = 0.0
var _white_duration: float = 0.0

var _intensity_current: float = DiscoLightTuning.FLOW_INTENSITY
var _target_intensity: float = DiscoLightTuning.FLOW_INTENSITY
var _pulse_active: bool = false
var _pulse_elapsed: float = 0.0
var _pulse_duration: float = 0.0
var _pulse_strength: float = 1.0
var _pulse_multiplier: float = 1.0

var _effective_color: Color = Color.WHITE
var _last_shader_color: Color = Color(-1.0, -1.0, -1.0)
var _last_shader_shape: int = -1
var _last_shader_intensity: float = -1.0


class MotionLane:
	var mode: int = DiscoLightTuning.Mode.FLOW
	var kind: int = DiscoLightTuning.MotionKind.ORBIT
	var elapsed: float = 0.0
	var duration: float = 5.0
	var use_cycle_holds: bool = false
	var move_ratio: float = 1.0
	var holding: bool = false
	var entered_hold: bool = false
	var orbit_center: Vector2 = Vector2.ZERO
	var orbit_radii: Vector2 = Vector2(90.0, 70.0)
	var orbit_rotation: float = 0.0
	var orbit_theta: float = 0.0
	var orbit_omega: float = 1.0
	var orbit_direction: float = 1.0
	var orbit_speed: float = 80.0
	var orbit_active: bool = false
	var sweep_direction: Vector2 = Vector2.RIGHT
	var sweep_speed: float = 80.0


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
	velocity = Vector2.ZERO
	_last_direction = Vector2.RIGHT
	shape_changes = 0
	color_changes = 0
	pulse_count = 0
	white_accent_count = 0
	hold_color_accents = 0
	_transitioning = false
	_transition_elapsed = 0.0
	_white_active = false
	_pulse_active = false
	_pulse_multiplier = 1.0
	_mode = DiscoLightTuning.Mode.FLOW
	_from_mode = _mode
	_setup_flow_lane(_lane, 0.0)
	_color_to = _palette_for_mode(_mode)[color_index]
	_color_from = _color_to
	_base_color = _color_to
	_color_elapsed = 0.0
	_color_duration = 0.0
	_target_intensity = DiscoLightTuning.FLOW_INTENSITY
	_intensity_current = _target_intensity
	_flow_color_enabled = true
	_flow_color_timer = _rng.randf_range(0.55, 1.35)
	_shape_timer = _rng.randf_range(0.4, 2.0)
	_effective_color = _base_color
	_apply_visual(true)


func set_bounds(roam_bounds: Rect2) -> void:
	bounds = _sanitize_bounds(roam_bounds)
	position = _clamp_to_bounds(position)
	_clamp_orbit_geometry(_lane)
	if _transitioning:
		_clamp_orbit_geometry(_lane_from)


func set_mode_now(mode: int, phase_offset: float = 0.0) -> void:
	_mode = mode
	_from_mode = mode
	_transitioning = false
	_target_intensity = _intensity_for_mode(mode)
	_intensity_current = _target_intensity
	_flow_color_enabled = mode == DiscoLightTuning.Mode.FLOW
	_set_palette_for_mode(mode, 0.0)
	if mode == DiscoLightTuning.Mode.FLOW:
		_setup_flow_lane(_lane, phase_offset)
		_flow_color_timer = _rng.randf_range(0.55, 1.35) + phase_offset * 0.4
	else:
		_prepare_director_lane(_lane, mode, phase_offset)
		_flow_color_timer = 0.0
	_shape_timer = _rng.randf_range(0.4, 1.4) + phase_offset * DiscoLightTuning.SHAPE_PHASE_SPREAD
	_apply_visual(true)


func begin_mode_transition(mode: int, transition_duration: float, phase_offset: float = 0.0) -> void:
	if mode == _mode:
		return
	if not _transitioning:
		_copy_lane(_lane, _lane_from)
	_from_mode = _mode
	_mode = mode
	_transition_elapsed = 0.0
	_transition_duration = maxf(0.05, transition_duration)
	_transitioning = true
	_target_intensity = _intensity_for_mode(mode)
	_set_palette_for_mode(mode, minf(
		DiscoLightTuning.PALETTE_TRANSITION_MAX,
		transition_duration * DiscoLightTuning.PALETTE_TRANSITION_RATIO))
	_flow_color_enabled = mode == DiscoLightTuning.Mode.FLOW
	if mode == DiscoLightTuning.Mode.FLOW:
		_setup_flow_lane(_lane, phase_offset)
		_flow_color_timer = _rng.randf_range(0.55, 1.35) + phase_offset * 0.4
	else:
		_prepare_director_lane(_lane, mode, phase_offset)
		_flow_color_timer = 0.0


func configure_motion(mode: int, move_kind: int, cycle_duration: float, phase_offset: float, group: int) -> void:
	if _mode != mode:
		return
	_lane.mode = mode
	_lane.kind = move_kind
	_lane.use_cycle_holds = true
	_lane.move_ratio = DiscoLightTuning.GROOVE_MOVE_RATIO if mode == DiscoLightTuning.Mode.GROOVE else DiscoLightTuning.PEAK_MOVE_RATIO
	_lane.duration = maxf(0.25, cycle_duration)
	_lane.elapsed = fposmod(phase_offset, 1.0) * _lane.duration
	_lane.holding = (_lane.elapsed / _lane.duration) >= _lane.move_ratio
	_lane.entered_hold = false
	if move_kind == DiscoLightTuning.MotionKind.ORBIT:
		_setup_orbit_lane(_lane, mode, group)
	else:
		_setup_sweep_lane(_lane, mode, move_kind, group)


func current_color_name() -> String:
	return COLOR_NAMES[color_index]


func current_shape_name() -> String:
	return SHAPE_NAMES[shape_index]


func current_color() -> Color:
	return _base_color


func effective_color() -> Color:
	return _effective_color


func current_speed() -> float:
	return velocity.length()


func current_intensity() -> float:
	return _intensity_current * _pulse_multiplier


func current_mode() -> int:
	return _mode


func active_motion_kind() -> int:
	return _lane.kind


func movement_direction() -> Vector2:
	if velocity.length_squared() > 0.001:
		return velocity.normalized()
	return _last_direction


func is_holding() -> bool:
	return _lane.holding


func is_stationary() -> bool:
	return velocity.length() < 2.0


func is_white_accent_active() -> bool:
	return _white_active


func is_pulse_active() -> bool:
	return _pulse_active


func is_transitioning() -> bool:
	return _transitioning


func set_color_target(index: int, fade_duration: float) -> void:
	var target_index := clampi(index, 0, COLOR_NAMES.size() - 1)
	var palette := _palette_for_mode(_mode)
	var target_color: Color = palette[target_index]
	if target_index == color_index and _color_elapsed >= _color_duration and _base_color.is_equal_approx(target_color):
		return
	color_index = target_index
	_color_from = _base_color
	_color_to = target_color
	_color_elapsed = 0.0
	_color_duration = maxf(0.01, fade_duration)
	color_changes += 1


func trigger_white_accent(duration: float) -> void:
	if _white_active:
		return
	_white_active = true
	_white_elapsed = 0.0
	_white_duration = maxf(0.05, duration)
	white_accent_count += 1


func trigger_brightness_pulse(strength: float, duration: float) -> void:
	if _pulse_active or strength <= 1.0:
		return
	_pulse_active = true
	_pulse_elapsed = 0.0
	_pulse_duration = maxf(0.05, duration)
	_pulse_strength = strength
	_pulse_multiplier = 1.0
	pulse_count += 1


func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	_advance_motion(delta)
	_advance_color_and_shape(delta)
	_advance_brightness(delta)
	_apply_visual(false)


# --- Movement ---------------------------------------------------------------

func _advance_motion(delta: float) -> void:
	var desired := Vector2.ZERO
	var response := _velocity_response_for_mode(_mode)
	if _transitioning:
		var from_desired := _step_lane(_lane_from, delta)
		var to_desired := _step_lane(_lane, delta)
		_transition_elapsed += delta
		var t := clampf(_transition_elapsed / _transition_duration, 0.0, 1.0)
		var eased := smoothstep(0.0, 1.0, t)
		desired = from_desired.lerp(to_desired, eased)
		response = lerpf(_velocity_response_for_mode(_from_mode), response, eased)
		if t >= 1.0:
			_transitioning = false
	else:
		desired = _step_lane(_lane, delta)

	if _lane.entered_hold and not _transitioning:
		_on_active_hold_started()

	if desired.length_squared() < 1.0 and _lane.holding and not _transitioning:
		response = DiscoLightTuning.HOLD_VELOCITY_DAMPING
	var blend := 1.0 - exp(-response * delta)
	velocity = velocity.lerp(desired, blend)
	if desired.length_squared() < 0.01 and velocity.length_squared() < 0.16:
		velocity = Vector2.ZERO
	_integrate_position(delta)


func _step_lane(lane: MotionLane, delta: float) -> Vector2:
	lane.entered_hold = false
	if lane.mode == DiscoLightTuning.Mode.FLOW:
		return _step_flow_lane(lane, delta)
	return _step_director_lane(lane, delta)


func _step_flow_lane(lane: MotionLane, delta: float) -> Vector2:
	lane.elapsed += delta
	var guard := 0
	while lane.elapsed >= lane.duration and guard < 16:
		guard += 1
		lane.elapsed -= lane.duration
		var previous_kind := lane.kind
		_setup_flow_step(lane, previous_kind)
		lane.entered_hold = lane.kind == DiscoLightTuning.MotionKind.HOLD
	lane.holding = lane.kind == DiscoLightTuning.MotionKind.HOLD
	if lane.kind == DiscoLightTuning.MotionKind.ORBIT:
		lane.orbit_theta += lane.orbit_omega * lane.orbit_direction * delta
		return _sample_orbit(lane)
	if lane.kind == DiscoLightTuning.MotionKind.SWEEP_HORIZONTAL or lane.kind == DiscoLightTuning.MotionKind.SWEEP_DIAGONAL:
		return _sample_sweep(lane)
	return Vector2.ZERO


func _step_director_lane(lane: MotionLane, delta: float) -> Vector2:
	var was_holding := lane.holding
	lane.elapsed += delta
	var guard := 0
	while lane.elapsed >= lane.duration and guard < 16:
		guard += 1
		lane.elapsed -= lane.duration
	lane.holding = lane.use_cycle_holds and (lane.elapsed / lane.duration) >= lane.move_ratio
	if lane.holding and not was_holding:
		lane.entered_hold = true
	if lane.holding:
		return Vector2.ZERO
	if lane.kind == DiscoLightTuning.MotionKind.ORBIT:
		lane.orbit_theta += lane.orbit_omega * lane.orbit_direction * delta
		return _sample_orbit(lane)
	if lane.kind == DiscoLightTuning.MotionKind.SWEEP_HORIZONTAL or lane.kind == DiscoLightTuning.MotionKind.SWEEP_DIAGONAL:
		return _sample_sweep(lane)
	return Vector2.ZERO


func _sample_orbit(lane: MotionLane) -> Vector2:
	if not lane.orbit_active:
		return Vector2.ZERO
	var theta := lane.orbit_theta
	var rx := lane.orbit_radii.x
	var ry := lane.orbit_radii.y
	var offset := Vector2(cos(theta) * rx, sin(theta) * ry).rotated(lane.orbit_rotation)
	var target := lane.orbit_center + offset
	var tangent := Vector2(-sin(theta) * rx, cos(theta) * ry).rotated(lane.orbit_rotation)
	if tangent.length_squared() > 0.0001:
		tangent = tangent.normalized() * lane.orbit_direction
	var desired := tangent * lane.orbit_speed + (target - position) * DiscoLightTuning.ORBIT_CAPTURE_GAIN
	var max_speed := maxf(lane.orbit_speed * 1.4, 30.0)
	if desired.length() > max_speed:
		desired = desired.normalized() * max_speed
	return desired


func _sample_sweep(lane: MotionLane) -> Vector2:
	var margin := minf(28.0, minf(bounds.size.x, bounds.size.y) * 0.05)
	var dir := lane.sweep_direction
	if position.x <= bounds.position.x + margin and dir.x < 0.0:
		dir.x = -dir.x
	elif position.x >= bounds.end.x - margin and dir.x > 0.0:
		dir.x = -dir.x
	if position.y <= bounds.position.y + margin and dir.y < 0.0:
		dir.y = -dir.y
	elif position.y >= bounds.end.y - margin and dir.y > 0.0:
		dir.y = -dir.y
	lane.sweep_direction = dir
	return dir * lane.sweep_speed


func _integrate_position(delta: float) -> void:
	if velocity.length_squared() > 0.01:
		_last_direction = velocity.normalized()
	position += velocity * delta
	var left := bounds.position.x
	var right := bounds.end.x
	var top := bounds.position.y
	var bottom := bounds.end.y
	if position.x < left:
		position.x = left
		if velocity.x < 0.0:
			velocity.x = -velocity.x
	elif position.x > right:
		position.x = right
		if velocity.x > 0.0:
			velocity.x = -velocity.x
	if position.y < top:
		position.y = top
		if velocity.y < 0.0:
			velocity.y = -velocity.y
	elif position.y > bottom:
		position.y = bottom
		if velocity.y > 0.0:
			velocity.y = -velocity.y


func _on_active_hold_started() -> void:
	if _mode == DiscoLightTuning.Mode.FLOW:
		_on_flow_hold_started()
	elif _mode == DiscoLightTuning.Mode.PEAK:
		trigger_brightness_pulse(DiscoLightTuning.PEAK_HOLD_ACCENT_PULSE,
			DiscoLightTuning.PEAK_HOLD_ACCENT_DURATION)


func _on_flow_hold_started() -> void:
	if not _flow_color_enabled:
		return
	if _color_elapsed >= _color_duration:
		_request_flow_color_change()
		_flow_color_timer = _rng.randf_range(
			DiscoLightTuning.FLOW_COLOR_INTERVAL_MIN,
			DiscoLightTuning.FLOW_COLOR_INTERVAL_MAX)
	hold_color_accents += 1


func _setup_flow_lane(lane: MotionLane, phase_offset: float) -> void:
	lane.mode = DiscoLightTuning.Mode.FLOW
	lane.use_cycle_holds = false
	lane.move_ratio = 1.0
	_setup_flow_step(lane, -1)
	lane.elapsed = phase_offset * minf(lane.duration * 0.25, DiscoLightTuning.FLOW_PHASE_SPREAD)
	lane.holding = lane.kind == DiscoLightTuning.MotionKind.HOLD
	lane.entered_hold = false


func _setup_flow_step(lane: MotionLane, previous_kind: int) -> void:
	var roll := _rng.randf()
	var kind := DiscoLightTuning.MotionKind.ORBIT
	var hold_weight := DiscoLightTuning.FLOW_HOLD_WEIGHT
	var diagonal_weight := DiscoLightTuning.FLOW_SWEEP_DIAGONAL_WEIGHT
	var horizontal_weight := DiscoLightTuning.FLOW_SWEEP_HORIZONTAL_WEIGHT
	if previous_kind != DiscoLightTuning.MotionKind.HOLD and roll < hold_weight:
		kind = DiscoLightTuning.MotionKind.HOLD
	elif roll < hold_weight + diagonal_weight:
		kind = DiscoLightTuning.MotionKind.SWEEP_DIAGONAL
	elif roll < hold_weight + diagonal_weight + horizontal_weight:
		kind = DiscoLightTuning.MotionKind.SWEEP_HORIZONTAL
	lane.kind = kind
	lane.elapsed = 0.0
	if kind == DiscoLightTuning.MotionKind.HOLD:
		lane.duration = _rng.randf_range(DiscoLightTuning.FLOW_HOLD_MIN, DiscoLightTuning.FLOW_HOLD_MAX)
		lane.orbit_active = false
	elif kind == DiscoLightTuning.MotionKind.ORBIT:
		lane.duration = _rng.randf_range(DiscoLightTuning.FLOW_ORBIT_CYCLE_MIN, DiscoLightTuning.FLOW_ORBIT_CYCLE_MAX)
		_setup_orbit_lane(lane, DiscoLightTuning.Mode.FLOW, 0)
	else:
		lane.duration = _rng.randf_range(DiscoLightTuning.FLOW_ORBIT_CYCLE_MIN, DiscoLightTuning.FLOW_ORBIT_CYCLE_MAX)
		_setup_sweep_lane(lane, DiscoLightTuning.Mode.FLOW, kind, 0)


func _prepare_director_lane(lane: MotionLane, mode: int, phase_offset: float) -> void:
	lane.mode = mode
	lane.kind = DiscoLightTuning.MotionKind.ORBIT
	lane.use_cycle_holds = true
	lane.move_ratio = DiscoLightTuning.GROOVE_MOVE_RATIO if mode == DiscoLightTuning.Mode.GROOVE else DiscoLightTuning.PEAK_MOVE_RATIO
	lane.duration = 2.5 if mode == DiscoLightTuning.Mode.GROOVE else 2.0
	lane.elapsed = fposmod(phase_offset, 1.0) * lane.duration
	lane.holding = false
	lane.entered_hold = false
	_setup_orbit_lane(lane, mode, 0)


func _setup_orbit_lane(lane: MotionLane, mode: int, group: int) -> void:
	var rx_min := DiscoLightTuning.FLOW_ORBIT_RX_MIN_RATIO
	var rx_max := DiscoLightTuning.FLOW_ORBIT_RX_MAX_RATIO
	var ry_min := DiscoLightTuning.FLOW_ORBIT_RY_MIN_RATIO
	var ry_max := DiscoLightTuning.FLOW_ORBIT_RY_MAX_RATIO
	var rotation_deg := DiscoLightTuning.FLOW_ORBIT_ROTATION_DEG
	var period := lane.duration
	if mode == DiscoLightTuning.Mode.GROOVE:
		rx_min = DiscoLightTuning.GROOVE_ORBIT_RX_MIN_RATIO
		rx_max = DiscoLightTuning.GROOVE_ORBIT_RX_MAX_RATIO
		ry_min = DiscoLightTuning.GROOVE_ORBIT_RY_MIN_RATIO
		ry_max = DiscoLightTuning.GROOVE_ORBIT_RY_MAX_RATIO
		rotation_deg = DiscoLightTuning.GROOVE_ORBIT_ROTATION_DEG
		period = lane.duration * lane.move_ratio
	elif mode == DiscoLightTuning.Mode.PEAK:
		rx_min = DiscoLightTuning.PEAK_ORBIT_RX_MIN_RATIO
		rx_max = DiscoLightTuning.PEAK_ORBIT_RX_MAX_RATIO
		ry_min = DiscoLightTuning.PEAK_ORBIT_RY_MIN_RATIO
		ry_max = DiscoLightTuning.PEAK_ORBIT_RY_MAX_RATIO
		rotation_deg = DiscoLightTuning.PEAK_ORBIT_ROTATION_DEG
		period = lane.duration * lane.move_ratio
	var rx := bounds.size.x * _rng.randf_range(rx_min, rx_max)
	var ry := bounds.size.y * _rng.randf_range(ry_min, ry_max)
	var rotation := deg_to_rad(_rng.randf_range(-rotation_deg, rotation_deg))
	lane.orbit_radii = Vector2(maxf(12.0, rx), maxf(10.0, ry))
	lane.orbit_rotation = rotation
	lane.orbit_active = true
	_clamp_orbit_geometry(lane)
	if mode == DiscoLightTuning.Mode.FLOW:
		lane.orbit_direction = -1.0 if _rng.randf() < 0.5 else 1.0
	else:
		lane.orbit_direction = -1.0 if (group % 2) != 0 else 1.0
	var start_theta := _rng.randf_range(0.0, TAU)
	var candidate_offset := Vector2(
		cos(start_theta) * lane.orbit_radii.x,
		sin(start_theta) * lane.orbit_radii.y).rotated(rotation)
	lane.orbit_center = position - candidate_offset
	_clamp_orbit_center(lane)
	var rel := (position - lane.orbit_center).rotated(-rotation)
	if rel.length_squared() < 0.01:
		lane.orbit_theta = _rng.randf_range(0.0, TAU)
	else:
		lane.orbit_theta = atan2(rel.y / maxf(1.0, lane.orbit_radii.y),
			rel.x / maxf(1.0, lane.orbit_radii.x))
	var effective_period := maxf(0.4, period)
	lane.orbit_omega = TAU / effective_period
	lane.orbit_speed = TAU * sqrt((lane.orbit_radii.x * lane.orbit_radii.x
		+ lane.orbit_radii.y * lane.orbit_radii.y) * 0.5) / effective_period


func _setup_sweep_lane(lane: MotionLane, mode: int, kind: int, group: int) -> void:
	lane.orbit_active = false
	var speed := DiscoLightTuning.FLOW_SWEEP_SPEED_MIN
	if mode == DiscoLightTuning.Mode.FLOW:
		speed = _rng.randf_range(DiscoLightTuning.FLOW_SWEEP_SPEED_MIN,
			DiscoLightTuning.FLOW_SWEEP_SPEED_MAX)
		if kind == DiscoLightTuning.MotionKind.SWEEP_HORIZONTAL:
			var sign_x := -1.0 if _rng.randf() < 0.5 else 1.0
			lane.sweep_direction = Vector2(sign_x, 0.0)
		else:
			var dx := -1.0 if _rng.randf() < 0.5 else 1.0
			var dy := -1.0 if _rng.randf() < 0.5 else 1.0
			lane.sweep_direction = Vector2(dx, dy).normalized()
	elif mode == DiscoLightTuning.Mode.GROOVE:
		speed = _rng.randf_range(DiscoLightTuning.GROOVE_SWEEP_SPEED_MIN,
			DiscoLightTuning.GROOVE_SWEEP_SPEED_MAX)
		if kind == DiscoLightTuning.MotionKind.SWEEP_HORIZONTAL:
			lane.sweep_direction = Vector2(-1.0 if (group % 2) != 0 else 1.0, 0.0)
		else:
			var dx := -1.0 if (group % 2) != 0 else 1.0
			var dy := 1.0 if _rng.randf() < 0.5 else -1.0
			lane.sweep_direction = Vector2(dx, dy).normalized()
	else:
		speed = _rng.randf_range(DiscoLightTuning.PEAK_SWEEP_SPEED_MIN,
			DiscoLightTuning.PEAK_SWEEP_SPEED_MAX)
		var dx := -1.0 if (group % 2) != 0 else 1.0
		var dy := 1.0 if group % 2 == 0 else -1.0
		lane.sweep_direction = Vector2(dx, dy).normalized()
	lane.sweep_speed = speed


func _clamp_orbit_geometry(lane: MotionLane) -> void:
	if not lane.orbit_active:
		return
	var half := bounds.size * 0.5
	var center := bounds.position + half
	if half.x <= 1.0 or half.y <= 1.0:
		lane.orbit_radii = Vector2(4.0, 4.0)
		lane.orbit_center = center
		return
	var limit_x := maxf(4.0, half.x * 0.94)
	var limit_y := maxf(4.0, half.y * 0.94)
	var ext_x := sqrt(pow(lane.orbit_radii.x * cos(lane.orbit_rotation), 2.0)
		+ pow(lane.orbit_radii.y * sin(lane.orbit_rotation), 2.0))
	var ext_y := sqrt(pow(lane.orbit_radii.x * sin(lane.orbit_rotation), 2.0)
		+ pow(lane.orbit_radii.y * cos(lane.orbit_rotation), 2.0))
	var scale_factor := 1.0
	if ext_x > limit_x:
		scale_factor = minf(scale_factor, limit_x / maxf(ext_x, 0.001))
	if ext_y > limit_y:
		scale_factor = minf(scale_factor, limit_y / maxf(ext_y, 0.001))
	if scale_factor < 1.0:
		lane.orbit_radii *= scale_factor
	_clamp_orbit_center(lane)


func _clamp_orbit_center(lane: MotionLane) -> void:
	var half := bounds.size * 0.5
	var center := bounds.position + half
	var ext_x := sqrt(pow(lane.orbit_radii.x * cos(lane.orbit_rotation), 2.0)
		+ pow(lane.orbit_radii.y * sin(lane.orbit_rotation), 2.0))
	var ext_y := sqrt(pow(lane.orbit_radii.x * sin(lane.orbit_rotation), 2.0)
		+ pow(lane.orbit_radii.y * cos(lane.orbit_rotation), 2.0))
	var margin := Vector2(minf(ext_x, maxf(0.0, half.x - 1.0)), minf(ext_y, maxf(0.0, half.y - 1.0)))
	lane.orbit_center.x = clampf(lane.orbit_center.x, center.x - half.x + margin.x, center.x + half.x - margin.x)
	lane.orbit_center.y = clampf(lane.orbit_center.y, center.y - half.y + margin.y, center.y + half.y - margin.y)


# --- Color, shape and brightness -------------------------------------------

func _advance_color_and_shape(delta: float) -> void:
	if _color_duration > 0.0 and _color_elapsed < _color_duration:
		_color_elapsed = minf(_color_duration, _color_elapsed + delta)
		var t := _color_elapsed / _color_duration
		_base_color = _color_from.lerp(_color_to, smoothstep(0.0, 1.0, t))
	elif _color_duration > 0.0:
		_base_color = _color_to
	if _flow_color_enabled and _mode == DiscoLightTuning.Mode.FLOW:
		_flow_color_timer -= delta
		var guard := 0
		while _flow_color_timer <= 0.0 and guard < 8:
			guard += 1
			_request_flow_color_change()
			_flow_color_timer += _rng.randf_range(
				DiscoLightTuning.FLOW_COLOR_INTERVAL_MIN,
				DiscoLightTuning.FLOW_COLOR_INTERVAL_MAX)
	if _white_active:
		_white_elapsed += delta
		if _white_elapsed >= _white_duration:
			_white_active = false
			_effective_color = _base_color
		else:
			var t := _white_elapsed / _white_duration
			var weight := sin(PI * t) * DiscoLightTuning.WHITE_ACCENT_STRENGTH
			_effective_color = _base_color.lerp(DiscoLightTuning.WHITE_ACCENT_COLOR, weight)
	else:
		_effective_color = _base_color
	_shape_timer -= delta
	var shape_guard := 0
	while _shape_timer <= 0.0 and shape_guard < 8:
		shape_guard += 1
		_select_next_shape()
		var bounds_interval := _shape_interval_for_mode(_mode)
		_shape_timer += _rng.randf_range(bounds_interval.x, bounds_interval.y)


func _request_flow_color_change() -> void:
	var fade := _rng.randf_range(DiscoLightTuning.FLOW_COLOR_FADE_MIN,
		DiscoLightTuning.FLOW_COLOR_FADE_MAX)
	var next_index := _pick_different_color(color_index)
	set_color_target(next_index, fade)


func _pick_different_color(current: int) -> int:
	if COLOR_NAMES.size() <= 1:
		return current
	var offset := _rng.randi_range(1, COLOR_NAMES.size() - 1)
	return (current + offset) % COLOR_NAMES.size()


func _select_next_shape() -> void:
	if SHAPE_NAMES.size() <= 1:
		return
	var offset := _rng.randi_range(1, SHAPE_NAMES.size() - 1)
	shape_index = (shape_index + offset) % SHAPE_NAMES.size()
	shape_changes += 1


func _set_palette_for_mode(mode: int, fade_duration: float) -> void:
	var palette := _palette_for_mode(mode)
	var target_color: Color = palette[color_index]
	if fade_duration <= 0.0 or _base_color.is_equal_approx(target_color):
		_base_color = target_color
		_color_from = target_color
		_color_to = target_color
		_color_elapsed = 0.0
		_color_duration = 0.0
		return
	_color_from = _base_color
	_color_to = target_color
	_color_elapsed = 0.0
	_color_duration = fade_duration


func _advance_brightness(delta: float) -> void:
	var blend := 1.0 - exp(-DiscoLightTuning.INTENSITY_RESPONSE * delta)
	_intensity_current = lerpf(_intensity_current, _target_intensity, blend)
	if absf(_intensity_current - _target_intensity) < 0.001:
		_intensity_current = _target_intensity
	if _pulse_active:
		_pulse_elapsed += delta
		if _pulse_elapsed >= _pulse_duration:
			_pulse_active = false
			_pulse_multiplier = 1.0
		else:
			var t := _pulse_elapsed / _pulse_duration
			var envelope := sin(PI * t)
			_pulse_multiplier = 1.0 + (_pulse_strength - 1.0) * envelope


# --- Helpers ----------------------------------------------------------------

func _palette_for_mode(mode: int) -> Array[Color]:
	if mode == DiscoLightTuning.Mode.PEAK:
		return DiscoLightTuning.PEAK_RGB_COLORS
	return DiscoLightTuning.TRUE_RGB_COLORS


func _intensity_for_mode(mode: int) -> float:
	if mode == DiscoLightTuning.Mode.PEAK:
		return DiscoLightTuning.PEAK_INTENSITY
	if mode == DiscoLightTuning.Mode.GROOVE:
		return DiscoLightTuning.GROOVE_INTENSITY
	return DiscoLightTuning.FLOW_INTENSITY


func _velocity_response_for_mode(mode: int) -> float:
	if mode == DiscoLightTuning.Mode.FLOW:
		return DiscoLightTuning.FLOW_VELOCITY_RESPONSE
	if mode == DiscoLightTuning.Mode.PEAK:
		return DiscoLightTuning.PEAK_VELOCITY_RESPONSE
	return DiscoLightTuning.MOVE_VELOCITY_RESPONSE


func _shape_interval_for_mode(mode: int) -> Vector2:
	if mode == DiscoLightTuning.Mode.PEAK:
		return Vector2(DiscoLightTuning.PEAK_SHAPE_INTERVAL_MIN,
			DiscoLightTuning.PEAK_SHAPE_INTERVAL_MAX)
	if mode == DiscoLightTuning.Mode.GROOVE:
		return Vector2(DiscoLightTuning.GROOVE_SHAPE_INTERVAL_MIN,
			DiscoLightTuning.GROOVE_SHAPE_INTERVAL_MAX)
	return Vector2(DiscoLightTuning.FLOW_SHAPE_INTERVAL_MIN,
		DiscoLightTuning.FLOW_SHAPE_INTERVAL_MAX)


func _copy_lane(source: MotionLane, target: MotionLane) -> void:
	target.mode = source.mode
	target.kind = source.kind
	target.elapsed = source.elapsed
	target.duration = source.duration
	target.use_cycle_holds = source.use_cycle_holds
	target.move_ratio = source.move_ratio
	target.holding = source.holding
	target.entered_hold = false
	target.orbit_center = source.orbit_center
	target.orbit_radii = source.orbit_radii
	target.orbit_rotation = source.orbit_rotation
	target.orbit_theta = source.orbit_theta
	target.orbit_omega = source.orbit_omega
	target.orbit_direction = source.orbit_direction
	target.orbit_speed = source.orbit_speed
	target.orbit_active = source.orbit_active
	target.sweep_direction = source.sweep_direction
	target.sweep_speed = source.sweep_speed


func _apply_visual(force: bool) -> void:
	if _material == null:
		return
	var color := _effective_color
	var intensity := current_intensity()
	if force or not _last_shader_color.is_equal_approx(color):
		_material.set_shader_parameter("light_color", color)
		_last_shader_color = color
	if force or _last_shader_shape != shape_index:
		_material.set_shader_parameter("shape_type", shape_index)
		_last_shader_shape = shape_index
	if force or absf(_last_shader_intensity - intensity) > 0.002:
		_material.set_shader_parameter("intensity", intensity)
		_last_shader_intensity = intensity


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
