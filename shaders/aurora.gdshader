shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Aurora Boreal: cortinas de luz vertical (esmeralda -> turquesa -> violeta)
// visíveis tanto na neve clara do dia quanto brilhando intensamente à noite.
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 2.5) = 1.0;
uniform float speed : hint_range(0.0, 2.0) = 0.45;
uniform float phase : hint_range(0.0, 6.2831) = 0.0;
uniform float reflect_mode : hint_range(0.0, 1.0) = 0.0;

uniform vec3 color_low : source_color = vec3(0.06, 0.96, 0.58);
uniform vec3 color_mid : source_color = vec3(0.08, 0.78, 1.00);
uniform vec3 color_high : source_color = vec3(0.58, 0.24, 0.98);
// "Vermelho é aviso": 0 = aurora de sempre, 1 = vermelha (missões do Capítulo II).
uniform float warning : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(11.3, 5.7);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	float t = TIME * speed + phase;
	float sway_mask = (1.0 - reflect_mode) * smoothstep(0.0, 0.45, UV.y);
	float w1 = sin(UV.x * 7.2 + t * 1.15) * 0.75;
	float w2 = cos(UV.x * 13.0 - t * 0.85) * 0.34;
	VERTEX.z += (w1 + w2) * sway_mask;
	VERTEX.x += sin(UV.x * 4.5 - t * 0.65) * 0.32 * sway_mask;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * speed + phase;

	if (reflect_mode > 0.5) {
		// Reflexo sedoso de aurora dançando na superfície do gelo ou altar.
		vec2 c = UV * 2.0 - 1.0;
		float edge = 1.0 - smoothstep(0.28, 0.98, length(c));
		vec2 p = v_world.xz * 0.085;
		float warp = fbm(p * 1.15 + vec2(t * 0.22, -t * 0.14));
		float ribbon_a = pow(sin(p.x * 2.2 + p.y * 1.6 + warp * 5.0 + t * 0.65) * 0.5 + 0.5, 2.0);
		float ribbon_b = pow(sin(p.x * 3.4 - p.y * 2.1 + warp * 3.8 - t * 0.48) * 0.5 + 0.5, 2.4);
		float shimmer = fbm(p * 2.4 - vec2(t * 0.28, t * 0.16));
		float glow = (ribbon_a * 0.72 + ribbon_b * 0.52) * (0.48 + 0.72 * shimmer) * edge;

		vec3 col = mix(color_low, color_mid, smoothstep(0.22, 0.72, warp));
		col = mix(col, color_high, smoothstep(0.54, 0.92, ribbon_b + shimmer * 0.35) * 0.75);
		col = mix(col, vec3(1.0, 0.10, 0.14) * (0.55 + 0.45 * shimmer), warning);
		float alpha_scale = mix(0.36, 0.78, night);
		float a = clamp(glow * strength * alpha_scale, 0.0, 0.76);
		ALBEDO = col * mix(0.95, 1.65, night);
		ALPHA = a;
	} else {
		// Cortina boreal: raios verticais cintilantes com base esmeralda e topo violeta.
		float u = UV.x;
		float v = UV.y;
		float horiz_fade = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.88, 1.0, u));
		float drift = fbm(vec2(u * 3.8 + t * 0.16, t * 0.10));
		float bottom_wave = 0.06 + 0.11 * sin(u * 7.5 + t * 0.85 + drift * 3.0);
		float base_soft = smoothstep(0.0, 0.22, v);
		float vert_in = smoothstep(bottom_wave, bottom_wave + 0.30, v) * base_soft;
		float vert_out = 1.0 - smoothstep(0.36, 1.0, v);
		float vert_mask = vert_in * pow(vert_out, 1.15);

		float ray_coord = u * 16.0 + drift * 3.6 + sin(v * 2.2 - t * 0.5) * 0.30;
		float rays_a = pow(sin(ray_coord + t * 0.85) * 0.5 + 0.5, 1.85);
		float rays_b = pow(vnoise(vec2(u * 24.0 - t * 0.42, v * 1.6 + t * 0.15)), 1.35);
		float rays_c = 0.60 + 0.40 * sin(u * 38.0 + t * 1.2 + drift * 4.5);
		float curtain = (0.42 + 0.58 * rays_a) * (0.50 + 0.65 * rays_b) * rays_c;

		// Fio brilhante suave na faixa inferior da cortina (sem borda reta no pé).
		float lower_rim = exp(-pow((v - (bottom_wave + 0.20)) * 4.6, 2.0)) * base_soft * (0.65 + 0.55 * rays_a);

		vec3 col = mix(color_low, color_mid, smoothstep(0.18, 0.54, v));
		col = mix(col, color_high, smoothstep(0.44, 0.86, v));
		col = mix(col, vec3(0.42, 1.0, 0.78), clamp(lower_rim * 0.50, 0.0, 0.60));

		col = mix(col, mix(vec3(1.0, 0.07, 0.10), vec3(0.78, 0.05, 0.42), smoothstep(0.30, 0.86, v)), warning);
		float intensity = (curtain * vert_mask + lower_rim * 0.48 * vert_out) * horiz_fade;
		float alpha_scale = mix(0.56, 0.95, night);
		float a = clamp(intensity * strength * alpha_scale, 0.0, 0.86);
		ALBEDO = col * mix(1.05, 1.95, night);
		ALPHA = a;
	}
}
