shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, blend_mix;

// Camera-facing row of diamonds over a creature: the combo marks it carries.
uniform int count = 0;
uniform int total = 3;
uniform vec4 lit_color : source_color = vec4(0.42, 0.89, 1.0, 1.0);
uniform vec4 full_color : source_color = vec4(1.0, 0.86, 0.32, 1.0);
uniform vec4 empty_color : source_color = vec4(0.07, 0.08, 0.11, 0.78);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float cell = UV.x * float(total);
	int index = int(floor(cell));
	vec2 p = vec2(fract(cell) - 0.5, UV.y - 0.5) * 2.0;
	float d = abs(p.x) / 0.86 + abs(p.y) / 0.96;
	if (d > 1.0) {
		discard;
	}
	bool full = count >= total;
	vec4 col = index < count ? (full ? full_color : lit_color) : empty_color;
	if (d > 0.72) {
		col = vec4(0.02, 0.02, 0.03, 0.95);
	} else if (full) {
		// Full: the row flashes, "burst it now".
		col.rgb = mix(col.rgb, vec3(1.0), (0.5 + 0.5 * sin(TIME * 10.0)) * 0.55);
	}
	ALBEDO = col.rgb;
	ALPHA = col.a;
}
