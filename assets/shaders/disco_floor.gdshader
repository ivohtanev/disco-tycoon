shader_type canvas_item;
render_mode blend_add, unshaded;

// Reactive LED disco dancefloor tile shader.

uniform float anim_time = 0.0;
uniform float intensity : hint_range(0.0, 2.0) = 0.85;
uniform float bpm_speed : hint_range(0.5, 6.0) = 2.2;
uniform vec2 grid_cells = vec2(8.0, 5.0);

vec3 palette(float t) {
	vec3 a = vec3(0.5, 0.5, 0.5);
	vec3 b = vec3(0.5, 0.5, 0.5);
	vec3 c = vec3(1.0, 1.0, 1.0);
	vec3 d = vec3(0.00, 0.33, 0.67);
	return a + b * cos(6.28318 * (c * t + d));
}

void fragment() {
	vec2 scaled = UV * grid_cells;
	vec2 cell_id = floor(scaled);
	vec2 cell_uv = fract(scaled);

	// Soft elliptical fade so the dancefloor blends organically into the room.
	vec2 dist_center = (UV - vec2(0.5)) * 2.0;
	float radial_fade = 1.0 - smoothstep(0.62, 1.05, length(dist_center));

	// Tile inner bezel & glowing rim.
	vec2 border = min(cell_uv, 1.0 - cell_uv);
	float tile_mask = smoothstep(0.05, 0.13, min(border.x, border.y));
	float rim_glow = smoothstep(0.03, 0.09, min(border.x, border.y)) * (1.0 - smoothstep(0.10, 0.22, min(border.x, border.y)));
	float inner_glow = 1.0 - smoothstep(0.0, 0.72, length(cell_uv - vec2(0.5)));

	// Deterministic per-tile phase + wave sweep + beat pulse.
	float beat = 0.58 + 0.42 * pow(0.5 + 0.5 * sin(anim_time * bpm_speed * 3.14159), 2.0);
	float wave = sin(cell_id.x * 0.7 + anim_time * 1.4) + cos(cell_id.y * 0.85 - anim_time * 1.1);
	float checker = mod(cell_id.x + cell_id.y, 2.0);
	float hue = fract(wave * 0.14 + anim_time * 0.09 + checker * 0.22);

	vec3 led_color = mix(vec3(0.12, 0.88, 0.98), vec3(0.98, 0.28, 0.68), palette(hue).r);
	led_color = mix(led_color, palette(hue + 0.35), 0.55);

	float flicker = 0.62 + 0.38 * sin(anim_time * 3.5 + dot(cell_id, vec2(12.9898, 78.233)));
	float brightness = (tile_mask * (0.28 + 0.62 * inner_glow) + rim_glow * 0.55) * beat * flicker * radial_fade * intensity;

	COLOR = vec4(led_color * brightness, brightness);
}
