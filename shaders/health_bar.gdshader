shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, blend_mix;

// Camera-facing bar used over creatures, allies and damaged structures.
uniform float ratio : hint_range(0.0, 1.0) = 1.0;
uniform vec4 fill_color : source_color = vec4(0.86, 0.22, 0.18, 1.0);
uniform vec4 back_color : source_color = vec4(0.06, 0.05, 0.05, 0.8);
uniform float visible_alpha = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float border = step(UV.x, 0.015) + step(0.985, UV.x) + step(UV.y, 0.12) + step(0.88, UV.y);
	vec4 col = UV.x <= ratio ? fill_color : back_color;
	if (border > 0.0) {
		col = vec4(0.02, 0.02, 0.02, 0.9);
	}
	ALBEDO = col.rgb;
	ALPHA = col.a * visible_alpha;
}
