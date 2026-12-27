shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

// Stylized worn medieval dirt road: earthy packed soil with subtle cart/foot
// ruts, gritty pebble relief, mossy interlocked edges and procedural micro-normals
// so sunlight and campfires sculpt the road texture instead of reading flat.
uniform vec4 dirt_light : source_color = vec4(0.62, 0.49, 0.34, 1.0);
uniform vec4 dirt_mid : source_color = vec4(0.50, 0.39, 0.27, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.36, 0.28, 0.19, 1.0);
uniform vec4 rim_color : source_color = vec4(0.20, 0.21, 0.13, 1.0);
uniform vec4 pebble_color : source_color = vec4(0.64, 0.60, 0.54, 1.0);
uniform float pattern_scale = 0.56;
uniform float edge_noise = 0.38;
uniform float pebble_amount : hint_range(0.0, 1.0) = 0.72;

#include "res://shaders/swamp_zone.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;

// Sem sin(): longe do centro do mapa o sin() de números grandes perdia precisão
// e as manchas viravam quadrados de borda dura.
#include "res://shaders/painted_stone.gdshaderinc"
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * noise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.1 + vec2(2.7, 5.1);
		a *= 0.46;
	}
	return v;
}

float trail_height(vec2 p) {
	return noise(p * 3.8) * 0.55 + noise(p * 12.5) * 0.45;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	// A trilha para na beira da lagoa: com a água clara ela aparecia afundada, como uma mancha.
	if (length((p - vec2(105.0, 52.0)) / vec2(7.48, 6.95)) < 1.0) { discard; }
	float body = COLOR.a;
	float across = COLOR.g;

	// Multi-scale organic verge so soil interlocks with meadow grass.
	float wobble = fbm3(p * 1.15);
	float fine_edge = noise(p * 5.2);
	float shape = body + (wobble - 0.5) * edge_noise + (fine_edge - 0.5) * 0.14;

	// Grounded earthy palette (tempers any over-bright Inspector overrides).
	vec3 d_dark = dirt_dark.rgb * vec3(0.74, 0.72, 0.70);
	vec3 d_mid = dirt_mid.rgb * vec3(0.76, 0.74, 0.72);
	vec3 d_light = dirt_light.rgb * vec3(0.78, 0.76, 0.73);

	float n = fbm3(p * pattern_scale);
	float grit = noise(p * 9.5) * 0.6 + noise(p * 21.0) * 0.4;
	vec3 col = mix(d_dark, d_mid, smoothstep(0.20, 0.54, n));
	col = mix(col, d_light, smoothstep(0.54, 0.84, n));
	col *= mix(0.86, 1.14, grit);

	// Dual worn footpath / cart ruts flanking a slightly rougher central ridge.
	float rut = exp(-pow((across - 0.34) * 5.5, 2.0));
	float center_ridge = (1.0 - smoothstep(0.0, 0.24, across)) * smoothstep(0.35, 0.72, wobble);
	col = mix(col, d_dark * 0.92, rut * 0.34);
	col = mix(col, mix(d_light, vec3(0.26, 0.32, 0.16), 0.22), center_ridge * 0.25);

	// Mossy dark earth border blending smoothly into the surrounding grass.
	float rim = max(1.0 - smoothstep(0.42, 0.82, shape), smoothstep(0.62, 0.94, across + (wobble - 0.5) * 0.20));
	// End caps (COLOR.b = 0) never draw a dark border so junctions stay seamless.
	rim *= COLOR.b;
	vec3 mossy_verge = mix(rim_color.rgb * 0.82, vec3(0.14, 0.21, 0.12), smoothstep(0.40, 0.78, wobble));
	col = mix(col, mossy_verge, rim * 0.78);

	// Subtle gravel pebbles & embedded flat stones (smaller, sharper, natural).
	vec2 cell = floor(p * 2.4);
	vec2 local = fract(p * 2.4) - 0.5;
	vec2 jitter = vec2(hash(cell + 3.1), hash(cell + 9.7)) - 0.5;
	float pick = step(1.0 - pebble_amount * 0.36, hash(cell));
	float stone_r = 0.085 + 0.085 * hash(cell + 1.7);
	vec2 chip = painted_stone((local - jitter * 0.48) / stone_r, hash(cell + 6.6));
	float dot_mask = 1.0 - smoothstep(0.92, 1.0, chip.x);
	float stone_shade = mix(0.50, 0.80, hash(cell + 5.3)) * chip.y;
	float stone_factor = pick * dot_mask * (1.0 - rim * 0.72);
	col = mix(col, pebble_color.rgb * stone_shade * 0.88, stone_factor * 0.92);

	// No Brejo a terra vira lama escura, com poças rasas nos sulcos.
	float bog = swamp_zone(p);
	float puddle = 0.0;
	if (bog > 0.0) {
		puddle = smoothstep(0.60, 0.70, noise(p * 0.9 + 13.0) * 0.7 + noise(p * 2.7) * 0.3) * (1.0 - rim) * bog;
		vec3 mud = mix(vec3(0.058, 0.044, 0.026), vec3(0.138, 0.105, 0.062), n) * mix(0.82, 1.16, grit);
		mud = mix(mud, vec3(0.10, 0.125, 0.045), rim * 0.8);
		col = mix(col, mix(mud, vec3(0.036, 0.032, 0.020), puddle), bog);
	}

	// Procedural normal perturbation from soil grit + pebbles.
	float eps = 0.06;
	float h0 = trail_height(p) + stone_factor * 0.35 - rut * 0.15;
	float hx = trail_height(p + vec2(eps, 0.0));
	float hz = trail_height(p + vec2(0.0, eps));
	vec3 n_world = normalize(world_nrm + vec3((h0 - hx) * 0.42, 0.0, (h0 - hz) * 0.42) * (1.0 - puddle));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.66, stone_factor * 0.7 + rut * 0.18);
	ROUGHNESS = mix(ROUGHNESS, 0.42, puddle);
	SPECULAR = mix(mix(0.24, 0.45, stone_factor), 0.28, bog);
	ALPHA = clamp(shape, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.38;
}
