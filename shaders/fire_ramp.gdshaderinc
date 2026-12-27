// O fogo do jogo, igual no VfxPool (bolas) e no FlameBed (labaredas e jatos).
// Laranja e dourado, sem vermelho puro (vermelho é cor dos inimigos). Os valores ficam perto
// de 1 de propósito: o tonemap AgX desbota para pêssego o que passa muito disso.
float fire_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float fire_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(fire_hash(i), fire_hash(i + vec3(1, 0, 0)), f.x), mix(fire_hash(i + vec3(0, 1, 0)), fire_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(fire_hash(i + vec3(0, 0, 1)), fire_hash(i + vec3(1, 0, 1)), f.x), mix(fire_hash(i + vec3(0, 1, 1)), fire_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// 0 = miolo, 1 = fuligem.
vec3 fire_ramp(float t) {
	vec3 c = mix(vec3(1.9, 1.12, 0.2), vec3(1.25, 0.4, 0.012), smoothstep(0.0, 0.18, t));
	c = mix(c, vec3(0.92, 0.15, 0.003), smoothstep(0.14, 0.4, t));
	c = mix(c, vec3(0.36, 0.04, 0.003), smoothstep(0.4, 0.68, t));
	return mix(c, vec3(0.03, 0.022, 0.019), smoothstep(0.68, 0.9, t));
}

// Fogo é gás: cheio no meio, translúcido na borda, em farrapos onde já se rasgou. O resultado
// é cor pré-multiplicada: onde as chamas se cruzam a luz soma, onde há fuligem ela cobre.
// round_n: normal lisa do volume (espaço da câmera); a faceta só dá um leve relevo.
vec4 fire_gas(float heat, float tear, float grain, vec3 round_n, vec3 vertex, vec3 view) {
	float facing = abs(dot(normalize(round_n), view));
	vec3 n = normalize(cross(dFdy(vertex), dFdx(vertex)));
	float facet = abs(dot(n, view));
	float body = smoothstep(0.08, 0.8, facing * 0.8 + facet * 0.2);
	body *= smoothstep(tear, tear + 0.2, grain);
	float t = clamp(heat + (1.0 - body) * 0.34 + (0.56 - grain) * 0.9 + (0.6 - facet) * 0.12, 0.0, 1.0);
	return vec4(fire_ramp(t) * body, body * 0.86);
}
