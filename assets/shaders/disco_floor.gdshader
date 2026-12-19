shader_type canvas_item;
render_mode blend_add, unshaded;

// Reactor-inspired LED dancefloor: crisp chamfered tiles with luminous
// rims, hot diamond cores and a bright 4-colour neon palette (cyan, magenta,
// amber, lime) pulse-synced to the DJ. Additive over the dark floor tile.

uniform float anim_time = 0.0;
uniform float intensity : hint_range(0.0, 2.0) = 0.85;
uniform float bpm_speed : hint_range(0.5, 6.0) = 2.2;
uniform vec2 grid_cells = vec2(8.0, 5.0);

vec3 tile_color(float idx) {
	float k = mod(idx, 4.0);
	if (k < 0.5) {
		return vec3(0.10, 0.86, 1.00); // cyan
	}
	if (k < 1.5) {
		return vec3(1.00, 0.26, 0.68); // magenta
	}
	if (k < 2.5) {
		return vec3(1.00, 0.76, 0.26); // amber
	}
	return vec3(0.64, 0.94, 0.22); // lime
}

void fragment() {
	vec2 scaled = UV * grid_cells;
	vec2 id = floor(scaled);
	vec2 uv = fract(scaled);
	vec2 c = uv - 0.5;
	vec2 dc = abs(c);

	// Chamfered tile outline: crisp bevel + thin glowing rim + inner fill.
	float edge = 0.5 - max(dc.x, dc.y);
	float corner = dc.x + dc.y;
	float inside = smoothstep(0.018, 0.040, edge) * smoothstep(0.97, 0.90, corner);
	float rim = inside * (1.0 - smoothstep(0.055, 0.085, edge));
	float inner = inside * smoothstep(0.02, 0.16, edge - 0.03);
	float diamond = clamp(0.215 - corner * 0.72, 0.0, 1.0);
	float core = smoothstep(0.0, 0.030, diamond);
	float core_hot = smoothstep(0.040, 0.0, abs(diamond - 0.035)) * 0.55;

	// Beat + travelling wave selects the tile hue in clean 4-colour steps.
	float beat_phase = anim_time * bpm_speed * 3.14159;
	float beat = 0.62 + 0.38 * pow(0.5 + 0.5 * sin(beat_phase), 2.0);
	float step_wave = floor(fract(anim_time * 0.19) * 4.0);
	float ring_idx = mod(id.x + id.y * 2.0 + step_wave, 4.0);
	float local_phase = fract(anim_time * 0.42 + (id.x * 0.17 + id.y * 0.31));
	float flicker = 0.84 + 0.16 * sin(anim_time * 2.4 + id.x * 1.7 + id.y * 2.3);

	vec3 base = tile_color(ring_idx);
	vec3 accent = tile_color(ring_idx + 1.0);

	// Tile body: very dim tinted glass so the floor stays visible underneath.
	vec3 col = base * (inner * 0.15 + rim * 0.72);
	col += accent * core * 0.62;
	col += vec3(1.0, 0.96, 0.92) * core_hot * (0.8 + 0.2 * beat);
	// Small hot pinprick at the tile centre.
	float pin = exp(-dot(c, c) * 180.0);
	col += mix(base, vec3(1.0), 0.55) * pin * 0.85;

	// Subtle outer-frame bevel along the dancefloor perimeter.
	vec2 cell_edge = min(scaled, grid_cells - scaled);
	float frame = smoothstep(0.0, 0.06, min(cell_edge.x, cell_edge.y));
	col *= frame;

	float pulse = beat * flicker;
	float alpha = clamp((inside * 0.20 + rim * 0.85 + core * 0.55 + pin * 0.8) * frame, 0.0, 1.0);
	COLOR = vec4(col * intensity * pulse, alpha * pulse);
}
