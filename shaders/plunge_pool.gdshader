shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never, diffuse_lambert;
// O choque da cachoeira no poço: fervura branca, anéis que se abrem e espuma que
// desce o rio com a correnteza (+Z). Só aparece onde existe água.

uniform vec3 hit = vec3(-45.0, -177.6, 4.9);   // x, z e meia largura do choque
uniform vec2 pool_center = vec2(-45.0, -174.0);
uniform vec2 pool_radii = vec2(12.0, 15.0);
uniform float river_half = 4.72;
varying vec2 at;

float hash(vec2 p) {   // inteiro: não perde precisão com o jogo aberto há horas
	ivec2 q = ivec2(p);
	uint h = uint(q.x) * 374761393u + uint(q.y) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 65535u) / 65535.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float from_hit(vec2 p) {
	vec2 d = p - hit.xy;
	d.x = max(abs(d.x) - hit.z, 0.0);
	return length(d);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float d = from_hit(at);
	VERTEX.y += exp(-d * 1.1) * (0.10 + 0.22 * noise(at * 1.6 + vec2(0.0, -TIME * 2.5)));
	VERTEX.y += sin(d * 2.6 - TIME * 5.0) * 0.05 * exp(-d * 0.28);
}

void fragment() {
	float d = from_hit(at);
	float channel = river_half - abs(at.x - pool_center.x + sin(at.y * 0.29) * 0.16);
	float bank = max(channel, (1.0 - length((at - pool_center) / pool_radii)) * 12.0);
	if (bank < 0.05) { discard; }
	vec2 warp = vec2(noise(at * 0.7 + TIME * 0.3), noise(at * 0.7 + vec2(7.0, -TIME * 0.35))) - 0.5;
	float boil = noise(at * 2.6 + warp * 2.0 + vec2(0.0, -TIME * 1.8)) * 0.6 + noise(at * 6.5 - vec2(0.0, TIME * 3.2)) * 0.4;
	float core = smoothstep(0.30, 0.62, boil + 0.55 * exp(-d * 0.55) - 0.15) * exp(-d * 0.42);
	float wave = sin(d * 2.6 - TIME * 5.0 + warp.x * 3.0);
	float ring = smoothstep(0.80, 1.0, wave) * exp(-d * 0.25) * smoothstep(0.3, 1.4, d) * smoothstep(0.28, 0.6, boil);
	// Renda de espuma levada pela água, cada vez mais rala.
	vec2 drift = vec2(at.x * 1.1 + warp.x * 1.8, (at.y - TIME * 1.9) * 0.5 + warp.y);
	float lace = 1.0 - abs(noise(drift * 1.5) - noise(drift * 1.5 + vec2(4.7, 2.3))) * 3.2;
	float down = smoothstep(-1.0, 3.0, at.y - hit.y) * (1.0 - smoothstep(8.0, 24.0, at.y - hit.y));
	lace = smoothstep(0.80, 0.98, lace) * down * 0.30 * smoothstep(0.42, 0.62, noise(drift * 0.55 + 9.0));
	float a = clamp(core * 1.35 + ring * 0.75 + lace, 0.0, 0.95) * smoothstep(0.05, 0.5, bank);
	ALBEDO = mix(vec3(0.72, 0.90, 0.95), vec3(0.96, 0.99, 1.0), core);
	ALPHA = a;
	ROUGHNESS = 0.6;
	EMISSION = ALBEDO * 0.06;
}
