class_name MotionLibrary
extends RefCounted

## Central registry of reusable motion clips. Callers request a clip by id;
## adding a new animation means registering one entry here.

static var _clips: Dictionary = {}


static func get_clip(clip_id: String) -> MotionClip:
	_ensure_registered()
	return _clips.get(clip_id, _clips["walk_pulse"])


static func has_clip(clip_id: String) -> bool:
	_ensure_registered()
	return _clips.has(clip_id)


static func clip_ids() -> Array[String]:
	_ensure_registered()
	var ids: Array[String] = []
	for key in _clips.keys():
		ids.append(str(key))
	ids.sort()
	return ids


static func _ensure_registered() -> void:
	if not _clips.is_empty():
		return
	_clips = {
		"walk_pulse": MotionClip.new("walk_pulse", 0.55, true, "ease_in_out_sine", 1.0),
		"sway": MotionClip.new("sway", 1.1, false, "ease_in_out_sine", 1.0),
		"bounce": MotionClip.new("bounce", 0.65, false, "ease_out_quad", 1.0),
		"shimmy": MotionClip.new("shimmy", 0.85, false, "ease_in_out_cubic", 1.0),
		"nod": MotionClip.new("nod", 0.7, false, "ease_in_out_quad", 1.0),
	}
