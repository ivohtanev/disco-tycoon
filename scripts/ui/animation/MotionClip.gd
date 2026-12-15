class_name MotionClip
extends RefCounted

## A reusable motion clip. Shapes are pure functions of normalized time, so
## the same clip can drive any sprite or icon. Easing is applied inside the
## shape and can be overridden per playback, keeping motion and timing
## orthogonal.

var id: String = "walk_pulse"
var duration: float = 0.55
var looping: bool = true
var easing: String = "ease_in_out_sine"
var amplitude: float = 1.0


func _init(clip_id: String = "walk_pulse", clip_duration: float = 0.55, is_looping: bool = true,
		clip_easing: String = "ease_in_out_sine", clip_amplitude: float = 1.0) -> void:
	id = clip_id
	duration = maxf(0.01, clip_duration)
	looping = is_looping
	easing = clip_easing
	amplitude = clip_amplitude


func sample(elapsed: float, phase_offset: float = 0.0, easing_override: String = "") -> Dictionary:
	var curve := easing_override if not easing_override.is_empty() else easing
	var cycle := elapsed / duration + phase_offset
	var t := fposmod(cycle, 1.0) if looping else clampf(cycle, 0.0, 1.0)
	var pose := {
		"scale": Vector2.ONE,
		"offset": Vector2.ZERO,
		"rotation": 0.0,
		"alpha": 1.0,
	}
	match id:
		"walk_pulse":
			var rise := 1.0 - absf(t * 2.0 - 1.0)
			var eased := Easing.of(curve, rise)
			var pulse_scale := lerpf(0.93, 1.09, eased)
			var intensity := 0.6 + 0.4 * amplitude
			pulse_scale = lerpf(1.0, pulse_scale, intensity)
			pose["scale"] = Vector2(pulse_scale, pulse_scale)
			pose["offset"] = Vector2(0.0, -3.2 * amplitude * eased)
		"sway":
			var envelope := Easing.of(curve, sin(PI * t))
			pose["rotation"] = deg_to_rad(11.0 * amplitude) * sin(TAU * t) * envelope
		"bounce":
			var lift := sin(PI * Easing.of(curve, t))
			pose["offset"] = Vector2(0.0, -9.0 * amplitude * lift)
			var boing := 1.0 + 0.08 * amplitude * lift
			pose["scale"] = Vector2(boing, boing)
		"shimmy":
			var envelope := Easing.of(curve, sin(PI * t))
			var swing := sin(TAU * 2.0 * t)
			pose["offset"] = Vector2(4.5 * amplitude * swing * envelope, 0.0)
			pose["rotation"] = deg_to_rad(5.0 * amplitude) * sin(TAU * 2.0 * t + PI * 0.5) * envelope
		"nod":
			var squash := Easing.of(curve, sin(PI * t))
			pose["scale"] = Vector2(1.0 + 0.07 * amplitude * squash, 1.0 - 0.10 * amplitude * squash)
			pose["offset"] = Vector2(0.0, 1.5 * amplitude * squash)
	return pose
