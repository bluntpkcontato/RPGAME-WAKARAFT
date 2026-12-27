shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Paredão do Cervo: gelo velho em lascas, escuro no miolo e claro nas quinas, com planos de
// fratura em três profundidades e luz que respira por dentro. UV em metros, COLOR.r = lasca.
#include "res://shaders/snow_noise.gdshaderinc"
uniform float height_m = 17.0;

float cut(vec2 p, float thin) { return 1.0 - smoothstep(0.0, thin, sn_crack(p)); }

void fragment() {
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 slide = vec2(dot(look, vec3(0.707, 0.0, -0.707)), look.y);
	vec2 p = UV + vec2(sn_noise(UV * 0.5), sn_noise(UV * 0.5 + 19.0)) * 0.9;
	float up = clamp(UV.y / height_m, 0.0, 1.0);
	// Fraturas inclinadas e compridas, em vez de favo.
	mat2 lean = mat2(vec2(0.86, 0.50), vec2(-0.50, 0.86));
	vec2 q = lean * p;
	vec2 far = lean * (p - slide * 2.6);
	vec2 mid = lean * (p - slide * 1.1);
	float body = sn_fbm((p - slide * 1.8) * vec2(0.24, 0.15) + 60.0);
	vec3 col = mix(vec3(0.008, 0.055, 0.21), vec3(0.03, 0.27, 0.60), smoothstep(0.28, 0.72, body));
	col = mix(col, vec3(0.05, 0.36, 0.66), cut(far * vec2(0.42, 0.13) + 90.0, 0.16) * 0.55);
	col = mix(col, vec3(0.16, 0.60, 0.86), cut(mid * vec2(0.55, 0.12) + 31.0, 0.07) * 0.50);
	float milk = smoothstep(0.52, 0.80, sn_fbm((p - slide * 0.6) * 0.42 + 8.0));
	col = mix(col, vec3(0.34, 0.70, 0.88), milk * 0.42);
	col *= mix(0.72, 1.35, COLOR.r);
	// Veio aberto na superfície, só em alguns trechos.
	float open_vein = cut(q * vec2(0.34, 0.075) + 3.0, 0.022) * smoothstep(0.40, 0.62, sn_noise(p * 0.23 + 70.0));
	col = mix(col, vec3(0.78, 0.95, 1.0), open_vein * 0.8);
	// Geada que entra pelas bordas e pelo pé, neve no alto.
	float side = smoothstep(7.5, 13.2, abs(UV.x) + (sn_noise(p * 0.9) - 0.5) * 3.5);
	float foot = 1.0 - smoothstep(0.4, 3.2, UV.y + (sn_noise(p * 1.3) - 0.5) * 2.2);
	float frost = max(side * 0.75, foot * 0.85) * mix(0.65, 1.0, sn_noise(p * 4.0));
	col = mix(col, vec3(0.56, 0.78, 0.92), frost);
	float cap = smoothstep(0.84, 0.94, up + (sn_noise(p * 0.8) - 0.5) * 0.16);
	col = mix(col, SNOW_LIT, cap);
	float bead = step(0.94, sn_hash(floor(mid * 2.6))) * (1.0 - smoothstep(0.06, 0.16, length(fract(mid * 2.6) - 0.5)));
	col += bead * vec3(0.18, 0.30, 0.34) * (1.0 - frost);
	ALBEDO = col;
	ROUGHNESS = mix(0.42, 0.80, max(frost, cap));
	SPECULAR = 0.35;
	EMISSION = col * (0.30 + 0.12 * sin(TIME * 0.8 + p.y * 0.25)) * (1.0 - cap) * (1.0 - frost * 0.6);
}
