class_name RevenuePopup
extends RefCounted

## Timeline of the cash popup drawn above a paying guest. The popup zooms in
## with easeOutCirc, holds, then zooms out with easeOutCirc. The timeline is
## driven by the marker age, interpolated between simulation ticks so it stays
## smooth at any frame rate.

const ZOOM_IN_SEC := 1.2
const HOLD_SEC := 0.5
const ZOOM_OUT_SEC := 0.8
const TOTAL_SEC := ZOOM_IN_SEC + HOLD_SEC + ZOOM_OUT_SEC
const MIN_SCALE := 0.15


static func age_seconds(max_ttl: float, ttl: float, progress_alpha: float,
		tick_seconds: float) -> float:
	# Markers age once per simulation tick; blend the partial tick in so the
	# popup animates on every rendered frame instead of stepping four times a
	# second at the default 0.25 s tick.
	var total := maxf(0.01, max_ttl)
	var remaining := clampf(ttl, 0.0, total)
	return (total - remaining) + clampf(progress_alpha, 0.0, 1.0) * maxf(0.0, tick_seconds)


static func scale_at(age: float) -> float:
	var t := maxf(age, 0.0)
	if t < ZOOM_IN_SEC:
		return MIN_SCALE + (1.0 - MIN_SCALE) * Easing.of("ease_out_circ", t / ZOOM_IN_SEC)
	if t < ZOOM_IN_SEC + HOLD_SEC:
		return 1.0
	var out := clampf((t - ZOOM_IN_SEC - HOLD_SEC) / ZOOM_OUT_SEC, 0.0, 1.0)
	return 1.0 - (1.0 - MIN_SCALE) * Easing.of("ease_out_circ", out)


static func fade_at(age: float) -> float:
	var t := maxf(age, 0.0)
	if t < ZOOM_IN_SEC + HOLD_SEC:
		return 1.0
	var out := clampf((t - ZOOM_IN_SEC - HOLD_SEC) / ZOOM_OUT_SEC, 0.0, 1.0)
	return 1.0 - out


static func is_finished(age: float) -> bool:
	return age >= TOTAL_SEC
