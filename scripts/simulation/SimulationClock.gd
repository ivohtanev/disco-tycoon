class_name SimulationClock
extends RefCounted

## Fixed-step simulation clock, independent from render frame rate.
## Speed affects how many ticks run per real second, never the tick size.

signal ticked()
signal run_state_changed(running: bool)

const MAX_TICKS_PER_ADVANCE := 240

var tick_seconds: float = 0.25
var speed: float = 1.0
var running: bool = false
var accumulator: float = 0.0
var sim_time: float = 0.0
var real_time: float = 0.0
var tick_count: int = 0


func set_tick_seconds(value: float) -> void:
	tick_seconds = maxf(0.01, value)


func set_speed(value: float) -> void:
	speed = maxf(0.0, value)


func start() -> void:
	if not running:
		running = true
		run_state_changed.emit(true)


func pause() -> void:
	if running:
		running = false
		run_state_changed.emit(false)


func toggle_pause() -> void:
	if running:
		pause()
	else:
		start()


func reset() -> void:
	running = false
	accumulator = 0.0
	sim_time = 0.0
	real_time = 0.0
	tick_count = 0
	run_state_changed.emit(false)


func advance(real_delta: float) -> int:
	real_time += real_delta
	if not running:
		return 0
	accumulator += real_delta * speed
	var executed := 0
	while accumulator + 0.000001 >= tick_seconds and executed < MAX_TICKS_PER_ADVANCE:
		accumulator -= tick_seconds
		sim_time += tick_seconds
		tick_count += 1
		executed += 1
		ticked.emit()
	if executed >= MAX_TICKS_PER_ADVANCE:
		# Avoid a spiral of death after a long stall.
		accumulator = 0.0
	return executed


func step_once() -> void:
	sim_time += tick_seconds
	tick_count += 1
	ticked.emit()


func progress_alpha() -> float:
	if tick_seconds <= 0.0:
		return 0.0
	return clampf(accumulator / tick_seconds, 0.0, 1.0)


static func format_clock(seconds: float) -> String:
	var total := int(maxf(0.0, seconds))
	return "%02d:%02d" % [total / 60, total % 60]
