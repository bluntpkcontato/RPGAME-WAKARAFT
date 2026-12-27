shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert, specular_schlick_ggx;
// A água cobre os traços internos do personagem, como em frontier_water.
stencil_mode write, compare_always, 0;

// Água parada de pântano: escura e turva, com tapetes de lentilha-d'água que se abrem
// em volta de quem passa, bolhas de gás e um brilho lento do céu. Não lê a tela: é barata.
global uniform vec3 occlusion_focus;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 thin : source_color = vec4(0.22, 0.20, 0.10, 1.0);
uniform vec4 deep : source_color = vec4(0.055, 0.085, 0.060, 1.0);
uniform vec4 weed_dark : source_color = vec4(0.20, 0.31, 0.10, 1.0);
uniform vec4 weed_light : source_color = vec4(0.42, 0.53, 0.17, 1.0);
varying vec3 at;

#include "res://shaders/swamp_zone.gdshaderinc"

float h21(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 16u;
	return float(n >> 8u) / 16777215.0;
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = at.xz;
	if (swamp_zone(p) < 0.12) { discard; }
	vec4 far_ = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0);
	float depth = max(at.y - (INV_VIEW_MATRIX * vec4(far_.xyz / far_.w, 1.0)).y, 0.0);
	depth = max(depth + (vn(p * 1.9) - 0.5) * 0.09 * (1.0 - smoothstep(0.05, 0.25, depth)), 0.0);   // beirada roída

	// Quem anda na água abre a lentilha e solta anéis lentos.
	float gone = distance(p, occlusion_focus.xz);
	float inside = 1.0 - smoothstep(0.5, 1.4, abs(occlusion_focus.y - at.y));
	float parted = (1.0 - smoothstep(0.55, 1.25, gone + (vn(p * 4.0) - 0.5) * 0.7)) * inside;
	float wave = sin(gone * 6.0 - TIME * 3.6);
	float ring = smoothstep(0.90, 0.99, wave) * (1.0 - smoothstep(0.7, 2.6, gone)) * inside;

	// Lentilha-d'água: tapetes grandes de borda rasgada, feitos de folhinhas.
	vec2 q = p + vec2(sin(TIME * 0.07 + p.y * 0.2), cos(TIME * 0.06 + p.x * 0.2)) * 0.25;
	float mat_ = vn(q * 0.23 + 5.0) * 0.55 + vn(q * 0.62 + 17.0) * 0.30 + vn(q * 2.1) * 0.15;
	// duas camadas giradas e sacudidas: folhinhas soltas, sem quadriculado
	vec2 g1 = mat2(vec2(0.83, 0.56), vec2(-0.56, 0.83)) * q * 7.3;
	vec2 g2 = mat2(vec2(0.29, 0.96), vec2(-0.96, 0.29)) * q * 9.7 + 31.0;
	float seed = h21(floor(g1));
	float seed2 = h21(floor(g2) + 13.0);
	float leaf1 = 1.0 - smoothstep(0.20, 0.27, length(fract(g1) - 0.5 - (vec2(seed, h21(floor(g1) + 9.0)) - 0.5) * 0.5));
	float leaf2 = 1.0 - smoothstep(0.20, 0.27, length(fract(g2) - 0.5 - (vec2(seed2, h21(floor(g2) + 5.0)) - 0.5) * 0.5));
	float leaf = max(leaf1, leaf2);
	float dense = smoothstep(0.50, 0.60, mat_);
	float weed = max(smoothstep(0.57, 0.66, mat_) * 0.92, max(leaf1 * step(1.0 - dense, seed), leaf2 * step(1.0 - dense, seed2)));
	weed *= 1.0 - parted;
	weed *= smoothstep(0.015, 0.05, depth);

	// Bolhas: um anelzinho que cresce e some, cada célula na sua hora.
	vec2 bc = floor(p / 2.4);
	float clock = TIME * 0.22 + h21(bc + 31.0) * 7.0;
	float turn = floor(clock);
	float age = fract(clock) * 3.2;
	vec2 spot = (bc + 0.25 + 0.5 * vec2(h21(bc + turn), h21(bc + turn + 57.0))) * 2.4;
	float bd = distance(p, spot);
	float bubble = (1.0 - smoothstep(0.012, 0.035, abs(bd - age * 0.42))) * step(age, 1.0) * (1.0 - age) * step(0.45, h21(bc + 77.0));

	vec3 water = mix(thin.rgb, deep.rgb, smoothstep(0.02, 0.34, depth));
	water *= 0.85 + 0.3 * vn(p * 0.5 + 3.0);
	float glide = smoothstep(0.58, 0.80, vn(p * vec2(0.35, 0.9) + vec2(TIME * 0.05, 0.0)));
	water += vec3(0.025, 0.035, 0.030) * glide;
	vec3 green = mix(weed_dark.rgb, weed_light.rgb, leaf * 0.30 + vn(p * 0.8 + 40.0) * 0.45 + vn(p * 5.0) * 0.2);
	vec3 col = mix(water, green, weed * 0.94);
	// Borra na beira, onde a água encosta na lama e nos troncos.
	float scum = (1.0 - smoothstep(0.02, 0.055 + vn(p * 3.0) * 0.05, depth)) * smoothstep(0.004, 0.015, depth);
	col = mix(col, weed_light.rgb * 0.62, scum * 0.55);
	col += vec3(0.20, 0.23, 0.15) * (max(ring * 0.5, bubble) * (1.0 - weed * 0.6));

	vec2 tilt = vec2(cos(p.x * 1.1 + TIME * 0.5 + sin(p.y)), cos(p.y * 1.3 - TIME * 0.4 + sin(p.x))) * 0.025;
	tilt += normalize(p - occlusion_focus.xz + 0.001) * cos(gone * 6.0 - TIME * 3.6) * 0.10 * inside * (1.0 - smoothstep(0.7, 2.6, gone));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(tilt.x, 1.0, tilt.y)), 0.0)).xyz);
	ALBEDO = col;
	ALPHA = clamp(mix(smoothstep(0.0, 0.10, depth) * mix(0.72, 0.95, smoothstep(0.05, 0.3, depth)), 0.98, weed), 0.0, 1.0) * smoothstep(0.12, 0.35, swamp_zone(p));
	ROUGHNESS = mix(0.13, 0.85, weed);
	SPECULAR = mix(0.5, 0.2, weed);
}
