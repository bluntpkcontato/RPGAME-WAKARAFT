shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled;
// Labaredas 3D animadas só na placa de vídeo (flame_bed.gd). Cada cópia nasce, sobe e some em
// ciclo. INSTANCE_CUSTOM = (fase, ciclos por segundo, altura, largura).
// Com `jet`, COLOR.xyz é o caminho (m) que a bola percorre: sopro do mago e do dragão.
#include "res://shaders/fire_ramp.gdshaderinc"
#include "res://shaders/power_ink.gdshaderinc"
uniform float power = 0.0;      // 0..1: acende e apaga
uniform bool jet = false;
uniform bool frost = false;     // sopro do dragão de gelo: mesmo gás, em azul e branco
uniform float clock = 0.0;      // só no jato: segundos desde que abriu
uniform float stop = 1000.0;    // só no jato: quando a boca fechou
varying float heat;
varying float tear;      // quanto a peça já se rasgou
varying vec3 at;
varying vec3 round_n;

void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float now = jet ? clock : TIME;
	float cycle = now * INSTANCE_CUSTOM.y + phase;
	float t = fract(cycle);
	float turn = phase * 40.0 + floor(cycle) * 2.4;
	float c = cos(turn);
	float s = sin(turn);
	vec3 v = VERTEX;
	v.xz = mat2(vec2(c, s), vec2(-s, c)) * v.xz;
	vec3 round_o = v;
	vec3 seed = vec3(turn * 3.1, 0.0, turn * 1.7);
	if (jet) {
		float born = now - t / INSTANCE_CUSTOM.y;
		float alive = step(0.0, born) * step(born, stop);
		float size = INSTANCE_CUSTOM.w * mix(0.16, 1.0, sqrt(t)) * (1.0 - smoothstep(0.7, 1.0, t)) * alive;
		v *= 0.72 + 0.75 * fire_noise(v * 3.4 + seed - vec3(0.0, t * 3.0, 0.0));
		at = v * 5.0 + seed;
		tear = (t - 0.45) * 1.0;
		v = v * size + COLOR.xyz * (1.0 - pow(1.0 - t, 1.5));
		v.y += t * t * 0.55;
		heat = t * 0.64;
	} else {
		float grow = smoothstep(0.0, 0.2, t) * (1.0 - t * t) * power;
		float up = v.y;
		// a língua serpenteia de baixo para cima e engorda e afina no caminho
		v.xz *= 0.7 + 0.75 * fire_noise(vec3(v.x * 3.0, up * 3.2 - TIME * 3.4, v.z * 3.0) + seed);
		v.x += sin(TIME * 9.0 + phase * 50.0 - up * 5.0) * 0.16 * up;
		v.z += cos(TIME * 8.0 + phase * 31.0 - up * 4.4) * 0.13 * up;
		at = vec3(v.x * 7.0, up * 3.6 - TIME * 3.4, v.z * 7.0) + seed;
		tear = up * 0.72 + t * 0.35 - 0.38;
		v.xz *= INSTANCE_CUSTOM.w * grow;
		v.y = up * INSTANCE_CUSTOM.z * mix(0.6, 1.2, t) * grow + t * t * INSTANCE_CUSTOM.z * 0.45;
		heat = up * 0.5 + t * 0.18;
	}
	VERTEX = v;
	round_n = (MODELVIEW_MATRIX * vec4(normalize(jet ? round_o : vec3(round_o.x, 0.12, round_o.z) + vec3(0.0001)), 0.0)).xyz;
}

void fragment() {
	float grain = fire_noise(at * 0.85);
	vec4 gas = fire_gas(heat, tear, grain, round_n, VERTEX, VIEW);
	float body = gas.a / 0.86;
	if (frost) {
		float glow = clamp(gas.r / max(body, 0.001) / 1.5, 0.0, 1.0);
		gas.rgb = mix(vec3(0.01, 0.14, 0.50), vec3(0.22, 0.78, 1.15), smoothstep(0.1, 0.9, glow)) * body;
	}
	float line = ink_edge(body, 0.1, 0.2);
	gas.rgb *= 1.0 - line * 0.9;
	gas.a = max(gas.a, line * 0.5);
	ALBEDO = gas.rgb;
	ALPHA = gas.a;
}
