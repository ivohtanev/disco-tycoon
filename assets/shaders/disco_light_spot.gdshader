shader_type canvas_item;
render_mode unshaded, blend_add;

// Soft, heavily diffused disco spotlight projection. A simple geometric
// shape is blurred into a low-contrast pool of true RGB light.

uniform vec3 light_color : source_color = vec3(0.90, 0.10, 0.10);
uniform int shape_type : hint_range(0, 2) = 0;
uniform float intensity : hint_range(0.0, 2.0) = 0.95;
uniform float feather : hint_range(0.1, 0.8) = 0.22;
uniform float halo_strength : hint_range(0.0, 1.2) = 0.40;

float sd_box(vec2 p, vec2 half_size) {
	vec2 q = abs(p) - half_size;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
}

float sd_circle(vec2 p, float radius) {
	return length(p) - radius;
}

float sd_triangle(vec2 p, vec2 p0, vec2 p1, vec2 p2) {
	vec2 e0 = p1 - p0;
	vec2 e1 = p2 - p1;
	vec2 e2 = p0 - p2;
	vec2 v0 = p - p0;
	vec2 v1 = p - p1;
	vec2 v2 = p - p2;
	vec2 pq0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
	vec2 pq1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
	vec2 pq2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
	float s = sign(e0.x * e2.y - e0.y * e2.x);
	vec2 d = min(min(
		vec2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
		vec2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))),
		vec2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));
	return -sqrt(d.x) * sign(d.y);
}

float shape_distance(vec2 p) {
	if (shape_type == 0) {
		return sd_box(p, vec2(0.36, 0.36));
	}
	if (shape_type == 1) {
		return sd_circle(p, 0.39);
	}
	return sd_triangle(p, vec2(0.0, -0.43), vec2(0.41, 0.34), vec2(-0.41, 0.34));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = shape_distance(p);

	// Wide feathered shape: no hard edge and no hot white core.
	float body = 1.0 - smoothstep(-feather, feather, d);
	body = pow(body, 1.15);

	// Broad atmospheric spill around the projected shape.
	float spill = exp(-max(d, 0.0) * 3.6) * halo_strength;

	// Soft circular pool so the quad border always fades to zero.
	float pool = exp(-dot(p, p) * 1.8) * 0.12;
	float edge_fade = 1.0 - smoothstep(0.70, 0.98, length(p));

	float alpha = (body * 0.62 + spill * 0.38 + pool * 0.18) * edge_fade * intensity;
	alpha = clamp(alpha, 0.0, 0.62);
	// Keep the projection true to its RGB colour instead of whitening it.
	COLOR = vec4(light_color * alpha, alpha);
}
