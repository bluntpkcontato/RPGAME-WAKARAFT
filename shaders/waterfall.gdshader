shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx;
// Água que cai. A malha (waterfall.gd) entrega:
//   UV.x  = metros na largura      UV.y = TEMPO de queda em segundos
//   COLOR.r = espuma (perto dos choques)   COLOR.g = quanto a lâmina já se rasgou
//   COLOR.b = borda (0) ao meio (1)        COLOR.a = entrada suave na beirada
// Como a textura anda em segundos, ela acelera sozinha: curta em cima, esticada embaixo.

uniform vec4 deep : source_color = vec4(0.07, 0.36, 0.46, 1.0);
uniform vec4 light : source_color = vec4(0.40, 0.76, 0.84, 1.0);
uniform vec4 foam : source_color = vec4(0.93, 0.98, 1.0, 1.0);
uniform float seed = 0.0;
uniform float body = 1.0;   // 1 = lâmina de trás, menos = véu de fios na frente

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

void vertex() {
	float fall = UV.y - TIME;
	float push = noise(vec2(UV.x * 1.3 + seed, fall * 3.0)) - 0.5;
	VERTEX += NORMAL * push * 0.34 * COLOR.g;
}

void fragment() {
	float fall = UV.y - TIME;
	float x = UV.x + seed + (noise(vec2(UV.x * 0.8, UV.y * 2.0)) - 0.5) * 0.5;
	float wide = noise(vec2(x * 1.5, fall * 1.7));
	float thread = noise(vec2(x * 5.5, fall * 2.4));
	float fine = noise(vec2(x * 14.0, fall * 4.5));
	float strand = wide * 0.42 + thread * 0.38 + fine * 0.20;
	// Fios que não mudam de lugar: onde a pedra aparta a água.
	float split = noise(vec2(UV.x * 1.15 + seed * 3.0, 1.0));
	float density = body * mix(1.25, 0.72, COLOR.g) + (split - 0.5) * 0.75 * COLOR.g;
	density *= mix(0.45, 1.0, smoothstep(0.0, 0.30, COLOR.b + (thread - 0.5) * 0.25));
	density = max(density, COLOR.r * body);
	float cover = smoothstep(0.0, 0.22, strand - (1.0 - density));
	float white = clamp(smoothstep(0.46, 0.72, strand) * (0.25 + COLOR.g * 0.75) + COLOR.r * (0.45 + fine * 0.5), 0.0, 1.0);
	vec3 water = mix(deep.rgb, light.rgb, clamp(strand * 0.9 + COLOR.g * 0.25, 0.0, 1.0));
	ALBEDO = mix(water, foam.rgb, white);
	ALPHA = cover * COLOR.a * mix(0.90, 0.97, white);
	ROUGHNESS = mix(0.08, 0.55, white);
	SPECULAR = 0.6;
	EMISSION = ALBEDO * 0.07;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((thread - 0.5) * 0.9, 0.0, (wide - 0.5) * 0.5, 0.0)).xyz);
}
