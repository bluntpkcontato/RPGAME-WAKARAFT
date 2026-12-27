shader_type spatial;
render_mode diffuse_burley, specular_disabled;
// Calçamento do cais: pedras irregulares em coordenadas do mundo, areia nas juntas
// e borda comida do lado da terra.
uniform vec3 warm : source_color = vec3(0.64, 0.53, 0.38);
uniform vec3 cool : source_color = vec3(0.50, 0.47, 0.43);
uniform vec3 joint : source_color = vec3(0.30, 0.23, 0.16);
uniform vec4 rect = vec4(-8.0, 299.0, 48.0, 328.0);   // x0, z0, x1, z1
uniform float cell = 0.82;
varying vec3 world;

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1, 0)).x, f.x), mix(hash2(i + vec2(0, 1)).x, hash2(i + vec2(1, 1)).x, f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz / cell;
	vec2 base = floor(p), f = fract(p);
	vec2 near_cell = vec2(0.0), near_to = vec2(0.0);
	float best = 9.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		vec2 r = g + 0.15 + hash2(base + g) * 0.7 - f;
		float d = dot(r, r);
		if (d < best) { best = d; near_cell = g; near_to = r; }
	}
	float edge = 9.0;
	for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
		vec2 g = near_cell + vec2(float(x), float(y));
		vec2 r = g + 0.15 + hash2(base + g) * 0.7 - f;
		if (dot(near_to - r, near_to - r) > 0.0001) edge = min(edge, dot(0.5 * (near_to + r), normalize(r - near_to)));
	}
	float tone = hash2(base + near_cell + 7.3).y;
	float soil = noise(world.xz * 0.22) * 0.7 + noise(world.xz * 0.9) * 0.3;
	vec3 stone = mix(cool, warm, smoothstep(0.25, 0.75, tone * 0.55 + soil * 0.55)) * (0.86 + 0.26 * hash2(base + near_cell).x);
	stone *= 0.94 + 0.10 * noise(world.xz * 7.0);
	float stone_mask = smoothstep(0.035, 0.085, edge);
	stone *= 1.0 + 0.16 * smoothstep(0.12, 0.06, edge) * stone_mask;   // quina clara
	// Areia acumulada cobre parte das pedras.
	vec3 sand = warm * 1.18;
	ALBEDO = mix(mix(joint, stone, stone_mask), sand, smoothstep(0.66, 0.82, soil) * 0.55);
	float inland = min(world.z - rect.y, min(world.x - rect.x, rect.z - world.x));
	if (inland < 0.3 + noise(world.xz * 0.7) * 2.4 && stone_mask < 0.5 || inland < noise((base + near_cell) * 0.9) * 2.0) discard;
	ROUGHNESS = 0.92;
}
