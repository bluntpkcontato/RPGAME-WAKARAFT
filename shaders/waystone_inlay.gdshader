shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float charge : hint_range(0.0, 1.0) = 0.0;

float stroke(float distance, float width) {
	return 1.0 - smoothstep(width, width + 0.004, abs(distance));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float sections = smoothstep(0.13, 0.26, abs(sin(angle * 6.0)));
	float outer = stroke(r - 0.82, 0.008) * sections;
	float inner = stroke(r - 0.72, 0.005) * smoothstep(0.34, 0.51, abs(sin(angle * 6.0)));
	float spokes = stroke(sin(angle * 6.0), 0.044) * smoothstep(0.64, 0.67, r) * (1.0 - smoothstep(0.88, 0.91, r));
	float diamond = stroke((abs(p.x) + abs(p.y)) - 0.29, 0.009);
	float engraving = max(max(outer, inner), max(spokes, diamond));
	float sweep = 0.80 + 0.20 * cos(angle * 2.0 - TIME * 0.46);
	ALBEDO = mix(vec3(0.50, 0.36, 0.22), vec3(0.29, 0.92, 0.79), charge);
	EMISSION = ALBEDO * charge * sweep * 0.85;
	ALPHA = engraving * mix(0.47, 0.86, charge);
}
