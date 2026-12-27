shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Fita de pano: barra clara nas bordas, ponta com losango e um balanço preso nas duas pontas.
uniform vec4 cloth : source_color = vec4(0.25, 0.45, 0.80, 1.0);
uniform vec4 trim : source_color = vec4(0.91, 0.94, 0.96, 1.0);
uniform float sway = 0.10;
uniform float length_m = 6.0;
uniform float width_m = 0.8;

void vertex() {
	float hold = sin(UV.y * PI);
	VERTEX += NORMAL * sin(TIME * 1.5 + UV.y * length_m * 1.3 + UV.x * 1.4) * sway * hold;
}

void fragment() {
	float edge = min(UV.x, 1.0 - UV.x) * width_m;
	float border = smoothstep(0.05, 0.06, edge) * (1.0 - smoothstep(0.10, 0.11, edge));
	float from_end = min(UV.y, 1.0 - UV.y) * length_m;
	vec2 mark = vec2((UV.x - 0.5) * width_m, from_end - 0.65);
	float gem = abs(mark.x) * 1.3 + abs(mark.y);
	border = max(border, smoothstep(0.13, 0.14, gem) * (1.0 - smoothstep(0.19, 0.20, gem)));
	border = max(border, 1.0 - smoothstep(0.03, 0.04, abs(from_end - 0.22)));
	float folds = 0.90 + 0.10 * sin(UV.x * 11.0 + UV.y * 7.0);
	ALBEDO = mix(cloth.rgb, trim.rgb, border) * folds;
	ROUGHNESS = 0.92;
}
