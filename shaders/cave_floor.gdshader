shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Chão das cavernas: terra batida e lajes talhadas com manchas orgânicas,
// seixos, rachaduras e placas úmidas que refletem a luz dos braseiros.

uniform vec3 color_a : source_color = vec3(0.23, 0.18, 0.15);
uniform vec3 color_b : source_color = vec3(0.32, 0.26, 0.21);
uniform float slabs = 0.0; // 1.0 = lajes talhadas (cripta)
uniform sampler2D detail_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_nor : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float detail_scale = 0.2;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.7;
uniform float use_normal = 0.0;

varying vec3 world;

// Hash sem sin(): não perde precisão longe do centro do mapa.
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
			mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float big = noise(p * 0.20);
	float mid = noise(p * 0.85 + 17.0);
	float fine = noise(p * 4.4 + 41.0);
	vec3 col = mix(color_a, color_b, smoothstep(0.28, 0.76, big * 0.62 + mid * 0.38));
	col *= 0.85 + 0.30 * fine;

	// Seixos claros espalhados.
	vec2 cell = floor(p * 1.75);
	vec2 offset = vec2(hash12(cell + 3.0), hash12(cell + 9.0)) * 0.56 + 0.22;
	float pebble = 1.0 - smoothstep(0.065, 0.14, length(fract(p * 1.75) - offset));
	col = mix(col, color_b * 1.52, pebble * step(0.73, hash12(cell)));

	// Poças rasas de umidade no piso (escurecem levemente e reduzem roughness).
	float damp = smoothstep(0.64, 0.84, noise(p * 0.38 + vec2(11.3, -6.7)));
	col *= mix(1.0, 0.76, damp);

	if (slabs > 0.5) {
		vec2 q = p * 0.5;
		q.x += step(1.0, mod(q.y, 2.0)) * 0.5;
		vec2 edge = abs(fract(q) - 0.5);
		float joint = smoothstep(0.45, 0.492, max(edge.x, edge.y));
		float bevel = smoothstep(0.39, 0.45, max(edge.x, edge.y)) * (1.0 - joint);
		col *= 0.90 + 0.22 * hash12(floor(q));
		col += color_b * bevel * 0.10;
		col = mix(col, color_a * 0.42, joint);
	} else {
		float crack = 1.0 - smoothstep(0.012, 0.036, abs(noise(p * 0.72 + 5.0) - 0.5));
		// Só em alguns trechos: em todo o chão pareciam rabiscos.
		crack *= smoothstep(0.56, 0.74, noise(p * 0.27 + 31.0));
		col = mix(col, color_a * 0.55, crack * 0.4);
	}

	float luma = dot(texture(detail_tex, p * detail_scale).rgb, vec3(0.3, 0.59, 0.11));
	col *= mix(1.0, clamp(luma * 2.3, 0.45, 1.6), detail_strength);
	if (use_normal > 0.5) {
		vec3 tn = texture(detail_nor, p * detail_scale).xyz * 2.0 - 1.0;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(tn.x, tn.z, tn.y)), 0.0)).xyz);
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.32, damp);
	SPECULAR = mix(0.22, 0.68, damp);
}
