// Pedra lascada pintada no chão: contorno de cinco a seis quinas, topo claro e lados com luz e sombra.
// Devolve x = distância até a borda (1 = na borda) e y = claridade da face.
vec2 painted_stone(vec2 v, float seed) {
	float far = 0.0;
	float shade = 1.0;
	for (int i = 0; i < 6; i++) {
		float k = float(i);
		float wob = fract(sin(seed * 91.7 + k * 37.3) * 4375.85);
		float a = 1.0472 * k + (wob - 0.5) * 0.75 + seed * 6.283;
		vec2 dir = vec2(cos(a), sin(a));
		float d = dot(v, dir) / mix(0.68, 1.0, fract(wob * 7.13));
		if (d > far) {
			far = d;
			shade = 0.86 - 0.42 * dot(dir, vec2(0.55, 0.80));
		}
	}
	return vec2(far, mix(1.18, shade, smoothstep(0.50, 0.56, far)));
}
