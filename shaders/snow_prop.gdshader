shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
// Tudo o que fica em pé nas Terras Nevadas: cor do vértice (sRGB) x tinta, neve que pousa
// no que olha para cima, gelo com brilho próprio e copa que abre na frente do herói.
global uniform vec3 occlusion_focus;
#include "res://shaders/threat_fade.gdshaderinc"
#include "res://shaders/snow_noise.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform float snow : hint_range(0.0, 1.0) = 1.0;      // quanta neve pousa
uniform float ice : hint_range(0.0, 1.0) = 0.0;       // 1 = gelo
uniform float glow : hint_range(0.0, 3.0) = 0.0;
uniform float wind = 0.0;
uniform float grain = 0.16;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (wind > 0.0) {
		float up = smoothstep(0.1, 5.0, VERTEX.y) * 0.8 + VERTEX.y * 0.03;
		float gust = sin(TIME * 1.1 + dot(at.xz, vec2(0.17, 0.12))) + 0.35 * sin(TIME * 2.6 + at.x * 1.3);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(gust, 0.0, gust * 0.4) * wind * up;
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec3 n = normalize(wn);
	vec2 flat_p = vec2(wp.x + wp.z * 0.7, wp.y * 1.3 + wp.z * 0.4);
	float brush = sn_noise(flat_p * 1.6) * 0.6 + sn_noise(flat_p * 5.5) * 0.4;
	vec3 col = COLOR.rgb * tint.rgb * (1.0 + (brush - 0.5) * 2.0 * grain);
	float rough = 0.86;
	if (ice > 0.0) {
		// Por dentro: planos de fratura em duas profundidades que correm com o olhar,
		// bolhas de ar leitosas e miolo mais fundo de frente do que de lado.
		vec3 look = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec2 slide = vec2(look.x + look.z * 0.7, look.y * 1.3 + look.z * 0.4);
		float vein = 1.0 - smoothstep(0.0, 0.035, sn_crack(flat_p * vec2(0.55, 0.34) + brush * 0.18));
		vec2 inner = flat_p - slide * 0.55;
		float deep_vein = 1.0 - smoothstep(0.0, 0.10, sn_crack(inner * vec2(0.80, 0.42) + 11.0));
		float milk = smoothstep(0.50, 0.82, sn_fbm((flat_p - slide * 0.9) * 0.75 + 5.0));
		float facing = clamp(dot(n, look), 0.0, 1.0);
		vec3 core = col * mix(1.0, 0.62, smoothstep(0.25, 0.95, facing)) + vec3(0.0, 0.015, 0.05);
		core = mix(core, vec3(0.20, 0.62, 0.86), deep_vein * 0.38);
		core = mix(core, vec3(0.56, 0.84, 0.94), milk * 0.34);
		core = mix(core, vec3(0.80, 0.96, 1.0), vein * 0.55);
		float bead = step(0.90, sn_hash(floor(inner * 5.0) + 40.0)) * (1.0 - smoothstep(0.08, 0.20, length(fract(inner * 5.0) - 0.5)));
		core += bead * 0.22;
		col = mix(col, core, ice);
		rough = mix(rough, mix(0.10, 0.42, milk), ice);
	}
	float cover = smoothstep(0.52, 0.74, n.y + (sn_noise(wp.xz * 1.9) - 0.5) * 0.34) * snow;
	vec3 crust = sn_crust(wp.xz * 1.6);
	float white = max(cover, smoothstep(0.62, 0.80, min(col.r, col.b)) * (1.0 - ice));
	col = mix(col, SNOW_LIT, cover);
	col *= mix(1.0, mix(0.80, 1.0, smoothstep(0.2, 0.75, crust.z)), white);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(crust.x, 0.0, crust.y, 0.0)).xyz * 0.55 * white);
	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.9, cover);
	SPECULAR = mix(0.2, 0.75, ice * (1.0 - cover));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	EMISSION = col * (glow + rim * 0.45 * ice) * (1.0 - cover);

	vec3 focus = (VIEW_MATRIX * vec4(occlusion_focus, 1.0)).xyz;
	float high = step(occlusion_focus.y + 0.35, wp.y);
	float mask = step(0.3, VERTEX.z - focus.z) * (1.0 - smoothstep(0.95, 2.0, length(VERTEX.xy - focus.xy)));
	mask = max(mask, threat_mask(VIEW_MATRIX, VERTEX)) * high * 0.95;
	float dither = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (mask > dither) { discard; }
}
