#include "res://shaders/snow_noise.gdshaderinc"
global uniform vec3 occlusion_focus;
varying vec3 wp;
varying vec3 wn;

#ifdef DEEP
// Camada fofa em volta do herói: sobe do chão e afunda onde alguém passou (deep_snow.gd).
uniform sampler2D field : filter_nearest, repeat_disable;      // r altura, g fundura, b trilha, a gelo
uniform sampler2D pressed : filter_linear, repeat_enable;      // rastro, em mundo módulo SPAN
uniform vec2 field_origin;
uniform float field_cell = 2.0;
uniform vec2 patch_center;
const float SPAN = 56.32;
varying float deep_here;

// Mesmos triângulos do chão de verdade.
vec4 field_at(vec2 p) {
	vec2 f = (p - field_origin) / field_cell;
	ivec2 i = ivec2(floor(f));
	vec2 t = f - vec2(i);
	vec4 a = texelFetch(field, i, 0);
	vec4 c = texelFetch(field, i + ivec2(1, 1), 0);
	if (t.x >= t.y) {
		vec4 b = texelFetch(field, i + ivec2(1, 0), 0);
		return a + (b - a) * t.x + (c - b) * t.y;
	}
	vec4 e = texelFetch(field, i + ivec2(0, 1), 0);
	return a + (e - a) * t.y + (c - e) * t.x;
}
float press_at(vec2 p) { return textureLod(pressed, p / SPAN, 0.0).r; }
float ring_at(vec2 p) {
	return 0.25 * (press_at(p + vec2(0.36, 0.0)) + press_at(p - vec2(0.36, 0.0)) + press_at(p + vec2(0.0, 0.36)) + press_at(p - vec2(0.0, 0.36)));
}
// Altura da neve sobre o chão: vala, torrão empurrado para a beira e ondas do vento.
float loose(vec2 p, float deep) {
	float pr = press_at(p);
	float berm = max(ring_at(p) - pr * 0.9, 0.0) * smoothstep(0.03, 0.16, deep);
	float lump = sn_noise(p * 0.9) * 0.30 + sn_noise(p * 3.1) * 0.10;
	return deep * (0.80 + lump) * mix(1.0, 0.07, pr) + berm * (0.12 + 0.12 * sn_noise(p * 5.0));
}

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 f = field_at(at.xz);
	vec2 off = abs(at.xz - patch_center);
	deep_here = f.g * (1.0 - smoothstep(22.0, 27.4, max(off.x, off.y)));
	float y = f.r + loose(at.xz, deep_here);
	y -= (1.0 - smoothstep(0.0, 0.03, deep_here)) * 0.15;      // sem neve funda, some no chão
	wn = normalize(vec3(f.r - field_at(at.xz + vec2(1.0, 0.0)).r, 1.0, f.r - field_at(at.xz + vec2(0.0, 1.0)).r));
	COLOR = vec4(f.b, f.a, 0.0, 1.0);
	wp = vec3(at.x, y, at.z);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	NORMAL = wn;
}
#else
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}
#endif

void fragment() {
	vec2 p = wp.xz;
	vec3 n = normalize(wn);
	float broad = sn_fbm(p * 0.11);
	float fine = sn_noise(p * 1.7) * 0.6 + sn_noise(p * 4.6) * 0.4;
	// Ondas que o vento deixa, em manchas.
	vec2 q = p + vec2(sn_noise(p * 0.21), sn_noise(p * 0.21 + 31.0)) * 7.0;
	float rip = sin(dot(q, vec2(1.15, 0.62)) * 1.5);
	float drift = smoothstep(0.50, 0.72, sn_noise(p * 0.06 + 13.0));
	vec3 col = mix(SNOW_LIT * vec3(0.60, 0.74, 0.90), SNOW_LIT, smoothstep(0.28, 0.66, broad));
	col *= 1.0 + rip * 0.085 * drift + (fine - 0.5) * 0.09;
	vec3 crust = sn_crust(p);
	col *= mix(0.76, 1.10, smoothstep(0.2, 0.75, crust.z));
	float slope = 1.0 - n.y;
	col = mix(col, SNOW_BLUE, smoothstep(0.03, 0.22, slope) * 0.55);

	// Onde o vento varreu a neve aparece gelo velho: azul fundo, rachado, de borda esfarelada.
	float bare = sn_fbm(p * 0.085 + 77.0) + (sn_noise(p * 0.8) - 0.5) * 0.10 + (crust.z - 0.5) * 0.14;
	float glaze = smoothstep(0.600, 0.635, bare) * (1.0 - smoothstep(0.05, 0.12, slope));
	float crumb = smoothstep(0.560, 0.600, bare) * (1.0 - glaze);
#ifdef DEEP
	float dry = 1.0 - smoothstep(0.02, 0.10, deep_here);
	glaze *= dry;
	crumb *= dry;
#endif
	vec3 old_ice = mix(vec3(0.06, 0.24, 0.42), vec3(0.20, 0.48, 0.66), smoothstep(0.3, 0.7, sn_fbm(p * 0.6 + 3.0)));
	float split = 1.0 - smoothstep(0.0, 0.05, sn_crack(p * 0.52 + vec2(sn_noise(p * 0.7), sn_noise(p * 0.7 + 8.0)) * 0.6));
	old_ice = mix(old_ice, vec3(0.62, 0.84, 0.94), split * 0.7);
	col = mix(col, SNOW_LIT * 1.05, crumb * 0.6);
	col = mix(col, old_ice, glaze * 0.88);

	// Trilha pisada: mais azul e suja, com beirada fofa.
	float trail = COLOR.r * 8.0 + (sn_noise(p * 1.3) - 0.5) * 0.9;
	float path = 1.0 - smoothstep(1.15, 1.75, trail);
	float lip = smoothstep(1.3, 1.9, trail) * (1.0 - smoothstep(1.9, 2.7, trail));
	vec3 packed_snow = mix(vec3(0.24, 0.36, 0.54), vec3(0.42, 0.54, 0.70), fine);
	float stones = 1.0 - smoothstep(0.05, 0.12, sn_crack(p * 0.62));
	float laid = path * step(0.62, sn_hash(floor(p * 0.25) + 5.0));
	packed_snow = mix(packed_snow, packed_snow * 0.82, stones * laid * 0.5);
	col = mix(col, packed_snow, path * 0.85);
	col = mix(col, SNOW_LIT * 1.06, lip * 0.7);

	// Rocha onde a neve não para.
	float rock = smoothstep(0.23, 0.38, slope + (broad - 0.5) * 0.12);
	float band = sn_noise(vec2(wp.y * 1.7 + broad * 3.0, (p.x + p.y) * 0.22));
	vec3 stone = mix(vec3(0.13, 0.20, 0.32), vec3(0.30, 0.40, 0.54), band) * mix(0.86, 1.12, fine);
	col = mix(col, stone, rock);

	// Gelo do lago.
	float shore = (COLOR.g - 0.5) * 16.0 + (sn_noise(p * 0.9) - 0.5) * 1.3;
	float ice = (1.0 - smoothstep(-1.25, -0.95, shore)) * (1.0 - rock);
	float rough = mix(0.88, 0.22, glaze * (1.0 - path));
	float spec = mix(0.25, 0.55, glaze);
	if (ice > 0.0) {
		vec3 look = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec2 deep = p - look.xz / max(look.y, 0.25) * 0.9;     // camada de baixo, com profundidade
		float body = sn_fbm(p * 0.13 + 7.0);
		vec3 ic = mix(vec3(0.012, 0.13, 0.27), vec3(0.045, 0.33, 0.47), smoothstep(0.25, 0.75, body));
		ic = mix(ic, vec3(0.14, 0.52, 0.64), smoothstep(-5.5, -0.9, shore) * 0.75);
		vec2 bend = vec2(sn_noise(p * 0.5), sn_noise(p * 0.5 + 17.0)) * 1.1;
		float low_crack = 1.0 - smoothstep(0.0, 0.10, sn_crack(deep * 0.21 + bend * 0.25));
		float top_crack = 1.0 - smoothstep(0.0, 0.035, sn_crack(p * 0.15 + bend * 0.18));
		float hair = 1.0 - smoothstep(0.0, 0.025, sn_crack(p * 0.55 + bend * 0.3));
		ic = mix(ic, vec3(0.09, 0.42, 0.58), low_crack * 0.55);
		ic = mix(ic, vec3(0.70, 0.90, 0.96), top_crack * 0.75 + hair * 0.22 * smoothstep(0.5, 0.7, body));
		float bubble = step(0.93, sn_hash(floor(deep * 1.9))) * (1.0 - smoothstep(0.10, 0.17, length(fract(deep * 1.9) - 0.5)));
		ic = mix(ic, vec3(0.55, 0.85, 0.92), bubble * 0.5);
		// Neve soprada por cima.
		float dust = smoothstep(0.58, 0.70, sn_fbm(p * vec2(0.16, 0.24) + 40.0));
		ic = mix(ic, SNOW_LIT, dust * 0.85);
		col = mix(col, ic, ice);
		rough = mix(rough, mix(0.16, 0.85, dust), ice);
		spec = mix(spec, 0.55, ice * (1.0 - dust));
	}
	// Linha de neve grossa na beira do gelo.
	float edge = smoothstep(-1.2, -0.8, shore) * (1.0 - smoothstep(-0.3, 0.9, shore));
	col = mix(col, SNOW_LIT * 1.08, edge * 0.7);

	// Fundo da enseada.
	float bed = 1.0 - smoothstep(-0.25, 0.08, wp.y);
	col = mix(col, mix(vec3(0.30, 0.52, 0.58), vec3(0.62, 0.78, 0.80), broad), bed);

	float relief = 0.0;
	vec2 tilt = vec2(0.0);
#ifdef DEEP
	// Rastro: fundo azulado, beirada clara e torrões, na resolução do pixel.
	float pr = press_at(p);
	float s0 = loose(p, deep_here);
	tilt = vec2(s0 - loose(p + vec2(0.09, 0.0), deep_here), s0 - loose(p + vec2(0.0, 0.09), deep_here)) / 0.09;
	relief = smoothstep(0.03, 0.15, deep_here);
	col = mix(col, SNOW_BLUE * mix(0.82, 1.05, fine), pr * 0.80 * relief);
	col = mix(col, SNOW_LIT * 1.08, clamp((ring_at(p) - pr) * 1.6, 0.0, 1.0) * relief * 0.6);
#endif

	// Neve solta correndo rente ao chão, a favor do vento.
	vec2 along = vec2(dot(p, vec2(0.88, 0.475)), dot(p, vec2(-0.475, 0.88)));
	float gust = sn_noise(vec2(along.x * 0.10 - TIME * 0.85, along.y * 0.85 + sn_noise(p * 0.3) * 1.4));
	gust *= smoothstep(0.45, 0.75, sn_noise(vec2(along.x * 0.030 - TIME * 0.22, along.y * 0.05 + 21.0)));
	col = mix(col, SNOW_LIT * 1.12, smoothstep(0.52, 0.86, gust) * 0.55 * (1.0 - bed));

	// Sombra de nuvem e cristais que piscam perto do herói.
	float cloud = smoothstep(0.52, 0.76, sn_noise(p * 0.012 + TIME * vec2(0.0045, 0.002)));
	col *= 1.0 - cloud * 0.22;
	vec2 cell = floor(p * 5.0);
	float spark = step(0.985, sn_hash(cell)) * (1.0 - smoothstep(0.05, 0.13, length(fract(p * 5.0) - 0.5)));
	spark *= smoothstep(0.55, 1.0, sin(TIME * 1.7 + sn_hash(cell + 9.0) * 40.0 + (VIEW.x + VIEW.y) * 26.0));
	spark *= (1.0 - rock) * (1.0 - bed) * (1.0 - smoothstep(14.0, 26.0, distance(p, occlusion_focus.xz)));
	ALBEDO = col + spark * 0.5;

	float e = 0.11;
	float h0 = sn_noise(p * 1.7) + 0.35 * sn_noise(p * 5.0);
	float hx = sn_noise((p + vec2(e, 0.0)) * 1.7) + 0.35 * sn_noise((p + vec2(e, 0.0)) * 5.0);
	float hz = sn_noise((p + vec2(0.0, e)) * 1.7) + 0.35 * sn_noise((p + vec2(0.0, e)) * 5.0);
	float bump = mix(mix(0.32, 0.55, path), 0.03, ice) + rock * 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + vec3(h0 - hx, 0.0, h0 - hz) * bump + vec3(crust.x, 0.0, crust.y) * 1.35 * (1.0 - ice) * (1.0 - path * 0.5) * (1.0 - glaze * 0.8) + vec3(tilt.x, 0.0, tilt.y) * 0.9 + vec3(1.15, 0.0, 0.62) * cos(dot(q, vec2(1.15, 0.62)) * 1.5) * -0.16 * drift * (1.0 - ice) * (1.0 - path)), 0.0)).xyz);
	ROUGHNESS = rough;
	SPECULAR = spec;
}
