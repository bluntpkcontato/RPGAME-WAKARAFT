// Traço escuro dos poderes, o mesmo tom do contorno dos modelos (power_models.gd).
const vec3 INK = vec3(0.005, 0.014, 0.04);

// Faixa na beira de uma forma: `v` vai de 0 (fora) a 1 (cheio).
float ink_edge(float v, float from, float to) {
	return smoothstep(from * 0.4, from, v) * (1.0 - smoothstep(to, to * 1.5, v));
}
