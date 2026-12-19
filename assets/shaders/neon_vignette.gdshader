shader_type canvas_item;

// Neon vignette for the venue canvas: dithered edge falloff plus a very
// subtle CRT scanline, in the spirit of Animal Well's thresholded lighting.

uniform vec4 canvas_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.35;
uniform float radius : hint_range(0.1, 1.5) = 0.85;
uniform vec3 edge_tint : source_color = vec3(0.01, 0.01, 0.03);
uniform float scanline_strength : hint_range(0.0, 0.2) = 0.025;

float bayer2(vec2 p) {
	return mod(2.0 * p.x + 3.0 * p.y, 4.0);
}

float bayer4(vec2 p) {
	return 4.0 * bayer2(floor(p * 0.5)) + bayer2(p);
}

void fragment() {
	vec2 uv = (SCREEN_UV - canvas_rect.xy) / max(canvas_rect.zw, vec2(0.0001));
	float falloff = smoothstep(0.3, 1.0, length(uv - vec2(0.5)) / radius);
	float dither = bayer4(floor(FRAGCOORD.xy)) / 16.0 - 0.5;
	// Quantize the darkening into a few dithered bands instead of a smooth
	// gradient, the way limited-palette 2D lighting does.
	float vignette = floor(falloff * strength * 6.0 + dither) / 6.0;
	vignette = clamp(vignette, 0.0, 1.0);
	COLOR.rgb = mix(COLOR.rgb, edge_tint, vignette);
	float luminance = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	float scanline = 0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159);
	COLOR.rgb *= 1.0 - scanline_strength * scanline * (1.0 - clamp(luminance, 0.0, 1.0));
}
