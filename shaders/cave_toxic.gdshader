shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
// Água tóxica da Toca do Brejo: lodo verde espesso, não água limpa. Fluxo
// lento e viscoso, película de alga em manchas, escuma suja nas margens (a
// proximidade da margem vem da cor do vértice), bolhas que sobem, estufam e
// estouram, veios luminosos de veneno e brilho viscoso nos reflexos.

uniform vec3 deep : source_color = vec3(0.03, 0.13, 0.07);
uniform vec3 shine : source_color = vec3(0.42, 1.0, 0.5);
uniform vec3 scum : source_color = vec3(0.26, 0.32, 0.09);

varying vec3 world;
varying float shore;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + vec2(3.1, 1.7);
		a *= 0.5;
	}
	return v;
}

// Altura da superfície: ondulação lenta e grossa, como lodo.
float height(vec2 p, float t) {
	vec2 w = vec2(fbm(p * 0.33 + vec2(t * 0.025, 0.0)), fbm(p * 0.33 + vec2(7.3, -t * 0.02)));
	vec2 q = p + (w - 0.5) * 1.7;
	return fbm(q * 1.15 + vec2(t * 0.05, -t * 0.035)) + 0.35 * vnoise(q * 3.4 - t * 0.12);
}

// Bolhas: cada célula sorteia uma bolha que cresce, estufa e estoura.
// ring = contorno, dome = corpo da bolha, pop = clarão do estouro.
void bubbles(vec2 p, float t, out float ring, out float dome, out float pop) {
	const float SIZE = 1.35;
	vec2 cell = floor(p / SIZE);
	vec2 f = fract(p / SIZE);
	ring = 0.0;
	dome = 0.0;
	pop = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			float h1 = hash12(c);
			float h2 = hash12(c + 17.0);
			float h3 = hash12(c + 53.0);
			if (h2 < 0.38) {
				continue;
			}
			float phase = fract(t / (3.2 + h1 * 4.5) + h3);
			vec2 center = vec2(float(i), float(j)) + vec2(h1, h3) * 0.62 + 0.19;
			float d = length(f - center) * SIZE;
			float r = mix(0.03, 0.15 + h1 * 0.12, smoothstep(0.0, 0.86, phase));
			float alive = 1.0 - smoothstep(0.86, 0.9, phase);
			ring += (1.0 - smoothstep(0.008, 0.028, abs(d - r))) * alive;
			dome += (1.0 - smoothstep(r - 0.02, r, d)) * alive;
			float burst = smoothstep(0.88, 0.9, phase) * (1.0 - smoothstep(0.9, 1.0, phase));
			pop += (1.0 - smoothstep(r * 0.6, r * 2.6, d)) * burst;
		}
	}
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shore = COLOR.r;
	VERTEX.y += (fbm(world.xz * 0.45 + vec2(TIME * 0.05, -TIME * 0.04)) - 0.5) * 0.045;
}

void fragment() {
	vec2 p = world.xz;
	float t = TIME;

	// Relevo para os reflexos: gradiente da altura por diferenças finitas.
	float h = height(p, t);
	float hx = height(p + vec2(0.07, 0.0), t);
	float hz = height(p + vec2(0.0, 0.07), t);
	vec3 world_n = normalize(vec3(-(hx - h) * 1.6, 1.0, -(hz - h) * 1.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Corpo do lodo: do verde quase preto ao verde-oliva nas partes rasas.
	float body = smoothstep(0.3, 0.85, h * 0.8);
	vec3 col = mix(deep * 0.45, deep * 2.0 + vec3(0.0, 0.025, 0.0), body);

	// Película de alga em manchas, com grãos de coágulo.
	vec2 q = p + vec2(fbm(p * 0.5), fbm(p * 0.5 + 9.0)) * 1.2;
	float film_mask = smoothstep(0.5, 0.66, fbm(q * 0.8 + 4.0));
	float clots = vnoise(q * 7.0) * 0.6 + vnoise(q * 17.0) * 0.4;
	vec3 film_col = scum * (0.5 + 0.7 * clots);
	col = mix(col, film_col, film_mask * 0.7);

	// Margem: escuma suja e grossa que some em direção ao meio.
	float edge = clamp(shore + (fbm(p * 2.2 + 3.0) - 0.5) * 0.7, 0.0, 1.0);
	float foam = smoothstep(0.42, 0.78, edge);
	col = mix(col, scum * (0.7 + 0.5 * clots), foam * 0.8);

	// Veios luminosos de veneno correndo devagar.
	float vein_a = 1.0 - abs(fbm(q * 1.05 + vec2(t * 0.04, -t * 0.03)) * 2.0 - 1.0);
	float veins = pow(clamp(vein_a, 0.0, 1.0), 14.0) * (1.0 - film_mask * 0.8) * (1.0 - foam);

	float ring;
	float dome;
	float pop;
	bubbles(p, t, ring, dome, pop);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	col = mix(col, col * 1.35 + shine * 0.07, dome * 0.4);
	col = mix(col, shine * 0.8, ring * 0.45 + fresnel * 0.1);

	ALBEDO = col;
	EMISSION = shine * (veins * 0.32 + ring * 0.18 + dome * 0.02 + pop * 1.0 + fresnel * 0.05) + shine * body * 0.02;
	ROUGHNESS = mix(0.1, 0.55, max(film_mask, foam) * 0.9);
	METALLIC = 0.0;
	SPECULAR = mix(0.95, 0.4, max(film_mask, foam));
}
