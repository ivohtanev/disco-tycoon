class_name Easing
extends RefCounted

## Named easing curves used by animation clips and the emotion engine.
## Every function accepts normalized time in [0, 1] and returns eased time
## in [0, 1], except curves that intentionally overshoot (back).


static func of(easing_name: String, t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	match easing_name:
		"linear":
			return x
		"ease_in_quad":
			return x * x
		"ease_out_quad":
			return 1.0 - (1.0 - x) * (1.0 - x)
		"ease_in_out_quad":
			if x < 0.5:
				return 2.0 * x * x
			return 1.0 - pow(-2.0 * x + 2.0, 2.0) * 0.5
		"ease_in_cubic":
			return x * x * x
		"ease_out_cubic":
			return 1.0 - pow(1.0 - x, 3.0)
		"ease_in_out_cubic":
			if x < 0.5:
				return 4.0 * x * x * x
			return 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5
		"ease_in_out_sine":
			return -(cos(PI * x) - 1.0) * 0.5
		"ease_in_circ":
			return 1.0 - sqrt(1.0 - x * x)
		"ease_out_circ":
			return sqrt(1.0 - pow(x - 1.0, 2.0))
		"ease_out_back":
			var c1 := 1.70158
			var c3 := c1 + 1.0
			return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)
		"ease_in_back":
			var c1 := 1.70158
			var c3 := c1 + 1.0
			return c3 * x * x * x - c1 * x * x
		"ease_out_bounce":
			return _ease_out_bounce(x)
		"smoothstep":
			return x * x * (3.0 - 2.0 * x)
	return x


static func _ease_out_bounce(t: float) -> float:
	var n1 := 7.5625
	var d1 := 2.75
	if t < 1.0 / d1:
		return n1 * t * t
	if t < 2.0 / d1:
		t -= 1.5 / d1
		return n1 * t * t + 0.75
	if t < 2.5 / d1:
		t -= 2.25 / d1
		return n1 * t * t + 0.9375
	t -= 2.625 / d1
	return n1 * t * t + 0.984375


static func names() -> Array[String]:
	return [
		"linear",
		"ease_in_quad",
		"ease_out_quad",
		"ease_in_out_quad",
		"ease_in_cubic",
		"ease_out_cubic",
		"ease_in_out_cubic",
		"ease_in_out_sine",
		"ease_in_circ",
		"ease_out_circ",
		"ease_out_back",
		"ease_in_back",
		"ease_out_bounce",
		"smoothstep",
	]
