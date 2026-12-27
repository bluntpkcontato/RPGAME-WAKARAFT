shader_type spatial;
// Ar quente em volta do lugar onde Zahra dorme: o único sinal de longe.
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float power = 1.0;
void fragment() {
	float up = 1.0 - UV.y;
	float wave = sin(UV.x * 190.0 + sin(up * 9.0 - TIME * 1.9) * 2.4) * 0.5 + 0.5;
	float wide = sin(UV.x * 37.0 - TIME * 0.35) * 0.5 + 0.5;
	ALBEDO = vec3(1.0, 0.93, 0.78);
	ALPHA = smoothstep(0.55, 1.0, wave) * smoothstep(0.25, 0.9, wide) * smoothstep(0.0, 0.18, up) * smoothstep(1.0, 0.35, up) * 0.22 * power;
}
