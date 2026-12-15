class_name MotionLibrary
extends RefCounted

## Central registry of reusable motion clips, backed by the engine
## AnimationLibrary resource at LIBRARY_PATH. Callers request a clip by id;
## adding a new animation means adding one Animation in the editor.

const LIBRARY_PATH := "res://assets/animations/motion_library.tres"
const MOTION_LIBRARY: AnimationLibrary = preload(LIBRARY_PATH)

static var _clips: Dictionary[String, MotionClip] = {}


static func get_clip(clip_id: String) -> MotionClip:
	_ensure_registered()
	var clip: MotionClip = _clips.get(clip_id)
	if clip != null:
		return clip
	return _clips.get("walk_pulse")


static func has_clip(clip_id: String) -> bool:
	_ensure_registered()
	return _clips.has(clip_id)


static func clip_ids() -> Array[String]:
	_ensure_registered()
	var ids: Array[String] = []
	for key in _clips.keys():
		ids.append(key)
	ids.sort()
	return ids


static func _ensure_registered() -> void:
	if not _clips.is_empty():
		return
	for animation_name in MOTION_LIBRARY.get_animation_list():
		var clip_id := str(animation_name)
		_clips[clip_id] = MotionClip.new(clip_id, MOTION_LIBRARY.get_animation(animation_name))
