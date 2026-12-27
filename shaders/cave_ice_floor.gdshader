shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Piso da masmorra de gelo: lajes talhadas em hexágonos entrelaçados, rosácea no salão do
// altar, veios acesos nos sulcos, gelo por cima em manchas e neve encostada nas paredes.
// COLOR: r = perto da parede, g = piso talhado (0 = gelo e neve naturais).
#include "res://shaders/snow_noise.gdshaderinc"
uniform sampler2D detail_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec2 hall = vec2(0.0);
uniform vec3 stone_a : source_color = vec3(0.23, 0.26, 0.40);
uniform vec3 stone_b : source_color = vec3(0.42, 0.47, 0.62);
uniform vec3 groove : source_color = vec3(0.08, 0.10, 0.20);
uniform vec3 shine : source_color = vec3(0.22, 0.80, 1.0);
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Distância ao centro do hexágono (0 no meio, 0,5 na borda) e a célula.
vec3 hex(vec2 p) {
	vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5;
	vec2 b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(g);
	return vec3(max(dot(q, s * 0.5), q.x), p - g);
}

float band(float d, float at, float half_w, float soft) {
	return 1.0 - smoothstep(half_w, half_w + soft, abs(d - at));
}

void fragment() {
	vec2 p = world.xz;
	float soft = max(fwidth(p.x) + fwidth(p.y), 0.02);
	float big = sn_fbm(p * 0.23);
	float fine = sn_noise(p * 3.1);

	// Desenho: sulcos (escuros), frisos (claros) e quais sulcos acendem.
	vec3 h = hex(p / 3.6);
	float d = h.x * 3.6;
	float cut = max(band(d, 1.80, 0.07, soft), band(d, 1.06, 0.05, soft));
	float ridge = band(d, 1.42, 0.16, soft);
	float tone = sn_hash(floor(h.yz * 4.0 + 0.5) + 300.0);
	float lit = band(d, 1.06, 0.05, soft) * step(0.45, tone);

	vec2 r = p - hall;
	float rr = length(r);
	float in_hall = 1.0 - smoothstep(10.6, 10.7, rr);
	float a = atan(r.y, r.x);
	float seg = abs(fract(a / 6.2831853 * 16.0) - 0.5) * 6.2831853 / 16.0 * rr;
	float star = abs(fract(a / 6.2831853 * 8.0) - 0.5) * 2.0;
	float points = mix(3.4, 6.6, star);
	float hall_cut = max(max(band(rr, 10.4, 0.09, soft), band(rr, 7.2, 0.07, soft)), max(band(rr, 2.6, 0.07, soft), band(rr, points, 0.08, soft)));
	hall_cut = max(hall_cut, band(seg, 0.0, 0.05, soft) * step(7.2, rr));
	float hall_lit = max(band(rr, 7.2, 0.07, soft), band(rr, points, 0.08, soft));
	cut = mix(cut, hall_cut, in_hall);
	ridge = mix(ridge, max(band(rr, 8.8, 0.35, soft), band(rr, 2.1, 0.22, soft)), in_hall);
	lit = mix(lit, hall_lit, in_hall);
	tone = mix(tone, sn_hash(vec2(floor(a / 6.2831853 * 16.0), floor(rr / 2.4)) + 90.0), in_hall);

	float luma = dot(texture(detail_tex, p * 0.16).rgb, vec3(0.3, 0.59, 0.11));
	vec3 paved = mix(stone_a, stone_b, tone * 0.6 + big * 0.4);
	paved = mix(paved, stone_b * 1.25, ridge * 0.55);
	paved *= clamp(luma * 2.1, 0.55, 1.45) * (0.88 + 0.24 * fine);
	paved = mix(paved, groove, cut);

	// Chão natural: gelo azul rachado sob a neve pisada.
	float paving = COLOR.g;
	// Película de gelo em manchas sobre as lajes.
	float glaze = paving > 0.0 ? smoothstep(0.54, 0.70, sn_fbm(p * 0.33 + 21.0)) * paving : 0.0;
	// Só paga o gelo onde ele aparece: as rachaduras são a parte cara do piso.
	float crack = 0.0;
	vec3 lake = paved;
	if (paving < 1.0 || glaze > 0.0) {
		crack = 1.0 - smoothstep(0.0, 0.05, sn_crack(p * 0.42 + big));
		lake = mix(vec3(0.07, 0.17, 0.32), vec3(0.17, 0.40, 0.56), sn_fbm(p * 0.5 + 7.0));
		lake = mix(lake, vec3(0.52, 0.76, 0.88), crack * 0.32);
	}
	vec3 col = mix(lake, paved, paving);
	col = mix(col, lake * 1.15, glaze * 0.55);
	float icy = max(glaze, 1.0 - paving);

	float drift = COLOR.r * 0.9 + (sn_fbm(p * 0.55 + 3.0) - 0.5) * 1.1 + (1.0 - paving) * 0.46;
	float snow = smoothstep(0.42, 0.66, drift);
	vec3 crust = sn_crust(p * 1.6);
	col = mix(col, SNOW_LIT * mix(0.74, 0.96, smoothstep(0.2, 0.75, crust.z)), snow);

	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(crust.x, 0.0, crust.y, 0.0)).xyz * 0.5 * snow);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.78, 0.34, icy), 0.92, snow);
	SPECULAR = mix(0.25, 0.45, icy * (1.0 - snow));
	float beat = 0.75 + 0.25 * sin(TIME * 1.3 + rr * 0.5 + p.x * 0.2);
	EMISSION = shine * (lit * paving * 0.85 * beat + crack * (1.0 - paving) * 0.10) * (1.0 - snow);
}
