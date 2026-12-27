shader_type spatial;
render_mode shadows_disabled, specular_disabled, cull_disabled;
// Poeira do vfx_pool.gd: nuvem facetada iluminada pela cena, que se desmancha em farrapos.
// INSTANCE_CUSTOM = (semente, idade 0..1).
#include "res://shaders/fire_ramp.gdshaderinc"
varying vec2 info;
varying vec3 at;

void vertex() {
	info = INSTANCE_CUSTOM.xy;
	vec3 v = VERTEX;
	vec3 seed = vec3(info.x * 57.0, -info.y * 0.9, info.x * 19.0);
	v *= 0.62 + 0.95 * fire_noise(v * 3.1 + seed);
	at = v * 3.4 + seed * 2.0;
	VERTEX = v;
}

void fragment() {
	float grain = fire_noise(at) * 0.88 + fire_noise(at * 2.6) * 0.12;
	if (grain < (info.y - 0.12) * 0.86) {
		discard;
	}
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = n;
	vec3 tone = pow(COLOR.rgb, vec3(2.2)) * (0.72 + 0.4 * grain);      // a cor das cópias chega em sRGB
	ALBEDO = tone;
	ROUGHNESS = 1.0;
	EMISSION = tone * 0.12;      // a poeira deixa a luz passar
}
