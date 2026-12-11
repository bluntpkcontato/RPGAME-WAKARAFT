shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Subtle, painterly tactical ground telegraph: anti-aliased delicate rim,
// airy translucent wash, and a graceful luminous timing crest sweeping toward
// impact without garish neon fills or harsh strobing.
// shape: 0 = circle, 1 = cone, 2 = line (rectangle starting at the origin).
uniform int shape = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float half_angle = 0.6;
uniform float line_ratio = 0.25; // line width / length
uniform vec4 edge_color : source_color = vec4(0.95, 0.54, 0.34, 0.70);
uniform vec4 fill_color : source_color = vec4(0.84, 0.28, 0.20, 0.13);
uniform vec4 crest_color : source_color = vec4(1.0, 0.80, 0.52, 0.78);
uniform float pulse = 0.0;
uniform float fade = 1.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0; // -1..1, origin at centre
	float edge_dist = -1.0;
	float fill_metric = 0.0;

	if (shape == 0) {
		float d = length(p);
		edge_dist = 1.0 - d;
		fill_metric = d;
	} else if (shape == 1) {
		float d = length(p);
		float ang = abs(atan(p.x, -p.y));
		float radial_dist = 1.0 - d;
		float side_dist = (half_angle - ang) * max(d, 0.001);
		edge_dist = min(radial_dist, side_dist);
		fill_metric = d;
	} else {
		float along = -p.y; // 0..1
		float across = abs(p.x);
		float d_along = min(along, 1.0 - along);
		float d_across = line_ratio - across;
		edge_dist = min(d_along, d_across);
		fill_metric = clamp(along, 0.0, 1.0);
	}

	// Smooth anti-aliased outer contour (no jagged pixels).
	float aa = 0.014;
	float mask = smoothstep(-aa, aa, edge_dist);
	if (mask < 0.005) {
		discard;
	}

	// Delicate crisp outer rim + faint inner etched accent line.
	float rim = (1.0 - smoothstep(0.0, 0.026, edge_dist)) * mask;
	float inner_etch = (1.0 - smoothstep(0.0, 0.012, abs(edge_dist - 0.058))) * 0.24 * mask;

	// Airy interior gradient: lighter in the middle, gathering softly toward the rim.
	float rim_gather = smoothstep(0.28, 0.0, edge_dist) * 0.55 + 0.45;

	// Graceful sweeping timing wave: narrow luminous crest + gentle tinted wake.
	float wake = (1.0 - smoothstep(progress - 0.025, progress + 0.025, fill_metric)) * mask;
	float crest_dist = abs(fill_metric - progress);
	float crest = (1.0 - smoothstep(0.0, 0.055, crest_dist)) * smoothstep(0.0, 0.06, progress) * mask;

	// Calm organic warmth right before impact (no jarring high-frequency strobe).
	float imminent = smoothstep(0.76, 1.0, progress) * pulse;
	vec3 base_rgb = mix(fill_color.rgb, edge_color.rgb, 0.22 * wake);
	float base_alpha = fill_color.a * (0.48 * rim_gather + 0.52 * wake) * (1.0 + imminent * 0.35);

	vec3 col = mix(base_rgb, edge_color.rgb, clamp(rim + inner_etch, 0.0, 1.0));
	float alpha = max(base_alpha, (rim * edge_color.a + inner_etch * edge_color.a) * (0.85 + 0.25 * imminent));

	// Layer the soft glowing timing crest cleanly on top.
	col = mix(col, crest_color.rgb, crest * 0.78);
	alpha = max(alpha, crest * crest_color.a * (0.68 + 0.32 * imminent));

	// Subtle impact flash on the rim when progress reaches 1.0.
	col = mix(col, crest_color.rgb, rim * imminent * 0.55);

	ALBEDO = col;
	ALPHA = clamp(alpha * mask * fade, 0.0, 0.82);
}
