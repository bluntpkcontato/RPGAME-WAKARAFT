shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// Barba-de-velho pendurada: UV.y = 0 no galho e 1 na ponta, que é a que balança.
global uniform vec3 occlusion_focus;
#include "res://shaders/threat_fade.gdshaderinc"
varying vec3 world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float loose = UV.y * UV.y;
	vec3 sway = vec3(sin(TIME * 0.9 + wp.x * 0.5 + wp.z * 0.3), 0.0, cos(TIME * 0.7 + wp.z * 0.6)) * 0.13 * loose;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * sway;
	world_pos = wp + sway;
}

void fragment() {
	// Fiapos: a tira rasga cada vez mais até a ponta.
	float strand = abs(fract(UV.x * 2.0 + sin(UV.y * 9.0 + UV.x * 4.0) * 0.12) - 0.5) * 2.0;
	if (strand > 1.08 - UV.y * 0.85) { discard; }
	vec3 tone = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = tone * mix(0.70, 1.10, UV.y);
	ROUGHNESS = 1.0;
	BACKLIGHT = tone * 0.35;
	vec3 focus = (VIEW_MATRIX * vec4(occlusion_focus, 1.0)).xyz;
	float mask = step(0.3, VERTEX.z - focus.z) * (1.0 - smoothstep(0.85, 1.85, length(VERTEX.xy - focus.xy)));
	mask = max(mask, threat_mask(VIEW_MATRIX, VERTEX)) * step(1.15, world_pos.y) * 0.96;
	float dither = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (mask > dither) { discard; }
}
