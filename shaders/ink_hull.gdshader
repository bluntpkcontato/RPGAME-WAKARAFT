shader_type spatial;
// Contorno preto de bicho d'água: casco invertido opaco. Por ser opaco é desenhado antes da
// água, então a borda também aparece no vulto submerso (o contorno por stencil some ali).
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(0.02, 0.018, 0.03, 1.0);
uniform float outline_px : hint_range(0.0, 10.0) = 5.4;   // numa tela de 1080
uniform float outline_max_m = 0.13;

void vertex() {
	vec3 n_view = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip = PROJECTION_MATRIX * view;
	vec2 dir = n_view.xy / max(length(n_view.xy), 0.0001);
	float screen = max(VIEWPORT_SIZE.y / 1080.0, 0.75);
	float cap_px = outline_max_m * abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5 / max(-view.z, 0.1);
	clip.xy += dir * min(outline_px * screen, max(cap_px, 1.4 * screen)) * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
