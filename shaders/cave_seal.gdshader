shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Véu do selo rúnico: a barreira de luz que fecha a passagem até o enigma ser
// resolvido. Faixas sobem devagar e o véu some no alto.

uniform vec3 tint : source_color = vec3(0.4, 0.85, 0.9);
uniform float strength = 1.0;

void fragment() {
	float up = 1.0 - UV.y;
	float bands = smoothstep(0.55, 1.0, sin(up * 17.0 - TIME * 2.3 + sin(UV.x * 9.0 + TIME * 1.1) * 1.3));
	float rise = smoothstep(0.7, 1.0, sin(UV.x * 31.0) * sin(up * 6.0 - TIME * 1.6));
	float side = smoothstep(0.0, 0.08, UV.x) * smoothstep(0.0, 0.08, 1.0 - UV.x);
	float fade = pow(1.0 - up, 1.3);
	ALBEDO = tint;
	ALPHA = clamp((0.16 + bands * 0.3 + rise * 0.25) * fade * side + smoothstep(0.06, 0.0, up) * 0.6, 0.0, 1.0) * strength;
}
