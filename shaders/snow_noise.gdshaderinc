// Ruído de conta inteira (firme longe da origem) e o tom da neve, comuns às Terras Nevadas.
// Crosta de vento (Snow010A, ambientCG, CC0): xy = inclinação, z = altura. Duas escalas
// giradas para a repetição não aparecer.
uniform sampler2D snow_crust : filter_linear_mipmap_anisotropic, repeat_enable;
vec3 sn_crust(vec2 p) {
	vec3 a = texture(snow_crust, p / 5.2).rgb;
	vec3 b = texture(snow_crust, vec2(p.y, -p.x) / 12.7 + 0.37).rgb;
	vec2 ta = a.xy * 2.0 - 1.0;
	vec2 tb = b.xy * 2.0 - 1.0;
	// v da textura cresce para +z; o verde aponta para -v.
	return vec3(vec2(ta.x, -ta.y) * 0.6 + vec2(tb.y, tb.x) * 0.6, a.z * 0.5 + b.z * 0.5);
}
const vec3 SNOW_LIT = vec3(0.70, 0.80, 0.92);
const vec3 SNOW_BLUE = vec3(0.22, 0.42, 0.70);

float sn_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 16u;
	return float(n >> 8u) / 16777215.0;
}
float sn_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(sn_hash(i), sn_hash(i + vec2(1.0, 0.0)), f.x), mix(sn_hash(i + vec2(0.0, 1.0)), sn_hash(i + vec2(1.0)), f.x), f.y);
}
float sn_fbm(vec2 p) {
	return sn_noise(p) * 0.54 + sn_noise(p * 2.07 + 4.3) * 0.28 + sn_noise(p * 4.3 + 9.1) * 0.18;
}
// Rachadura: distância até a borda entre células.
float sn_crack(vec2 p) {
	vec2 g = floor(p);
	float a = 9.0;
	float b = 9.0;
	for (int j = -1; j <= 1; j++) {
		for (int k = -1; k <= 1; k++) {
			vec2 c = g + vec2(float(j), float(k));
			float d = length(p - c - vec2(sn_hash(c + 3.0), sn_hash(c + 71.0)));
			if (d < a) { b = a; a = d; } else { b = min(b, d); }
		}
	}
	return b - a;
}
