shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Névoa fria que corre a meia altura do abismo.
#include "res://shaders/snow_noise.gdshaderinc"
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	float t = TIME * 0.22;
	float fog = sn_noise(p * 0.13 + vec2(t, t * 0.35)) * 0.50 + sn_noise(p * 0.31 - vec2(t * 0.8, 0.0)) * 0.32 + sn_noise(p * 0.72 + vec2(t, -t)) * 0.18;
	vec2 edge = min(UV, 1.0 - UV);
	ALBEDO = vec3(0.08, 0.36, 0.60);
	ALPHA = smoothstep(0.42, 0.78, fog) * 0.42 * smoothstep(0.0, 0.08, min(edge.x, edge.y));
}
