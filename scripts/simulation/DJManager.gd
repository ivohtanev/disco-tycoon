class_name DJManager
extends RefCounted

## Simulated DJ / soundtrack system. No real audio playback: it exposes
## the current track, library size and rotation timer, plus music quality
## modifiers used by arrivals, seating and stay duration.

var config: ConfigManager
var rng: SimulationRng
var logger: DecisionLogger

var current_track_id: int = 1
var rotation_remaining: float = 0.0
var total_rotations: int = 0


func _init(config_manager: ConfigManager, rng_service: SimulationRng, decision_logger: DecisionLogger) -> void:
	config = config_manager
	rng = rng_service
	logger = decision_logger


func reset() -> void:
	current_track_id = 1
	total_rotations = 0
	rotation_remaining = rotation_interval_seconds() if is_active() else 0.0
	if is_active():
		logger.log("dj", "venue", 0, "DJ system active", {
			"tracks": effective_track_count(),
			"rotation": rotation_interval_seconds(),
			"quality": music_quality(),
		})


func is_active() -> bool:
	return config.get_bool("dj_purchased")


func level_score() -> float:
	if not is_active():
		return 0.0
	var sound := config.get_int("sound_system_level")
	var equipment := config.get_int("dj_equipment_level")
	var experience := config.get_int("dj_experience_level")
	return clampf((sound * 0.4 + equipment * 0.35 + experience * 0.25) / 10.0, 0.0, 1.0)


func music_quality() -> float:
	return level_score()


func effective_track_count() -> int:
	if not is_active():
		return 0
	var base := config.get_int("available_soundtrack_count")
	var bonus := config.get_int("sound_system_level") / 3 + config.get_int("dj_equipment_level") / 3 + config.get_int("dj_experience_level") / 2
	return clampi(base + bonus, 1, 50)


func rotation_interval_seconds() -> float:
	if not is_active():
		return 0.0
	var base_minutes := config.get_float("track_rotation_interval_min")
	var sound := config.get_int("sound_system_level")
	var equipment := config.get_int("dj_equipment_level")
	var experience := config.get_int("dj_experience_level")
	var factor := clampf(1.0 - sound * 0.03 - equipment * 0.02 - experience * 0.02, 0.25, 1.0)
	return maxf(60.0, base_minutes * 60.0 * factor)


func tick(delta: float) -> void:
	if not is_active():
		rotation_remaining = 0.0
		return
	rotation_remaining -= delta
	if rotation_remaining > 0.0:
		return
	total_rotations += 1
	var tracks := effective_track_count()
	current_track_id = rng.get_stream("dj").randi_range(1, tracks)
	rotation_remaining = rotation_interval_seconds()
	logger.log("dj", "venue", 0, "Soundtrack changed", {
		"track": current_track_id,
		"tracks": tracks,
		"rotations": total_rotations,
		"next_in": rotation_remaining,
	})
