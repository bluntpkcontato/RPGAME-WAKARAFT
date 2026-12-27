shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
// Água subterrânea das cavernas: ondas orgânicas com ruído quintic, cáusticas
// bioluminescentes, normais analíticas para reflexo de braseiros/cristais e
// borda de espuma/umidade sutil.

uniform vec3 deep : source_color = vec3(0.08, 0.2, 0.26);
uniform vec3 shine : source_color = vec3(0.35, 0.8, 0.9);
uniform float wave_height = 0.024;
uniform float shimmer_strength = 0.2;

varying vec3 world;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.54;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.02 + vec2(2.7, 1.9);
		a *= 0.48;
	}
	return v;
}

float caustics(vec2 p, float t) {
	float a = vnoise(p * 1.15 + vec2(t * 0.16, -t * 0.24));
	float b = vnoise(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 1.35 + vec2(5.1 - t * 0.14, -t * 0.19));
	float web = 1.0 - abs(a - b);
	return pow(clamp(web, 0.0, 1.0), 7.5);
}

vec2 ripple_slope(vec2 p, float t) {
	vec2 s = vec2(0.0);
	vec2 d1 = vec2(0.62, 0.78);
	s += d1 * cos(dot(p, d1) * 1.65 - t * 1.05 + sin(dot(p, d1.yx) * 0.85) * 1.4) * 0.048;
	vec2 d2 = vec2(-0.81, 0.58);
	s += d2 * cos(dot(p, d2) * 2.7 - t * 1.45 + sin(dot(p, d2.yx) * 1.2) * 1.2) * 0.030;
	vec2 d3 = vec2(0.28, -0.96);
	s += d3 * cos(dot(p, d3) * 4.1 - t * 1.95 + sin(dot(p, d3.yx) * 1.9) * 1.0) * 0.016;
	return s;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float swell = sin(world.x * 1.25 + TIME * 1.15) * cos(world.z * 1.1 - TIME * 0.85);
	VERTEX.y += swell * wave_height;
}

void fragment() {
	vec2 p = world.xz;
	float t = TIME;

	// Correntes sutis e profundidade variável.
	float flow = fbm(p * 0.48 + vec2(t * 0.09, -t * 0.12));
	float detail = fbm(p * 1.35 - vec2(t * 0.14, t * 0.11));
	vec3 shallow = mix(deep * 1.35, shine, 0.09);
	vec3 base_col = mix(deep * 0.72, shallow, smoothstep(0.22, 0.82, flow));

	// Cáusticas orgânicas sob a superfície.
	float caust = caustics(p, t);
	float glint = smoothstep(0.62, 0.96, flow * 0.55 + detail * 0.55);

	// Normais onduladas no espaço da câmera para especular vivo de tochas/cristais.
	vec2 slope = ripple_slope(p, t);
	vec3 world_n = normalize(vec3(-slope.x * 2.4, 1.0, -slope.y * 2.4));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Fresnel: ângulos rasantes refletem mais o brilho mineral da caverna.
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);

	// Espuma/filme mineral bem suave nas cristas.
	float crest = smoothstep(0.76, 0.94, flow * 0.5 + detail * 0.5);
	ALBEDO = mix(base_col, mix(shallow, shine, 0.35), crest * 0.18 + fresnel * 0.18);
	EMISSION = shine * (caust * 0.09 + glint * shimmer_strength * 0.3 + fresnel * 0.1);
	ROUGHNESS = mix(0.08, 0.22, detail);
	METALLIC = 0.18;
	SPECULAR = 0.78;
}
