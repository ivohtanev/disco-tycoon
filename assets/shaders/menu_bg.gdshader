shader_type canvas_item;

// Animated nightclub atmosphere background for MainMenu:
// perspective LED dancefloor tiles, sweeping spotlight beams, disco mist,
// and subtle Animal-Well-style scanlines + dithered vignette.

uniform float u_time = 0.0;

vec3 neon_palette(float t) {
	vec3 c1 = vec3(0.13, 0.83, 0.94); // cyan
	vec3 c2 = vec3(0.96, 0.25, 0.62); // magenta
	vec3 c3 = vec3(0.58, 0.38, 0.98); // violet
	float f = fract(t) * 3.0;
	if (f < 1.0) return mix(c1, c2, f);
	if (f < 2.0) return mix(c2, c3, f - 1.0);
	return mix(c3, c1, f - 2.0);
}

void fragment() {
	vec2 uv = UV;
	vec3 col = vec3(0.022, 0.024, 0.055);

	// Upper wall glow & ambient club haze.
	float horizon = 0.48;
	float wall_glow = exp(-abs(uv.y - horizon) * 6.5) * 0.35;
	col += mix(vec3(0.18, 0.08, 0.38), vec3(0.05, 0.24, 0.42), uv.x) * wall_glow;

	// Perspective LED floor below horizon.
	if (uv.y > horizon) {
		float depth = max(0.04, uv.y - horizon);
		float z = 0.35 / depth;
		float px = (uv.x - 0.5) * z * 2.4;
		float pz = z + u_time * 0.45;
		vec2 cell = floor(vec2(px, pz) * 2.2);
		vec2 fuv = fract(vec2(px, pz) * 2.2);
		vec2 b = min(fuv, 1.0 - fuv);
		float tile = smoothstep(0.05, 0.14, min(b.x, b.y));
		float pulse = 0.45 + 0.55 * sin(u_time * 2.8 + cell.x * 0.9 + cell.y * 0.7);
		float hue = fract(cell.x * 0.13 + cell.y * 0.09 + u_time * 0.07);
		vec3 tile_col = neon_palette(hue) * tile * pulse;
		float dist_fade = smoothstep(horizon, horizon + 0.16, uv.y) * exp(-depth * 0.8);
		col += tile_col * dist_fade * 0.42;
	}

	// Two sweeping volumetric spotlights from the ceiling truss.
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		vec2 origin = vec2(fi == 0.0 ? 0.22 : 0.78, -0.05);
		float angle = (fi == 0.0 ? 0.38 : -0.38) + sin(u_time * (0.7 + fi * 0.25) + fi * 2.1) * 0.36;
		vec2 dir = vec2(sin(angle), cos(angle));
		vec2 to_px = uv - origin;
		float proj = dot(to_px, dir);
		if (proj > 0.0) {
			float perp = abs(to_px.x * dir.y - to_px.y * dir.x);
			float cone_w = 0.02 + proj * 0.22;
			float beam = (1.0 - smoothstep(cone_w * 0.35, cone_w, perp)) * exp(-proj * 1.15);
			vec3 beam_col = fi == 0.0 ? vec3(0.13, 0.83, 0.94) : vec3(0.96, 0.28, 0.65);
			col += beam_col * beam * 0.26;
		}
	}

	// Soft disco mirror-ball dust sparkles.
	vec2 grid = floor(uv * vec2(80.0, 45.0));
	float rnd = fract(sin(dot(grid, vec2(12.9898, 78.233))) * 43758.5453);
	if (rnd > 0.986 && uv.y < 0.75) {
		float twinkle = pow(0.5 + 0.5 * sin(u_time * 3.0 + rnd * 80.0), 3.0);
		col += vec3(0.7, 0.88, 1.0) * twinkle * 0.35;
	}

	// Subtle vignette + scanline.
	float vig = smoothstep(0.35, 1.1, length(uv - vec2(0.5)) * 1.25);
	col *= 1.0 - vig * 0.55;
	col *= 1.0 - 0.04 * (0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159));

	COLOR = vec4(col, 1.0);
}
