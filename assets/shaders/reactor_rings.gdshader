shader_type canvas_item;
render_mode blend_add, unshaded;

// Reactor-style atom rings radiating from the dancefloor: thin tilted orbital
// ellipses, travelling beads and faint pulse ripples. Drawn additively at low
// intensity above the floor and below guests so gameplay stays readable.

uniform float anim_time = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 0.55;
uniform float aspect = 1.6;

const vec3 COL_CYAN = vec3(0.13, 0.83, 0.94);
const vec3 COL_MAGENTA = vec3(1.0, 0.33, 0.66);
const vec3 COL_AMBER = vec3(1.0, 0.78, 0.35);
const vec3 COL_LIME = vec3(0.64, 0.90, 0.21);

float ellipse_ring(vec2 p, float rot, float radius, float squash, float width) {
	vec2 q = vec2(p.x * cos(rot) - p.y * sin(rot), p.x * sin(rot) + p.y * cos(rot));
	float d = length(vec2(q.x, q.y * squash)) - radius;
	return smoothstep(width, 0.0, abs(d));
}

float orbit_bead(vec2 p, float rot, float radius, float squash, float travel) {
	vec2 pos = vec2(cos(travel) * radius, sin(travel) * radius / squash);
	vec2 q = vec2(pos.x * cos(rot) - pos.y * sin(rot), pos.x * sin(rot) + pos.y * cos(rot));
	vec2 d = p - q;
	return exp(-dot(d, d) * 620.0);
}

void fragment() {
	// Aspect-corrected coordinate space, roughly -1..1 across.
	vec2 p = (UV - vec2(0.5)) * 2.0;
	p.x *= aspect;
	float r = length(p);
	float t = anim_time;

	vec3 col = vec3(0.0);
	float alpha = 0.0;

	// Three slowly precessing tilted orbits.
	float rot_a = 0.35 + 0.16 * sin(t * 0.21);
	float rot_b = -0.62 + 0.14 * sin(t * 0.17 + 1.3);
	float rot_c = 1.08 + 0.12 * sin(t * 0.19 + 2.6);
	float sq_a = 2.15;
	float sq_b = 2.35;
	float sq_c = 2.55;

	float ring_a = ellipse_ring(p, rot_a, 0.86, sq_a, 0.012);
	float ring_b = ellipse_ring(p, rot_b, 1.05, sq_b, 0.010);
	float ring_c = ellipse_ring(p, rot_c, 0.68, sq_c, 0.011);

	// Dashed outer halo ring.
	float dash = smoothstep(0.15, 0.65, sin(atan(p.y, p.x) * 18.0 - t * 0.8));
	float halo_ring = smoothstep(0.035, 0.0, abs(r - 1.28)) * dash * 0.55;

	// Pulse ripples expanding slowly from the centre.
	float ripple_phase = fract(t * 0.11);
	float ripple = smoothstep(0.045, 0.0, abs(r - (0.25 + ripple_phase * 0.95))) * (1.0 - ripple_phase) * 0.5;

	// Travelling beads.
	float bead_1 = orbit_bead(p, rot_a, 0.86, sq_a, t * 0.85);
	float bead_2 = orbit_bead(p, rot_b, 1.05, sq_b, -t * 0.65 + 2.2);
	float bead_3 = orbit_bead(p, rot_c, 0.68, sq_c, t * 1.05 + 4.1);
	float bead_4 = orbit_bead(p, rot_a, 0.86, sq_a, t * 0.85 + PI);

	vec3 c_a = COL_CYAN * (ring_a * 0.9 + bead_1 * 1.4 + bead_4 * 0.8);
	vec3 c_b = COL_MAGENTA * (ring_b * 0.85 + bead_2 * 1.4);
	vec3 c_c = COL_AMBER * (ring_c * 0.7 + bead_3 * 1.2);
	vec3 c_h = COL_LIME * (halo_ring + ripple);

	// Inner radial haze so the rings feel anchored to a glowing core.
	float haze = exp(-r * r * 2.2) * 0.10;
	col = c_a + c_b + c_c + c_h + (COL_MAGENTA + COL_CYAN) * haze;

	float edge = 1.0 - smoothstep(0.92, 1.0, max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0);
	alpha = clamp((ring_a * 0.75 + ring_b * 0.70 + ring_c * 0.6 + halo_ring + ripple
		+ bead_1 * 0.9 + bead_2 * 0.9 + bead_3 * 0.8 + bead_4 * 0.6 + haze) * edge, 0.0, 1.0);
	COLOR = vec4(col * intensity * 1.15, alpha * intensity);
}
