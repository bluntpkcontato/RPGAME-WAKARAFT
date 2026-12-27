shader_type spatial;
// Marcas no chão dos poderes, desenhadas em código: círculo de runas (mode 0),
// alvo (1), rachaduras em brasa/gelo (2) e poça de geada/fogo (3).
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.5, 0.85, 1.0, 1.0);
uniform int mode = 0;
uniform float progress = 1.0;   // 0..1: a marca se abre
uniform float fade = 1.0;       // 1..0: some
uniform float spin = 0.6;
uniform float seed = 0.0;

#include "res://shaders/power_ink.gdshaderinc"

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float ring(float r, float at, float width) {
	return smoothstep(width, width * 0.35, abs(r - at));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) / max(progress, 0.001);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x);
	float shade = 0.0;
	if (mode == 0) {
		float turn = a + TIME * spin;
		shade = ring(r, 0.96, 0.03) + ring(r, 0.86, 0.015) + ring(r, 0.5, 0.02);
		// runas: blocos acesos e apagados entre os anéis, girando
		float cell = floor((turn / TAU) * 28.0);
		vec2 inside = vec2(fract((turn / TAU) * 28.0), (r - 0.66) / 0.14);
		if (inside.y > 0.0 && inside.y < 1.0) {
			vec2 px = floor(inside * vec2(3.0, 4.0));
			shade += step(0.55, hash(px + cell * 7.0)) * step(0.0, px.x) * step(inside.x, 0.8) * 0.85;
		}
		// estrela de seis pontas
		float back = a - TIME * spin * 0.6;
		float star = abs(fract(back / TAU * 6.0) - 0.5);
		float edge = 0.5 / cos((star - 0.5) * 0.9);
		shade += ring(r, 0.5 * edge * 0.95, 0.018) * step(r, 0.84);
		shade += (1.0 - r) * 0.16;
	} else if (mode == 1) {
		float turn = a + TIME * spin;
		float dash = step(0.35, fract(turn / TAU * 16.0));
		shade = ring(r, 0.95, 0.045) * dash + ring(r, 0.55 + 0.04 * sin(TIME * 9.0), 0.02);
		float cross_line = min(abs(p.x), abs(p.y));
		shade += smoothstep(0.022, 0.006, cross_line) * step(0.62, r) * step(r, 0.9);
		shade += smoothstep(1.0, 0.7, r) * 0.1;
	} else if (mode == 2) {
		// rachaduras: veios radiais tortos, mais finos para fora
		float warp = noise(p * 5.0) * 1.6 + noise(p * 13.0) * 0.5;
		float lines = abs(fract((a / TAU) * 9.0 + warp * 0.55) - 0.5);
		shade = smoothstep(0.09 * (1.0 - r), 0.0, lines) * smoothstep(1.0, 0.55, r) * 1.3;
		shade += ring(r, 0.42 + 0.1 * noise(vec2(a * 4.0, 1.0)), 0.03) * 0.7;
		shade += smoothstep(0.45, 0.0, r) * 0.45;
	} else {
		float blot = noise(p * 4.0 + vec2(TIME * 0.35, -TIME * 0.2)) * 0.65 + noise(p * 11.0 - TIME * 0.5) * 0.35;
		float mask = smoothstep(1.0, 0.45, r + (blot - 0.5) * 0.7);
		shade = mask * (0.25 + 0.75 * smoothstep(0.45, 0.8, blot));
	}
	float line = ink_edge(clamp(shade, 0.0, 1.0), 0.22, 0.4);
	// degraus de cor, para combinar com os sprites em pixel art
	shade = floor(clamp(shade, 0.0, 1.0) * 5.0 + 0.3) / 5.0;
	ALBEDO = mix(color.rgb, vec3(1.0), smoothstep(0.85, 1.0, shade) * 0.3);
	ALBEDO = mix(ALBEDO, INK, line * 0.85);
	ALPHA = max(shade, line * 0.6) * color.a * fade;
}
