shader_type canvas_item;

// Subtle neon vignette for the venue canvas. FRAGCOORD/SCREEN_UV are in
// viewport space, so the canvas rect is passed normalized from VenueCanvas.

uniform vec4 canvas_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.35;
uniform float radius : hint_range(0.1, 1.5) = 0.85;
uniform vec3 edge_tint : source_color = vec3(0.01, 0.01, 0.03);

void fragment() {
	vec2 uv = (SCREEN_UV - canvas_rect.xy) / max(canvas_rect.zw, vec2(0.0001));
	float falloff = smoothstep(0.3, 1.0, length(uv - vec2(0.5)) / radius);
	COLOR.rgb = mix(COLOR.rgb, edge_tint, falloff * strength);
}
