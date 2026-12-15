class_name Easing
extends RefCounted

## Named easing curves used by animation clips and the emotion engine.
## Every name maps onto an engine Tween transition; `smoothstep` uses the
## global smoothstep() helper. Input is clamped to [0, 1]; curves that
## intentionally overshoot (back) can still return values above 1.

const CURVES := {
	"linear": [Tween.TRANS_LINEAR, Tween.EASE_IN_OUT],
	"ease_in_quad": [Tween.TRANS_QUAD, Tween.EASE_IN],
	"ease_out_quad": [Tween.TRANS_QUAD, Tween.EASE_OUT],
	"ease_in_out_quad": [Tween.TRANS_QUAD, Tween.EASE_IN_OUT],
	"ease_in_cubic": [Tween.TRANS_CUBIC, Tween.EASE_IN],
	"ease_out_cubic": [Tween.TRANS_CUBIC, Tween.EASE_OUT],
	"ease_in_out_cubic": [Tween.TRANS_CUBIC, Tween.EASE_IN_OUT],
	"ease_in_out_sine": [Tween.TRANS_SINE, Tween.EASE_IN_OUT],
	"ease_in_circ": [Tween.TRANS_CIRC, Tween.EASE_IN],
	"ease_out_circ": [Tween.TRANS_CIRC, Tween.EASE_OUT],
	"ease_out_back": [Tween.TRANS_BACK, Tween.EASE_OUT],
	"ease_in_back": [Tween.TRANS_BACK, Tween.EASE_IN],
	"ease_out_bounce": [Tween.TRANS_BOUNCE, Tween.EASE_OUT],
}


static func of(easing_name: String, t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	if easing_name == "smoothstep":
		return smoothstep(0.0, 1.0, x)
	var curve: Array = CURVES.get(easing_name, [Tween.TRANS_LINEAR, Tween.EASE_IN_OUT])
	return float(Tween.interpolate_value(0.0, 1.0, x, 1.0, int(curve[0]), int(curve[1])))


static func names() -> Array[String]:
	var result: Array[String] = []
	for curve_name in CURVES.keys():
		result.append(str(curve_name))
	result.append("smoothstep")
	return result
