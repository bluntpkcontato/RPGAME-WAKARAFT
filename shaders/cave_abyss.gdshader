shader_type spatial;
render_mode unshaded, shadows_disabled;
// Fundo do abismo: água gelada que brilha por baixo da ponte.
#include "res://shaders/snow_noise.gdshaderinc"
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	float t = TIME * 0.10;
	float flow = sn_noise(p * 0.16 + vec2(t, -t * 0.7)) * 0.65 + sn_noise(p * 0.40 - vec2(t, 0.0)) * 0.35;
	float web = sn_crack(p * 0.30 + flow * 1.6 + vec2(-t, t));
	vec3 col = mix(vec3(0.004, 0.030, 0.10), vec3(0.010, 0.20, 0.42), smoothstep(0.25, 0.75, flow));
	col += vec3(0.20, 0.75, 0.95) * (1.0 - smoothstep(0.0, 0.22, web)) * 0.30;
	ALBEDO = col;
}
