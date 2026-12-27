shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, specular_disabled, diffuse_lambert_wrap;
// Névoa de poof.gd: bolas macias que se somam. Some pela borda, sem contorno de pedra.
instance uniform vec4 puff_color : source_color = vec4(0.6, 0.55, 0.75, 1.0);
instance uniform float puff_alpha = 1.0;
instance uniform float seed = 0.0;

void vertex() {
	float wave = sin(VERTEX.x * 5.0 + seed) * sin(VERTEX.y * 6.0 + seed * 1.7) * sin(VERTEX.z * 5.0 + seed * 0.6);
	VERTEX *= 1.0 + 0.22 * wave;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = puff_color.rgb;
	ROUGHNESS = 1.0;
	EMISSION = puff_color.rgb * 0.10;
	ALPHA = smoothstep(0.05, 0.95, facing) * puff_alpha;
}
