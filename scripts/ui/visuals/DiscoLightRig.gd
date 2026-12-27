class_name DiscoLightRig
extends Node2D

## Owns the reusable DiscoLight instances and the alternating club effect
## loop: 5 seconds of normal motion and timing, then 1.5 seconds of fast
## motion and timing, repeating forever.

const DiscoLightScript = preload("res://scripts/ui/visuals/DiscoLight.gd")

const MAX_LIGHTS := 5
const NORMAL_DURATION := 5.0
const FAST_DURATION := 1.5

var bounds: Rect2 = Rect2(0.0, 0.0, 100.0, 100.0)
var fast_mode: bool = false
var _phase_elapsed: float = 0.0
var _lights: Array[DiscoLight] = []
var _next_serial: int = 1


func light_count() -> int:
	return _lights.size()


func get_lights() -> Array[DiscoLight]:
	return _lights


func set_bounds(roam_bounds: Rect2) -> void:
	bounds = Rect2(roam_bounds.position,
		Vector2(maxf(1.0, roam_bounds.size.x), maxf(1.0, roam_bounds.size.y)))
	for light in _lights:
		light.set_bounds(bounds)


func set_light_count(count: int) -> void:
	var target := clampi(count, 0, MAX_LIGHTS)
	if _lights.is_empty() and target > 0:
		_phase_elapsed = 0.0
		_set_fast_mode(false)
	while _lights.size() > target:
		var removed: DiscoLight = _lights.pop_back()
		remove_child(removed)
		removed.queue_free()
	while _lights.size() < target:
		var light: DiscoLight = DiscoLightScript.new()
		light.name = "DiscoLight%d" % _next_serial
		var seed_value := 7919 * _next_serial + 17
		_next_serial += 1
		add_child(light)
		light.setup(seed_value, bounds)
		light.set_fast_mode(fast_mode)
		_lights.append(light)


func advance(delta: float) -> void:
	if delta <= 0.0 or _lights.is_empty():
		return
	var remaining := delta
	var guard := 0
	while remaining > 0.0 and guard < 1024:
		guard += 1
		var phase_duration := FAST_DURATION if fast_mode else NORMAL_DURATION
		var phase_remaining := maxf(0.0, phase_duration - _phase_elapsed)
		if remaining >= phase_remaining:
			_advance_lights(phase_remaining)
			remaining -= phase_remaining
			_phase_elapsed = 0.0
			_set_fast_mode(not fast_mode)
		else:
			_advance_lights(remaining)
			_phase_elapsed += remaining
			remaining = 0.0


func _advance_lights(delta: float) -> void:
	if delta <= 0.0:
		return
	for light in _lights:
		light.advance(delta)


func _set_fast_mode(enabled: bool) -> void:
	fast_mode = enabled
	for light in _lights:
		light.set_fast_mode(enabled)
