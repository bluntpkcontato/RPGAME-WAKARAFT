shader_type spatial;
// Feixe de energia (cilindro): ruído correndo ao longo dele, miolo claro e borda suave.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.5, 0.85, 1.0, 1.0);
uniform float flow = 6.0;
uniform float grain = 14.0;
uniform float cut = 0.25;     // quanto o ruído abre buracos
uniform float fade = 1.0;
uniform float tip_fade = 0.0;   // fração do comprimento que some na ponta

varying float along;

#include "res://shaders/power_ink.gdshaderinc"

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	along = VERTEX.y;
	// a borda treme
	float wob = noise(vec2(VERTEX.y * 3.0 - TIME * flow * 2.0, UV.x * 8.0)) - 0.5;
	VERTEX.xz *= 1.0 + wob * 0.5;
}

void fragment() {
	float n = noise(vec2(UV.x * 10.0, along * grain * 0.2 - TIME * flow)) * 0.6
			+ noise(vec2(UV.x * 23.0, along * grain * 0.5 - TIME * flow * 1.7)) * 0.4;
	float rim = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float shade = smoothstep(cut, 1.0, n + rim * 0.45);
	shade = floor(shade * 4.0 + 0.6) / 4.0;
	ALBEDO = mix(color.rgb, vec3(1.0), smoothstep(0.9, 1.0, shade) * 0.35);
	ALPHA = clamp(shade, 0.0, 1.0) * color.a * fade * smoothstep(0.0, 0.25, rim);
	float line = 1.0 - smoothstep(0.3, 0.42, rim);
	ALBEDO = mix(ALBEDO, INK, line * 0.9);
	ALPHA = max(ALPHA, line * 0.75 * color.a * fade);
	if (tip_fade > 0.0) {
		ALPHA *= 1.0 - smoothstep(0.5 - tip_fade, 0.5, along);
	}
}
