shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Ground warning for an incoming attack. The plane is centred on the shape's
// origin; UV (0.5, 0.5) is the origin, and the attack points toward -V (up in
// UV space, which is the node's -Z axis).
// shape: 0 = circle, 1 = cone, 2 = line (rectangle starting at the origin).
uniform int shape = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float half_angle = 0.6;
uniform float line_ratio = 0.25; // line width / length
uniform vec4 edge_color : source_color = vec4(1.0, 0.28, 0.16, 0.95);
uniform vec4 fill_color : source_color = vec4(1.0, 0.18, 0.08, 0.38);
uniform float pulse = 0.0;
uniform float fade = 1.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0; // -1..1, origin at centre
	float inside = 0.0;
	float edge_dist = 1.0;
	float fill_metric = 0.0;

	if (shape == 0) {
		float d = length(p);
		inside = step(d, 1.0);
		edge_dist = 1.0 - d;
		fill_metric = d;
	} else if (shape == 1) {
		float d = length(p);
		float ang = abs(atan(p.x, -p.y));
		inside = step(d, 1.0) * step(ang, half_angle);
		edge_dist = min(1.0 - d, (half_angle - ang) * d);
		fill_metric = d;
	} else {
		// Rectangle from the origin to the top edge (-y), width = line_ratio.
		float along = -p.y; // 0..1
		float across = abs(p.x);
		inside = step(0.0, along) * step(along, 1.0) * step(across, line_ratio);
		edge_dist = min(min(along, 1.0 - along), line_ratio - across);
		fill_metric = along;
	}

	if (inside < 0.5) {
		discard;
	}

	float border = 1.0 - smoothstep(0.0, 0.045, edge_dist);
	float filled = step(fill_metric, progress);
	float glow = 0.55 + 0.45 * sin(TIME * 18.0) * pulse;
	vec4 col = fill_color * (0.45 + 0.55 * filled);
	col.a *= glow;
	col = mix(col, edge_color, border);
	ALBEDO = col.rgb;
	ALPHA = col.a * fade;
}
