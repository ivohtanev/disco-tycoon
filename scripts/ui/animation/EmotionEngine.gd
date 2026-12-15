class_name EmotionEngine
extends RefCounted

## Presentation-only emotion scheduler for seated guest groups. It keeps
## deterministic per-group timers, selects ambient motion clips and runs
## emotion bursts that swap the guest icon with a zoom-out / zoom-in bounce
## for EMOTION_DURATION seconds. It never mutates simulation state.

const RNG_SEED := 0xE30710
const EMOTION_DURATION := 2.0
const SWAP_OUT_END := 0.14
const SWAP_IN_END := 0.44
const SWAP_OUT_AGAIN := 0.86
const SWAP_BACK_END := 0.94

const EMOTION_FIRST_MIN := 7.0
const EMOTION_FIRST_MAX := 15.0
const EMOTION_REPEAT_MIN := 12.0
const EMOTION_REPEAT_MAX := 24.0
const AMBIENT_FIRST_MIN := 2.0
const AMBIENT_FIRST_MAX := 5.0
const AMBIENT_REPEAT_MIN := 5.0
const AMBIENT_REPEAT_MAX := 10.0

const AMBIENT_CLIPS: Array[String] = ["sway", "bounce", "shimmy", "nod"]
const AMBIENT_EASINGS := {
	"sway": ["ease_in_out_sine", "ease_in_out_quad"],
	"bounce": ["ease_out_quad", "ease_in_out_sine"],
	"shimmy": ["ease_in_out_cubic", "ease_in_out_sine"],
	"nod": ["ease_in_out_quad", "ease_out_cubic"],
}

var rng := RandomNumberGenerator.new()
var _states: Dictionary = {}


func _init() -> void:
	reset()


func reset() -> void:
	rng.seed = RNG_SEED
	_states.clear()


func update(state: SimulationState, delta: float) -> void:
	if state == null or delta <= 0.0:
		return
	var eligible: Dictionary = {}
	for raw_group in state.groups.values():
		var group: GuestGroup = raw_group
		if group.state != GuestGroup.State.SEATED:
			continue
		eligible[group.id] = group
	var ids: Array[int] = []
	for id in eligible.keys():
		ids.append(int(id))
	ids.sort()
	for id in ids:
		if not _states.has(id):
			_states[id] = _make_state()
		_advance_state(_states[id], eligible[id], delta)
	for id in _states.keys():
		if not eligible.has(id):
			_states.erase(id)


func get_group_visual(group_id: int) -> Dictionary:
	if not _states.has(group_id):
		return {}
	var group_state: Dictionary = _states[group_id]
	if bool(group_state["emotion_active"]):
		var progress := clampf(float(group_state["emotion_elapsed"]) / EMOTION_DURATION, 0.0, 1.0)
		var visual := _sample_emotion_visual(progress)
		visual["emotion_id"] = str(group_state["emotion_id"])
		visual["icon"] = str(group_state["emotion_icon"]) if bool(visual["show_emotion_icon"]) else ""
		visual["progress"] = progress
		visual.erase("show_emotion_icon")
		return visual
	if float(group_state["ambient_duration"]) > 0.0 and not str(group_state["ambient_clip"]).is_empty():
		var clip := MotionLibrary.get_clip(str(group_state["ambient_clip"]))
		var elapsed := clampf(float(group_state["ambient_elapsed"]), 0.0, clip.duration)
		var pose := clip.sample(elapsed, 0.0, str(group_state["ambient_easing"]))
		return {
			"pose": pose,
			"icon": "",
			"emotion_id": "",
			"ambient": str(group_state["ambient_clip"]),
			"progress": elapsed / clip.duration,
		}
	return {}


func active_emotion_count() -> int:
	var count := 0
	for id in _states.keys():
		if bool((_states[id] as Dictionary)["emotion_active"]):
			count += 1
	return count


func _make_state() -> Dictionary:
	return {
		"ambient_delay": rng.randf_range(AMBIENT_FIRST_MIN, AMBIENT_FIRST_MAX),
		"ambient_clip": "",
		"ambient_easing": "",
		"ambient_elapsed": 0.0,
		"ambient_duration": 0.0,
		"emotion_delay": rng.randf_range(EMOTION_FIRST_MIN, EMOTION_FIRST_MAX),
		"emotion_active": false,
		"emotion_elapsed": 0.0,
		"emotion_id": "",
		"emotion_icon": "",
	}


func _advance_state(group_state: Dictionary, group: GuestGroup, delta: float) -> void:
	if bool(group_state["emotion_active"]):
		group_state["emotion_elapsed"] = float(group_state["emotion_elapsed"]) + delta
		if float(group_state["emotion_elapsed"]) >= EMOTION_DURATION:
			group_state["emotion_active"] = false
			group_state["emotion_elapsed"] = 0.0
			group_state["emotion_delay"] = rng.randf_range(EMOTION_REPEAT_MIN, EMOTION_REPEAT_MAX)
			group_state["ambient_delay"] = rng.randf_range(1.0, 3.0)
		return

	group_state["emotion_delay"] = float(group_state["emotion_delay"]) - delta
	if float(group_state["emotion_delay"]) <= 0.0:
		var emotion := _pick_emotion(group)
		if not emotion.is_empty():
			group_state["emotion_active"] = true
			group_state["emotion_elapsed"] = 0.0
			group_state["emotion_id"] = str(emotion.get("id", ""))
			var icons: Array = emotion.get("icons", [])
			if not icons.is_empty():
				group_state["emotion_icon"] = str(icons[rng.randi() % icons.size()])
			else:
				group_state["emotion_icon"] = ""
			group_state["ambient_clip"] = ""
			group_state["ambient_duration"] = 0.0
			group_state["ambient_elapsed"] = 0.0
			return
		group_state["emotion_delay"] = rng.randf_range(EMOTION_FIRST_MIN, EMOTION_FIRST_MAX)

	if float(group_state["ambient_duration"]) > 0.0:
		group_state["ambient_elapsed"] = float(group_state["ambient_elapsed"]) + delta
		if float(group_state["ambient_elapsed"]) >= float(group_state["ambient_duration"]):
			group_state["ambient_clip"] = ""
			group_state["ambient_easing"] = ""
			group_state["ambient_elapsed"] = 0.0
			group_state["ambient_duration"] = 0.0
			group_state["ambient_delay"] = rng.randf_range(AMBIENT_REPEAT_MIN, AMBIENT_REPEAT_MAX)
		return

	group_state["ambient_delay"] = float(group_state["ambient_delay"]) - delta
	if float(group_state["ambient_delay"]) <= 0.0:
		var clip_id: String = AMBIENT_CLIPS[rng.randi() % AMBIENT_CLIPS.size()]
		var clip := MotionLibrary.get_clip(clip_id)
		var easings: Array = AMBIENT_EASINGS.get(clip_id, ["ease_in_out_sine"])
		group_state["ambient_clip"] = clip_id
		group_state["ambient_easing"] = str(easings[rng.randi() % easings.size()])
		group_state["ambient_elapsed"] = 0.0
		group_state["ambient_duration"] = clip.duration


func _pick_emotion(group: GuestGroup) -> Dictionary:
	var pool := EmotionCatalog.eligible(group.wealth_norm)
	var total_weight := 0.0
	for emotion in pool:
		total_weight += maxf(0.0, float(emotion.get("weight", 1.0)))
	if total_weight <= 0.0:
		return pool[0]
	var roll := rng.randf() * total_weight
	for emotion in pool:
		roll -= maxf(0.0, float(emotion.get("weight", 1.0)))
		if roll <= 0.0:
			return emotion
	return pool[pool.size() - 1]


func _sample_emotion_visual(progress: float) -> Dictionary:
	var scale := 1.0
	var offset := Vector2.ZERO
	var show_emotion_icon := true
	if progress < SWAP_OUT_END:
		scale = 1.0 - Easing.of("ease_in_quad", progress / SWAP_OUT_END)
		show_emotion_icon = false
	elif progress < SWAP_IN_END:
		var q := (progress - SWAP_OUT_END) / (SWAP_IN_END - SWAP_OUT_END)
		scale = Easing.of("ease_out_back", q)
		offset = Vector2(0.0, -6.0 * sin(PI * q))
	elif progress < SWAP_OUT_AGAIN:
		var q := (progress - SWAP_IN_END) / (SWAP_OUT_AGAIN - SWAP_IN_END)
		var hop_phase := fposmod(q * 2.0, 1.0)
		var hop := sin(PI * Easing.of("ease_out_quad", hop_phase))
		offset = Vector2(0.0, -8.0 * hop)
		scale = 1.0 + 0.07 * hop
	elif progress < SWAP_BACK_END:
		var q := (progress - SWAP_OUT_AGAIN) / (SWAP_BACK_END - SWAP_OUT_AGAIN)
		scale = 1.0 - Easing.of("ease_in_quad", q)
	else:
		var q := (progress - SWAP_BACK_END) / (1.0 - SWAP_BACK_END)
		scale = Easing.of("ease_out_bounce", q)
		show_emotion_icon = false
	return {
		"pose": {
			"scale": Vector2(scale, scale),
			"offset": offset,
			"rotation": 0.0,
			"alpha": 1.0,
		},
		"show_emotion_icon": show_emotion_icon,
	}
