shader_type spatial;
// Contorno preto dos pássaros: casco invertido (ink_hull) com a mesma pose da malha.
render_mode unshaded, cull_front, shadows_disabled;
#include "res://shaders/bird.gdshaderinc"

uniform vec4 outline_color : source_color = vec4(0.02, 0.018, 0.03, 1.0);
uniform float outline_px : hint_range(0.0, 10.0) = 2.4;   // numa tela de 1080
uniform float outline_max_m = 0.012;

void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	bird_pose(v, n, UV, INSTANCE_CUSTOM);
	vec3 n_view = normalize((MODELVIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec4 view = MODELVIEW_MATRIX * vec4(v, 1.0);
	// Um pouco atrás do pássaro: contorna a silhueta, sem riscar o vão entre as penas.
	vec4 clip = PROJECTION_MATRIX * vec4(view.xyz * (1.0 + 0.09 / max(-view.z, 0.5)), 1.0);
	vec2 dir = n_view.xy / max(length(n_view.xy), 0.0001);
	float screen = max(VIEWPORT_SIZE.y / 1080.0, 0.75);
	float cap_px = outline_max_m * abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5 / max(-view.z, 0.1);
	clip.xy += dir * min(outline_px * screen, max(cap_px, 0.9 * screen)) * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
