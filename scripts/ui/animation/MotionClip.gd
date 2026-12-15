class_name MotionClip
extends RefCounted

## A reusable motion clip backed by an engine Animation resource. The
## animation stores one value track per pose channel, so shapes can be edited
## in the Godot editor instead of being hardcoded here.

const TRACK_SCALE := 0
const TRACK_OFFSET := 1
const TRACK_ROTATION := 2
const TRACK_ALPHA := 3

var id: String = "walk_pulse"
var animation: Animation

var duration: float:
	get:
		return animation.length if animation != null else 0.01

var looping: bool:
	get:
		return animation != null and animation.loop_mode != Animation.LOOP_NONE


func _init(clip_id: String = "walk_pulse", clip_animation: Animation = null) -> void:
	id = clip_id
	animation = clip_animation


func sample(elapsed: float, phase_offset: float = 0.0, easing_override: String = "") -> Dictionary:
	if animation == null:
		return {"scale": Vector2.ONE, "offset": Vector2.ZERO, "rotation": 0.0, "alpha": 1.0}
	var cycle := elapsed / duration + phase_offset
	var t := fposmod(cycle, 1.0) if looping else clampf(cycle, 0.0, 1.0)
	if not easing_override.is_empty():
		t = Easing.of(easing_override, t)
	var time := t * duration
	return {
		"scale": animation.value_track_interpolate(TRACK_SCALE, time),
		"offset": animation.value_track_interpolate(TRACK_OFFSET, time),
		"rotation": animation.value_track_interpolate(TRACK_ROTATION, time),
		"alpha": animation.value_track_interpolate(TRACK_ALPHA, time),
	}
