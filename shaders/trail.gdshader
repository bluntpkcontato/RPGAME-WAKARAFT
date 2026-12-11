shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

// Stylised dirt trail: three flat tones of packed earth, a darker worn rim,
// small pebbles and a crisp organic edge (alpha scissor, so it stays opaque,
// matte and receives shadows). The trail mesh stores 1 in COLOR.a along the
// middle and 0 at the outer edge. Every color here is Inspector-tunable on the
// DirtTrail material in scenes/world/starter_clearing.tscn.
uniform vec4 dirt_light : source_color = vec4(0.77, 0.63, 0.43, 1.0);
uniform vec4 dirt_mid : source_color = vec4(0.66, 0.52, 0.35, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.54, 0.42, 0.28, 1.0);
uniform vec4 rim_color : source_color = vec4(0.28, 0.22, 0.14, 1.0);
uniform vec4 pebble_color : source_color = vec4(0.76, 0.72, 0.64, 1.0);
uniform float pattern_scale = 0.52;
uniform float edge_noise = 0.28;
uniform float pebble_amount : hint_range(0.0, 1.0) = 0.68;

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
	float across = COLOR.g;
	// Gentle organic road edge that stays continuous and unmistakably readable.
	float wobble = noise(p * 1.15) * 0.7 + noise(p * 3.6) * 0.3;
	float shape = body + (wobble - 0.5) * edge_noise;

	float n = noise(p * pattern_scale) * 0.65 + noise(p * pattern_scale * 3.1 + 7.0) * 0.35;
	n = mix(n, floor(n * 5.0 + 0.5) / 5.0, 0.45);
	vec3 col = mix(dirt_dark.rgb, dirt_mid.rgb, smoothstep(0.18, 0.52, n));
	col = mix(col, dirt_light.rgb, smoothstep(0.52, 0.80, n));

	// Brighter packed footpath along the centre of the road so paths lead the eye.
	float center_wear = 1.0 - smoothstep(0.08, 0.62, across + (n - 0.5) * 0.14);
	col = mix(col, dirt_light.rgb * 1.08, center_wear * 0.42);

	// Crisp darker worn earth verge framing both sides of the path.
	float rim = max(1.0 - smoothstep(0.46, 0.76, shape), smoothstep(0.66, 0.92, across));
	col = mix(col, rim_color.rgb, rim * 0.68);

	// Stepping stones & gravel pebbles scattered along the trodden core.
	vec2 cell = floor(p * 1.9);
	vec2 local = fract(p * 1.9) - 0.5;
	vec2 jitter = vec2(hash(cell + 3.1), hash(cell + 9.7)) - 0.5;
	float pick = step(1.0 - pebble_amount * 0.42, hash(cell));
	float dot_mask = 1.0 - smoothstep(0.10, 0.19 + 0.045 * hash(cell + 1.7), length((local - jitter * 0.45) * vec2(1.0, 1.25)));
	col = mix(col, pebble_color.rgb, pick * dot_mask * (1.0 - rim * 0.8) * 0.62);

	ALBEDO = col;
	ROUGHNESS = 0.96;
	ALPHA = clamp(shape, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.36;
}
