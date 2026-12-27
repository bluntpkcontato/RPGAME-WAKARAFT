shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Fogo-fátuo: chama fria que vaga rente à água, só de noite.
uniform float night : hint_range(0.0, 1.0) = 0.0;
varying float beat;

void vertex() {
	float s = float(INSTANCE_ID) * 2.399;
	vec3 centre = MODEL_MATRIX[3].xyz;
	centre += vec3(sin(TIME * 0.23 + s) * 1.6, 0.35 + sin(TIME * 0.7 + s * 2.0) * 0.28, cos(TIME * 0.19 + s * 1.7) * 1.6);
	beat = 0.55 + 0.45 * sin(TIME * 0.9 + s * 3.0);
	vec4 view = VIEW_MATRIX * vec4(centre, 1.0);
	view.xy += VERTEX.xy * vec2(1.0, 1.35);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	c.y += 0.25;
	c.x += sin(c.y * 4.0 + TIME * 3.0) * 0.10 * (0.6 - c.y);
	float d = length(c * vec2(1.0 + max(-c.y, 0.0) * 1.3, 0.85));
	float core = 1.0 - smoothstep(0.05, 0.22, d);
	float halo = pow(max(1.0 - d, 0.0), 3.0);
	ALBEDO = (vec3(0.75, 1.0, 0.85) * core * 1.6 + vec3(0.12, 0.75, 0.50) * halo) * beat * night;
}
