shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Ground warning of an enemy attack. Same shapes and timing as before
// (shape: 0 = circle, 1 = cone, 2 = line), two looks:
//  organic = 0: the previous clean rim + wash + sweeping crest;
//  organic = 1: the danger reads as a shadow gathering on the ground â€” a
//    darkening with a noisy, uneven edge, scuffed scratch marks that spread
//    from the attacker as the blow nears, and a broken crest. No neon fill.
uniform int shape = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float half_angle = 0.6;
uniform float line_ratio = 0.25; // line width / length
uniform vec4 edge_color : source_color = vec4(0.95, 0.54, 0.34, 0.70);
uniform vec4 fill_color : source_color = vec4(0.84, 0.28, 0.20, 0.13);
uniform vec4 crest_color : source_color = vec4(1.0, 0.80, 0.52, 0.78);
uniform vec4 shadow_color : source_color = vec4(0.24, 0.05, 0.03, 0.42);
uniform float pulse = 0.0;
uniform float fade = 1.0;
uniform int organic = 1;
uniform float seed = 0.0;
uniform float world_scale = 4.0;   // metres across the plane (for noise density)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.2 + 7.0) * 0.3 + vnoise(p * 4.7 + 13.0) * 0.15;
}

void shape_metrics(vec2 p, out float edge_dist, out float fill_metric) {
	if (shape == 0) {
		float d = length(p);
		edge_dist = 1.0 - d;
		fill_metric = d;
	} else if (shape == 1) {
		float d = length(p);
		float ang = abs(atan(p.x, -p.y));
		edge_dist = min(1.0 - d, (half_angle - ang) * max(d, 0.001));
		fill_metric = d;
	} else {
		float along = -p.y;
		float across = abs(p.x);
		edge_dist = min(min(along, 1.0 - along), line_ratio - across);
		fill_metric = clamp(along, 0.0, 1.0);
	}
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float edge_dist;
	float fill_metric;
	shape_metrics(p, edge_dist, fill_metric);

	if (organic == 0) {
		float aa = 0.014;
		float mask = smoothstep(-aa, aa, edge_dist);
		if (mask < 0.005) {
			discard;
		}
		float rim = (1.0 - smoothstep(0.0, 0.026, edge_dist)) * mask;
		float inner_etch = (1.0 - smoothstep(0.0, 0.012, abs(edge_dist - 0.058))) * 0.24 * mask;
		float rim_gather = smoothstep(0.28, 0.0, edge_dist) * 0.55 + 0.45;
		float wake = (1.0 - smoothstep(progress - 0.025, progress + 0.025, fill_metric)) * mask;
		float crest = (1.0 - smoothstep(0.0, 0.055, abs(fill_metric - progress))) * smoothstep(0.0, 0.06, progress) * mask;
		float imminent = smoothstep(0.76, 1.0, progress) * pulse;
		vec3 base_rgb = mix(fill_color.rgb, edge_color.rgb, 0.22 * wake);
		float base_alpha = fill_color.a * (0.48 * rim_gather + 0.52 * wake) * (1.0 + imminent * 0.35);
		vec3 col = mix(base_rgb, edge_color.rgb, clamp(rim + inner_etch, 0.0, 1.0));
		float alpha = max(base_alpha, (rim * edge_color.a + inner_etch * edge_color.a) * (0.85 + 0.25 * imminent));
		col = mix(col, crest_color.rgb, crest * 0.78);
		alpha = max(alpha, crest * crest_color.a * (0.68 + 0.32 * imminent));
		col = mix(col, crest_color.rgb, rim * imminent * 0.55);
		ALBEDO = col;
		ALPHA = clamp(alpha * mask * fade, 0.0, 0.82);
	} else {

	// Organic: the outline itself is eroded by noise in world-ish units.
	vec2 wp = p * world_scale * 0.5 + seed;
	float n = fbm(wp * 1.3);
	float n2 = vnoise(wp * 5.0 + 3.0);
	float ragged = edge_dist + (n - 0.5) * 0.09 + (n2 - 0.5) * 0.025;
	float mask = smoothstep(-0.02, 0.03, ragged);
	if (mask < 0.004) {
		discard;
	}
	float imminent = smoothstep(0.72, 1.0, progress) * pulse;
	// Shadow that pools inward from the edge and deepens as the blow nears.
	float pool = smoothstep(0.35, 0.0, ragged) * 0.6 + 0.4;
	float reached = 1.0 - smoothstep(progress - 0.06, progress + 0.06, fill_metric + (n - 0.5) * 0.12);
	float shadow = shadow_color.a * (0.35 + 0.65 * reached) * pool * (0.55 + 0.45 * smoothstep(0.0, 0.6, progress));

	// Scuffed scratch marks radiating from the attacker, appearing with progress.
	float ang = atan(p.x, -p.y);
	float streak = vnoise(vec2(ang * 9.0 + seed, length(p) * 2.0));
	float scratch = smoothstep(0.72, 0.9, streak) * reached * smoothstep(0.1, 0.5, progress);

	// Uneven rim: brighter where the noise is high, broken where it is low.
	// Kept mostly whole so the danger zone always reads; gaps only where noise is lowest.
	float rim = (1.0 - smoothstep(0.0, 0.05, ragged)) * mask * (0.45 + 0.55 * smoothstep(0.2, 0.5, n2 + 0.2));
	// Broken crest: a band of embers at the progress front, gaps from noise.
	float crest_d = abs(fill_metric - progress + (n - 0.5) * 0.08);
	float crest = (1.0 - smoothstep(0.0, 0.04, crest_d)) * smoothstep(0.38, 0.6, n2) * smoothstep(0.02, 0.1, progress) * mask;

	// The swept part glows faintly with the warning hue inside the shadow.
	vec3 col = mix(shadow_color.rgb, fill_color.rgb, 0.3 * reached);
	float alpha = shadow;
	col = mix(col, edge_color.rgb * 0.8, scratch * 0.7);
	alpha = max(alpha, scratch * edge_color.a * 0.45);
	col = mix(col, edge_color.rgb, rim);
	alpha = max(alpha, rim * edge_color.a * (0.75 + 0.35 * imminent));
	col = mix(col, crest_color.rgb, crest);
	alpha = max(alpha, crest * crest_color.a * (0.7 + 0.3 * imminent));
	// The last instant flares along the edge.
	col = mix(col, crest_color.rgb, rim * imminent * 0.6);
	ALBEDO = col;
	ALPHA = clamp(alpha * mask * fade, 0.0, 0.85);
	}
}
