shader_type spatial;
// Véu de luz por cima dos moradores de Zahra: gente que é lembrança.
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	float line = 0.5 + 0.5 * sin(FRAGCOORD.y * 0.35 - TIME * 3.0);
	ALBEDO = vec3(0.42, 0.78, 0.92);
	ALPHA = rim * 0.55 + 0.05 * line;
}
