shader_type canvas_item;
render_mode blend_add, unshaded;

// Crisp Reactor-style neon energy orb: hot core, concentric rings, rotating
// broken arcs, a tilted orbit and two travelling sparks. Rendered additively.

uniform vec3 primary_color : source_color = vec3(0.13, 0.83, 0.94);
uniform vec3 accent_color : source_color = vec3(1.0, 0.42, 0.72);
uniform float anim_time = 0.0;
uniform float phase = 0.0;
uniform float intensity : hint_range(0.0, 3.0) = 1.0;
uniform float pulse : hint_range(0.0, 2.0) = 1.0;

float ring(float d, float r, float w) {
	return smoothstep(w, 0.0, abs(d - r));
}

float blob(vec2 p, vec2 c, float k) {
	vec2 d = p - c;
	return exp(-dot(d, d) * k);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float t = anim_time + phase;

	// Small white-hot core and a tight tinted pool (kept below clipping so
	// neighbouring orbs blend into secondary hues instead of white blowouts).
	float core = exp(-r * r * 190.0);
	float glow = exp(-r * r * 10.5) * 0.17;

	// Solid inner ring, animated dash rhythm on the outer rings.
	float breathe = 0.92 + 0.08 * sin(t * 2.1);
	float ring_in = ring(r, 0.46 * breathe, 0.020);
	float ring_mid = ring(r, 0.62, 0.022) * (0.35 + 0.65 * smoothstep(-0.3, 0.55, sin(ang * 2.0 + t * 1.25)));
	float ring_out = ring(r, 0.80, 0.018) * (0.25 + 0.75 * smoothstep(0.15, 0.8, sin(ang * 3.0 - t * 1.6 + 0.9)));

	// Tilted elliptical orbit.
	float tilt = 0.55 + 0.18 * sin(t * 0.23);
	vec2 q = vec2(p.x * cos(tilt) - p.y * sin(tilt), p.x * sin(tilt) + p.y * cos(tilt));
	vec2 ell = vec2(q.x, q.y * 2.35);
	float orbit_ring = ring(length(ell), 0.74, 0.024) * 0.75;

	// Travelling sparks along the tilted orbit and the outer ring.
	vec2 s1 = vec2(cos(t * 1.10), sin(t * 1.10) * 0.425);
	s1 = vec2(s1.x * cos(tilt) - s1.y * sin(tilt), s1.x * sin(tilt) + s1.y * cos(tilt));
	vec2 s2 = vec2(cos(-t * 0.85 + 2.2), sin(-t * 0.85 + 2.2)) * 0.80;
	float spark1 = blob(p, s1, 320.0) * 1.35;
	float spark2 = blob(p, s2, 260.0) * 0.95;
	float nodes = ring(r, 0.80, 0.050) * pow(max(0.0, sin(ang * 4.0 + PI * 0.25)), 8.0) * 0.8;

	float edge_fade = 1.0 - smoothstep(0.86, 1.0, r);
	vec3 col = primary_color * (glow + ring_in * 0.80 + ring_mid * 0.85 + ring_out * 0.62 + orbit_ring * 0.50 + nodes)
		+ accent_color * (ring_out * 0.42 + spark2 + nodes * 0.45)
		+ vec3(1.0, 0.97, 0.94) * (core * 0.92 + spark1 * 0.85);
	float a = clamp((core * 1.2 + glow * 2.0 + ring_in + ring_mid + ring_out * 0.8 + orbit_ring + spark1 + spark2 + nodes) * edge_fade, 0.0, 1.0);
	COLOR = vec4(col * intensity * pulse * 1.25, a);
}
