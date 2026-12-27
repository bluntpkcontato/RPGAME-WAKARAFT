shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Anel do jogador: linha fina no chão, puxada para a câmera só na profundidade,
// para a trilha e as pedras do piso não engolirem pedaços dele.
uniform vec4 color : source_color = vec4(0.4, 0.7, 1.0, 0.5);

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz *= 1.0 - 0.13 / max(length(view.xyz), 1.0);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float w = max(fwidth(r), 0.01);
	float line = smoothstep(0.86 - w, 0.86 + w, r) * (1.0 - smoothstep(0.97 - w, 0.97 + w, r));
	ALBEDO = color.rgb;
	ALPHA = color.a * line;
}
