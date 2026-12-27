shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled;
// Bola de fogo que borbulha, estica para cima e se rasga ao esfriar (vfx_pool.gd).
// INSTANCE_CUSTOM = (semente, idade 0..1).
#include "res://shaders/fire_ramp.gdshaderinc"
#include "res://shaders/power_ink.gdshaderinc"
varying vec2 info;
varying vec3 at;
varying vec3 round_n;

void vertex() {
	info = INSTANCE_CUSTOM.xy;
	vec3 v = VERTEX;
	round_n = (MODELVIEW_MATRIX * vec4(normalize(VERTEX), 0.0)).xyz;
	vec3 seed = vec3(info.x * 61.0, -info.y * 2.6, info.x * 23.0);
	float roil = fire_noise(v * 3.4 + seed);
	v *= 0.72 + roil * 0.75;
	float up = smoothstep(-0.1, 0.6, v.y);
	v.y += up * info.y * 0.45;                      // vira labareda enquanto sobe
	v.xz *= 1.0 - up * info.y * 0.45;
	at = v * 5.0 + seed * 1.7;
	VERTEX = v;
}

void fragment() {
	float grain = fire_noise(at * 0.85);
	vec4 gas = fire_gas(0.01 + info.y * 0.72, (info.y - 0.3) * 0.95, grain, round_n, VERTEX, VIEW);
	float body = gas.a / 0.86;
	float line = ink_edge(body, 0.1, 0.2);
	gas.rgb *= 1.0 - line * 0.9;
	gas.a = max(gas.a, line * 0.5);
	ALBEDO = gas.rgb * COLOR.rgb;
	ALPHA = gas.a;
}
