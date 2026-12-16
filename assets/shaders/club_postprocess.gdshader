shader_type canvas_item;

// Animal-Well-inspired atmospheric post-process for the 2D venue SubViewport:
// soft 2D neon halation/bloom, subtle CRT phosphor scanlines, and Bayer-dithered
// midnight-indigo edge falloff. Works identically in GL Compatibility and Forward+.

uniform float bloom_strength : hint_range(0.0, 1.5) = 0.46;
uniform float bloom_threshold : hint_range(0.2, 1.0) = 0.54;
uniform float bloom_spread : hint_range(0.5, 6.0) = 2.4;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.18;
uniform float vignette_radius : hint_range(0.2, 1.5) = 1.05;
uniform vec3 edge_tint : source_color = vec3(0.03, 0.025, 0.075);
uniform float scanline_strength : hint_range(0.0, 0.2) = 0.015;
uniform float chromatic_aberration : hint_range(0.0, 3.0) = 0.25;

float bayer2(vec2 p) {
	return mod(2.0 * p.x + 3.0 * p.y, 4.0);
}

float bayer4(vec2 p) {
	return 4.0 * bayer2(floor(p * 0.5)) + bayer2(p);
}

vec3 threshold_glow(vec3 c) {
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	float mask = smoothstep(bloom_threshold, 1.0, max(luma, max(c.r, max(c.g, c.b))));
	return c * mask;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 centered = UV - vec2(0.5);
	float edge_dist = dot(centered, centered);

	// Subtle edge chromatic aberration for tactile CRT/arcade lens feel.
	vec2 ca_offset = centered * px * chromatic_aberration * (1.0 + edge_dist * 3.0);
	float r = texture(TEXTURE, UV + ca_offset).r;
	float g = texture(TEXTURE, UV).g;
	float b = texture(TEXTURE, UV - ca_offset).b;
	vec4 base = vec4(r, g, b, texture(TEXTURE, UV).a);

	// 12-tap soft bloom halo around bright neon emitters, with a wide outer
	// ring for hazy club bloom without blurring the crisp pixel-art base.
	vec2 s1 = px * bloom_spread;
	vec2 s2 = px * bloom_spread * 2.1;
	vec2 s3 = px * bloom_spread * 3.4;
	vec3 halo = vec3(0.0);
	halo += threshold_glow(texture(TEXTURE, UV + vec2(s1.x, 0.0)).rgb);
	halo += threshold_glow(texture(TEXTURE, UV - vec2(s1.x, 0.0)).rgb);
	halo += threshold_glow(texture(TEXTURE, UV + vec2(0.0, s1.y)).rgb);
	halo += threshold_glow(texture(TEXTURE, UV - vec2(0.0, s1.y)).rgb);
	halo += threshold_glow(texture(TEXTURE, UV + vec2(s2.x, s2.y)).rgb) * 0.7;
	halo += threshold_glow(texture(TEXTURE, UV + vec2(-s2.x, s2.y)).rgb) * 0.7;
	halo += threshold_glow(texture(TEXTURE, UV + vec2(s2.x, -s2.y)).rgb) * 0.7;
	halo += threshold_glow(texture(TEXTURE, UV + vec2(-s2.x, -s2.y)).rgb) * 0.7;
	halo += threshold_glow(texture(TEXTURE, UV + vec2(s3.x, 0.0)).rgb) * 0.45;
	halo += threshold_glow(texture(TEXTURE, UV - vec2(s3.x, 0.0)).rgb) * 0.45;
	halo += threshold_glow(texture(TEXTURE, UV + vec2(0.0, s3.y)).rgb) * 0.45;
	halo += threshold_glow(texture(TEXTURE, UV - vec2(0.0, s3.y)).rgb) * 0.45;
	halo /= 8.6;

	vec3 col = base.rgb + halo * bloom_strength;

	// Dithered vignette (quantized bands like limited-palette 2D pixel lighting).
	float falloff = smoothstep(0.32, 1.0, length(centered) / vignette_radius);
	float dither = bayer4(floor(FRAGCOORD.xy)) / 16.0 - 0.5;
	float vignette = clamp(floor(falloff * vignette_strength * 7.0 + dither) / 7.0, 0.0, 1.0);
	col = mix(col, edge_tint, vignette);

	// Subtle phosphor scanline that spares bright neon highlights.
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	float scan = 0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159);
	col *= 1.0 - scanline_strength * scan * (1.0 - clamp(lum * 1.1, 0.0, 1.0));

	COLOR = vec4(col, base.a);
}
