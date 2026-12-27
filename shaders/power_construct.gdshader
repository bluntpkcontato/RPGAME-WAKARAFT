shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;
// Constructo espiritual/energético estilizado (espada do Julgamento, escudo Aegis,
// lâminas espectrais, lança do relâmpago, selos 3D): facetas marcadas, borda fresnel
// incandescente, ondas de energia correndo no eixo UV.y e dissolução em brasa.

uniform vec4 core_color : source_color = vec4(1.0, 0.82, 0.16, 0.90);
uniform vec4 rim_color : source_color = vec4(1.0, 0.98, 0.72, 1.0);
uniform float glow : hint_range(0.5, 4.0) = 1.65;
uniform float flow_speed : hint_range(-8.0, 8.0) = 2.4;
uniform float rim_power : hint_range(0.6, 5.0) = 1.85;
uniform float pulse : hint_range(0.0, 0.5) = 0.12;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mult : hint_range(0.0, 1.0) = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

uniform bool power_ink = false;

void fragment() {
	vec3 ink_normal = normalize(NORMAL);
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	float ndv = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, rim_power);

	// Iluminação estilizada de facetas (cel-stepped) para a silhueta 3D saltar no dia e na noite
	float key = clamp(dot(n, normalize(vec3(0.45, 0.75, 0.5))) * 0.5 + 0.5, 0.0, 1.0);
	float facet = floor(key * 4.0 + 0.35) / 4.0;

	// Faixas de energia correndo pelo comprimento do constructo
	float n1 = noise(vec2(UV.x * 7.0, UV.y * 8.0 - TIME * flow_speed));
	float n2 = noise(vec2(UV.x * 14.0 + 3.1, UV.y * 16.0 - TIME * flow_speed * 1.6));
	float wave = smoothstep(0.35, 0.85, n1 * 0.65 + n2 * 0.35);

	// Dissolução suave subindo da ponta/base com borda incandescente
	float d_mask = UV.y * 0.55 + n1 * 0.45;
	float edge = 0.0;
	if (dissolve > 0.001) {
		float cut = dissolve * 1.15;
		if (d_mask < cut - 0.14) {
			discard;
		}
		edge = smoothstep(cut + 0.12, cut - 0.12, d_mask);
	}

	float beat = 1.0 + sin(TIME * 11.0 + UV.y * 6.0) * pulse;
	vec3 base = core_color.rgb * (0.68 + facet * 0.52);
	vec3 col = mix(base, rim_color.rgb, clamp(rim * 0.85 + wave * 0.28, 0.0, 1.0));
	col = mix(col, rim_color.rgb * 1.8, edge);

	ALBEDO = col * glow * beat;
	ALPHA = clamp((core_color.a + rim * 0.25 + edge * 0.4) * alpha_mult, 0.0, 0.98);
	if (power_ink) {
		float facing = dot(ink_normal, VIEW);
		float d = facing * facing;
		float px = clamp(fwidth(d), 0.0001, 0.055);
		float ink = 0.83 * (1.0 - smoothstep(0.7 * px, 2.0 * px, d));
		ALBEDO = mix(ALBEDO, vec3(0.005, 0.014, 0.04), ink);
	}
}
