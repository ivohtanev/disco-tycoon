shader_type canvas_item;
render_mode blend_add, unshaded;

// Volumetric sweeping disco spotlight / laser cone with atmospheric haze streaks.

uniform float anim_time = 0.0;
uniform vec4 beam_color : source_color = vec4(0.18, 0.88, 1.0, 0.42);
uniform float softness : hint_range(0.1, 2.0) = 0.65;

void fragment() {
	// UV.y = 0 at emitter source (top), UV.y = 1 at far floor edge.
	float x_centered = (UV.x - 0.5) * 2.0;
	// Narrow near emitter, widens toward floor.
	float half_width = mix(0.06, 0.96, UV.y);
	float edge = 1.0 - smoothstep(half_width * (1.0 - softness * 0.5), half_width, abs(x_centered));
	float length_fade = smoothstep(0.0, 0.05, UV.y) * (1.0 - smoothstep(0.40, 1.0, UV.y));

	// Subtle volumetric dust streaks along the beam.
	float streak1 = sin(x_centered * 9.0 + anim_time * 1.3 + UV.y * 2.5);
	float streak2 = cos(x_centered * 14.0 - anim_time * 0.9 + UV.y * 4.0);
	float dust = 0.82 + 0.18 * (streak1 * 0.5 + streak2 * 0.5);

	float alpha = edge * length_fade * dust * beam_color.a;
	COLOR = vec4(beam_color.rgb * alpha, alpha);
}
