class_name DiscoLightRig
extends Node2D

## Owns the reusable DiscoLight pool and directs the automatic three-mode
## light show: Flow (ambient), Groove (rhythmic chase) and Peak (disco drop).
## The rig schedules the mode cycle, coordinated motion patterns and color
## chases; each light executes motion, color and brightness independently.

const DiscoLightScript = preload("res://scripts/ui/visuals/DiscoLight.gd")
const MAX_ADVANCE_STEP := 0.05

var bounds: Rect2 = Rect2(0.0, 0.0, 100.0, 100.0)

var _lights: Array[DiscoLight] = []
var _next_serial: int = 1
var _rng := RandomNumberGenerator.new()

var _cycle_index: int = 0
var _mode: int = DiscoLightTuning.Mode.FLOW
var _previous_mode: int = DiscoLightTuning.Mode.FLOW
var _mode_elapsed: float = 0.0
var _mode_duration: float = 20.0
var _transitioning: bool = false
var _transition_elapsed: float = 0.0
var _transition_duration: float = 1.25
var _transition_count: int = 0

var _current_move_kind: int = DiscoLightTuning.MotionKind.ORBIT
var _current_cycle_duration: float = 2.5
var _groove_pattern_elapsed: float = 0.0
var _groove_pattern_duration: float = 6.0
var _groove_pattern_cursor: int = 0
var _peak_cycle_elapsed: float = 0.0
var _peak_cycle_duration: float = 2.0
var _peak_cycle_cursor: int = 0

var _color_step_elapsed: float = 0.0
var _color_step_interval: float = 0.4
var _chase_cursor: int = 0
var _chase_color_cursor: int = 0
var _chase_color_direction: int = 1
var _white_cooldown: float = 0.0
var _pulse_cooldown: float = 0.0


func _init() -> void:
	_rng.seed = 9301
	_reset_director()


func light_count() -> int:
	return _lights.size()


func get_lights() -> Array[DiscoLight]:
	return _lights


func current_mode() -> int:
	return _mode


func current_mode_name() -> String:
	return _mode_name(_mode)


func cycle_step() -> int:
	return _cycle_index


func mode_elapsed() -> float:
	return _mode_elapsed


func mode_duration() -> float:
	return _mode_duration


func mode_remaining() -> float:
	return maxf(0.0, _mode_duration - _mode_elapsed)


func current_motion_kind() -> int:
	return _current_move_kind


func current_cycle_duration() -> float:
	return _current_cycle_duration


func is_transitioning() -> bool:
	return _transitioning


func transition_progress() -> float:
	if _transition_duration <= 0.0:
		return 1.0
	return clampf(_transition_elapsed / _transition_duration, 0.0, 1.0)


func transition_duration() -> float:
	return _transition_duration


func transition_count() -> int:
	return _transition_count


func set_bounds(roam_bounds: Rect2) -> void:
	bounds = Rect2(roam_bounds.position,
		Vector2(maxf(1.0, roam_bounds.size.x), maxf(1.0, roam_bounds.size.y)))
	for light in _lights:
		light.set_bounds(bounds)


func set_light_count(count: int) -> void:
	var target := maxi(0, count)
	if _lights.is_empty() and target > 0:
		_reset_director()
	while _lights.size() > target:
		var removed: DiscoLight = _lights.pop_back()
		remove_child(removed)
		removed.queue_free()
	while _lights.size() < target:
		var index := _lights.size()
		var light: DiscoLight = DiscoLightScript.new()
		light.name = "DiscoLight%d" % _next_serial
		var seed_value := 7919 * _next_serial + 17
		_next_serial += 1
		add_child(light)
		light.setup(seed_value, bounds)
		_lights.append(light)
		_initialize_light(light, index)
	if _lights.is_empty():
		_transitioning = false


func advance(delta: float) -> void:
	if delta <= 0.0 or _lights.is_empty():
		return
	var remaining := delta
	var guard := 0
	while remaining > 0.000001 and guard < 8192:
		guard += 1
		var step := minf(remaining, MAX_ADVANCE_STEP)
		_advance_step(step)
		remaining -= step


func _advance_step(delta: float) -> void:
	_advance_mode_timeline(delta)
	_advance_motion_directors(delta)
	_advance_color_chase(delta)
	for light in _lights:
		light.advance(delta)


func _reset_director() -> void:
	_cycle_index = 0
	_mode = DiscoLightTuning.MODE_SEQUENCE[0]
	_previous_mode = _mode
	_mode_elapsed = 0.0
	_mode_duration = _roll_mode_duration(_cycle_index)
	_transitioning = false
	_transition_elapsed = 0.0
	_transition_duration = DiscoLightTuning.MODE_TRANSITION_MIN
	_transition_count = 0
	_current_move_kind = DiscoLightTuning.MotionKind.ORBIT
	_current_cycle_duration = 2.5
	_groove_pattern_elapsed = 0.0
	_groove_pattern_duration = 6.0
	_groove_pattern_cursor = 0
	_peak_cycle_elapsed = 0.0
	_peak_cycle_duration = 2.0
	_peak_cycle_cursor = 0
	_reset_color_chase()


func _initialize_light(light: DiscoLight, index: int) -> void:
	var phase := _phase_for_light(index)
	light.set_mode_now(_mode, phase)
	if _mode == DiscoLightTuning.Mode.GROOVE or _mode == DiscoLightTuning.Mode.PEAK:
		light.configure_motion(_mode, _current_move_kind, _current_cycle_duration,
			phase, index % 2)


func _advance_mode_timeline(delta: float) -> void:
	if _transitioning:
		_transition_elapsed += delta
		if _transition_elapsed >= _transition_duration:
			_transitioning = false
			_transition_elapsed = _transition_duration
	_mode_elapsed += delta
	if _mode_elapsed >= _mode_duration:
		var overflow := _mode_elapsed - _mode_duration
		var next_cycle := (_cycle_index + 1) % DiscoLightTuning.MODE_SEQUENCE.size()
		_enter_cycle_step(next_cycle)
		_mode_elapsed = overflow


func _enter_cycle_step(next_cycle: int) -> void:
	var next_mode: int = DiscoLightTuning.MODE_SEQUENCE[next_cycle]
	_cycle_index = next_cycle
	_previous_mode = _mode
	_mode_elapsed = 0.0
	_mode_duration = _roll_mode_duration(_cycle_index)
	if next_mode != _mode:
		_mode = next_mode
		_transition_duration = _rng.randf_range(
			DiscoLightTuning.MODE_TRANSITION_MIN,
			DiscoLightTuning.MODE_TRANSITION_MAX)
		_transition_elapsed = 0.0
		_transitioning = true
		_transition_count += 1
		for i in _lights.size():
			var light := _lights[i]
			light.begin_mode_transition(_mode, _transition_duration, _phase_for_light(i))
		_start_mode_directors()
	else:
		# Consecutive Flow steps (end of one cycle into the next) continue
		# seamlessly; only the rolled duration changes.
		_reset_color_chase()


func _start_mode_directors() -> void:
	if _mode == DiscoLightTuning.Mode.GROOVE:
		_groove_pattern_cursor = 0
		_groove_pattern_elapsed = 0.0
		_start_groove_pattern()
		_reset_color_chase()
	elif _mode == DiscoLightTuning.Mode.PEAK:
		_peak_cycle_cursor = 0
		_peak_cycle_elapsed = 0.0
		_start_peak_cycle()
		_reset_color_chase()
	else:
		_groove_pattern_elapsed = 0.0
		_peak_cycle_elapsed = 0.0
		_reset_color_chase()


func _advance_motion_directors(delta: float) -> void:
	if _mode == DiscoLightTuning.Mode.GROOVE:
		_groove_pattern_elapsed += delta
		if _groove_pattern_elapsed >= _groove_pattern_duration:
			_groove_pattern_elapsed = fposmod(_groove_pattern_elapsed, _groove_pattern_duration)
			_start_groove_pattern()
	elif _mode == DiscoLightTuning.Mode.PEAK:
		_peak_cycle_elapsed += delta
		if _peak_cycle_elapsed >= _peak_cycle_duration:
			_peak_cycle_elapsed = fposmod(_peak_cycle_elapsed, _peak_cycle_duration)
			_start_peak_cycle()


func _start_groove_pattern() -> void:
	var groove_motion := DiscoLightTuning.GROOVE_MOTION_SEQUENCE
	_current_move_kind = groove_motion[_groove_pattern_cursor % groove_motion.size()]
	_groove_pattern_cursor += 1
	_groove_pattern_duration = _rng.randf_range(
		DiscoLightTuning.GROOVE_PATTERN_MIN,
		DiscoLightTuning.GROOVE_PATTERN_MAX)
	_current_cycle_duration = _rng.randf_range(
		DiscoLightTuning.GROOVE_CYCLE_MIN,
		DiscoLightTuning.GROOVE_CYCLE_MAX)
	_broadcast_motion(DiscoLightTuning.Mode.GROOVE)
	_chase_color_direction = -1 if _rng.randf() < 0.5 else 1


func _start_peak_cycle() -> void:
	var peak_motion := DiscoLightTuning.PEAK_MOTION_SEQUENCE
	_current_move_kind = peak_motion[_peak_cycle_cursor % peak_motion.size()]
	_peak_cycle_cursor += 1
	_peak_cycle_duration = _rng.randf_range(
		DiscoLightTuning.PEAK_CYCLE_MIN,
		DiscoLightTuning.PEAK_CYCLE_MAX)
	_current_cycle_duration = _peak_cycle_duration
	_broadcast_motion(DiscoLightTuning.Mode.PEAK)
	_chase_color_direction = -1 if _rng.randf() < 0.5 else 1


func _broadcast_motion(mode: int) -> void:
	for i in _lights.size():
		var phase := _phase_for_light(i)
		_lights[i].configure_motion(mode, _current_move_kind,
			_current_cycle_duration, phase, i % 2)


func _phase_for_light(index: int) -> float:
	var count := _lights.size()
	if count <= 1:
		return 0.0
	if _mode == DiscoLightTuning.Mode.FLOW:
		# Slight phase differences keep ambient lights from acting in lockstep.
		return clampf(0.12 + float(index) / float(count) * 0.55, 0.0, 0.8)
	# Chase modes split lights into two alternating groups spaced half a cycle.
	return 0.5 if (index % 2) != 0 else 0.0


func _reset_color_chase() -> void:
	_color_step_elapsed = 0.0
	_chase_cursor = 0
	_chase_color_cursor = _rng.randi_range(0, DiscoLightTuning.COLOR_NAMES.size() - 1)
	_chase_color_direction = -1 if _rng.randf() < 0.5 else 1
	_white_cooldown = _rng.randf_range(1.2, 2.0)
	_pulse_cooldown = _rng.randf_range(0.2, 0.45)
	_color_step_interval = _roll_color_step_interval(_mode)


func _advance_color_chase(delta: float) -> void:
	if _mode != DiscoLightTuning.Mode.GROOVE and _mode != DiscoLightTuning.Mode.PEAK:
		return
	if _white_cooldown > 0.0:
		_white_cooldown = maxf(0.0, _white_cooldown - delta)
	if _pulse_cooldown > 0.0:
		_pulse_cooldown = maxf(0.0, _pulse_cooldown - delta)
	_color_step_elapsed += delta
	var guard := 0
	while _color_step_elapsed >= _color_step_interval and guard < 16:
		guard += 1
		_color_step_elapsed -= _color_step_interval
		_perform_color_step()
		_color_step_interval = _roll_color_step_interval(_mode)


func _perform_color_step() -> void:
	var count := _lights.size()
	if count <= 0:
		return
	_chase_color_cursor = posmod(_chase_color_cursor + _chase_color_direction,
		DiscoLightTuning.COLOR_NAMES.size())
	var next_color := _chase_color_cursor
	if _mode == DiscoLightTuning.Mode.GROOVE:
		var group_count := 2 if count >= 2 else 1
		var active_group := _chase_cursor % group_count
		var fade := _rng.randf_range(
			DiscoLightTuning.GROOVE_COLOR_FADE_MIN,
			DiscoLightTuning.GROOVE_COLOR_FADE_MAX)
		for i in count:
			if group_count == 1 or (i % 2) == active_group:
				_lights[i].set_color_target(next_color, fade)
		_chase_cursor = (_chase_cursor + 1) % group_count
		return
	var active_index := _chase_cursor % count
	var active_light := _lights[active_index]
	if active_light.color_index == next_color:
		_chase_color_cursor = posmod(_chase_color_cursor + _chase_color_direction,
			DiscoLightTuning.COLOR_NAMES.size())
		next_color = _chase_color_cursor
	var fade := _rng.randf_range(
		DiscoLightTuning.PEAK_COLOR_FADE_MIN,
		DiscoLightTuning.PEAK_COLOR_FADE_MAX)
	active_light.set_color_target(next_color, fade)
	if _pulse_cooldown <= 0.0 and _rng.randf() < DiscoLightTuning.PEAK_PULSE_CHANCE:
		active_light.trigger_brightness_pulse(
			_rng.randf_range(DiscoLightTuning.PEAK_PULSE_STRENGTH_MIN,
				DiscoLightTuning.PEAK_PULSE_STRENGTH_MAX),
			_rng.randf_range(DiscoLightTuning.PEAK_PULSE_DURATION_MIN,
				DiscoLightTuning.PEAK_PULSE_DURATION_MAX))
		_pulse_cooldown = _rng.randf_range(
			DiscoLightTuning.PEAK_PULSE_COOLDOWN_MIN,
			DiscoLightTuning.PEAK_PULSE_COOLDOWN_MAX)
	if _white_cooldown <= 0.0 and _rng.randf() < DiscoLightTuning.PEAK_WHITE_ACCENT_CHANCE:
		active_light.trigger_white_accent(_rng.randf_range(
			DiscoLightTuning.PEAK_WHITE_ACCENT_DURATION_MIN,
			DiscoLightTuning.PEAK_WHITE_ACCENT_DURATION_MAX))
		_white_cooldown = _rng.randf_range(
			DiscoLightTuning.PEAK_WHITE_ACCENT_COOLDOWN_MIN,
			DiscoLightTuning.PEAK_WHITE_ACCENT_COOLDOWN_MAX)
	_chase_cursor = (_chase_cursor + 1) % count


func _roll_mode_duration(cycle_index: int) -> float:
	return _rng.randf_range(
		DiscoLightTuning.MODE_DURATION_MIN[cycle_index],
		DiscoLightTuning.MODE_DURATION_MAX[cycle_index])


func _roll_color_step_interval(mode: int) -> float:
	if mode == DiscoLightTuning.Mode.PEAK:
		return _rng.randf_range(
			DiscoLightTuning.PEAK_COLOR_STEP_MIN,
			DiscoLightTuning.PEAK_COLOR_STEP_MAX)
	if mode == DiscoLightTuning.Mode.GROOVE:
		return _rng.randf_range(
			DiscoLightTuning.GROOVE_COLOR_STEP_MIN,
			DiscoLightTuning.GROOVE_COLOR_STEP_MAX)
	return 1.0


func _mode_name(mode: int) -> String:
	if mode == DiscoLightTuning.Mode.GROOVE:
		return "groove"
	if mode == DiscoLightTuning.Mode.PEAK:
		return "peak"
	return "flow"
