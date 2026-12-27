shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;
// Cúpula lapidada da barreira: vidro quase limpo no meio, facetas e borda acesas.
uniform vec4 color : source_color = vec4(0.6, 0.85, 1.0, 1.0);
#include "res://shaders/power_ink.gdshaderinc"
uniform float power = 1.0;

void fragment() {
	vec3 ink_n = normalize(NORMAL);
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 1.6);
	float glint = pow(max(dot(n, normalize(vec3(sin(TIME * 1.3) * 0.6, 0.7, 0.6))), 0.0), 14.0);
	ALBEDO = color.rgb * (0.8 + rim * 0.9) + vec3(glint * 0.8);
	ALPHA = clamp((0.09 + rim * 0.62 + glint * 0.5) * power, 0.0, 0.9);
	float line = 1.0 - smoothstep(0.16, 0.24, abs(dot(ink_n, VIEW)));
	ALBEDO = mix(ALBEDO, INK, line * 0.85);
	ALPHA = max(ALPHA, line * 0.8 * power);
}
