class_name RevenuePopup
extends RefCounted

## Tween-driven cash popup timeline. The tween is created by the caller and
## stepped manually with simulation time, so pausing and speed changes stay in
## sync with the venue instead of running on the render clock.

const ZOOM_IN_SEC := 1.2
const HOLD_SEC := 0.5
const ZOOM_OUT_SEC := 0.8
const TOTAL_SEC := ZOOM_IN_SEC + HOLD_SEC + ZOOM_OUT_SEC
const MIN_SCALE := 0.15

var scale: float = MIN_SCALE
var fade: float = 1.0
var finished: bool = false

var _tween: Tween


func _init(tween: Tween) -> void:
	_tween = tween
	_tween.pause()
	_tween.tween_method(_set_scale, MIN_SCALE, 1.0, ZOOM_IN_SEC) \
		.set_trans(Tween.TRANS_CIRC).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(HOLD_SEC)
	_tween.tween_method(_set_scale, 1.0, MIN_SCALE, ZOOM_OUT_SEC) \
		.set_trans(Tween.TRANS_CIRC).set_ease(Tween.EASE_OUT)
	_tween.parallel().tween_method(_set_fade, 1.0, 0.0, ZOOM_OUT_SEC)
	_tween.finished.connect(func() -> void: finished = true)


func step(delta: float) -> void:
	if finished or delta <= 0.0:
		return
	_tween.custom_step(delta)


func restart() -> void:
	_tween.stop()
	scale = MIN_SCALE
	fade = 1.0
	finished = false


func kill() -> void:
	_tween.kill()


func _set_scale(value: float) -> void:
	scale = value


func _set_fade(value: float) -> void:
	fade = value
