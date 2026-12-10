shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// Stylised dirt trail: three flat tones of packed earth, a darker worn rim,
// small pebbles and a crisp organic edge (alpha scissor, so it stays opaque,
// matte and receives shadows). The trail mesh stores 1 in COLOR.a along the
// middle and 0 at the outer edge. Every color here is Inspector-tunable on the
// DirtTrail material in scenes/world/starter_clearing.tscn.
uniform vec4 dirt_light : source_color = vec4(0.62, 0.49, 0.33, 1.0);
uniform vec4 dirt_mid : source_color = vec4(0.54, 0.42, 0.30, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.47, 0.37, 0.26, 1.0);
uniform vec4 rim_color : source_color = vec4(0.36, 0.30, 0.18, 1.0);
uniform vec4 pebble_color : source_color = vec4(0.62, 0.60, 0.55, 1.0);
uniform float pattern_scale = 0.55;
uniform float edge_noise = 0.42;
uniform float pebble_amount : hint_range(0.0, 1.0) = 0.5;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float body = COLOR.a;
	// Wobbly edge: large lumps plus a few small bites.
	float wobble = noise(p * 1.3) * 0.7 + noise(p * 4.1) * 0.3;
	float shape = body + (wobble - 0.5) * edge_noise;

	float n = noise(p * pattern_scale) * 0.65 + noise(p * pattern_scale * 3.1 + 7.0) * 0.35;
	n = mix(n, floor(n * 5.0 + 0.5) / 5.0, 0.48);
	vec3 col = mix(dirt_dark.rgb, dirt_mid.rgb, smoothstep(0.2, 0.5, n));
	col = mix(col, dirt_light.rgb, smoothstep(0.55, 0.8, n));

	// Worn darker band just inside the edge.
	float rim = 1.0 - smoothstep(0.55, 0.78, shape);
	col = mix(col, rim_color.rgb, rim * 0.60);

	// Pebbles: sparse cells with a hard round dot.
	vec2 cell = floor(p * 2.2);
	vec2 local = fract(p * 2.2) - 0.5;
	vec2 jitter = vec2(hash(cell + 3.1), hash(cell + 9.7)) - 0.5;
	float pick = step(1.0 - pebble_amount * 0.35, hash(cell));
	float dot_mask = 1.0 - smoothstep(0.08, 0.145 + 0.035 * hash(cell + 1.7), length((local - jitter * 0.5) * vec2(1.0, 1.3)));
	col = mix(col, pebble_color.rgb, pick * dot_mask * (1.0 - rim) * 0.53);

	ALBEDO = col;
	ROUGHNESS = 1.0;
	ALPHA = clamp(shape, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
}
