shader_type spatial;
// Zahra: a cidade se monta grão a grão quando alguém chega perto e volta a ser areia quando se vai.
// Alfa do vértice: 1 = pedra, ~0.5 = água, ~0.25 = luz acesa.
render_mode cull_disabled, specular_disabled;
global uniform vec3 occlusion_focus;
#include "res://shaders/threat_fade.gdshaderinc"
uniform float form = 0.0;
uniform float tall = 17.0;
varying vec3 stone;
varying float kind;
varying vec3 spot;

float grain(vec3 p) {
	vec3 i = floor(p);
	return fract(sin(dot(i, vec3(12.99, 78.23, 37.72))) * 43758.55);
}

float soft(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(grain(i), grain(i + vec3(1, 0, 0)), f.x), mix(grain(i + vec3(0, 1, 0)), grain(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(grain(i + vec3(0, 0, 1)), grain(i + vec3(1, 0, 1)), f.x), mix(grain(i + vec3(0, 1, 1)), grain(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	stone = OUTPUT_IS_SRGB ? COLOR.rgb : pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4));
	kind = COLOR.a;
	spot = VERTEX;
	float loose = 1.0 - smoothstep(0.55, 1.0, form);
	float heat = 0.10 + 0.55 * loose;
	float high = clamp(VERTEX.y / tall, 0.0, 1.0);
	// firme no chão, tremendo de leve no alto, como ar quente
	VERTEX.x += sin(VERTEX.y * 1.4 + TIME * 2.1) * heat * high * 0.55;
	VERTEX.z += cos(VERTEX.y * 1.1 + TIME * 1.7) * heat * high * 0.35;
}

void fragment() {
	// de baixo para cima, do meio para fora, com a borda comida em grãos
	float wait = 0.62 * clamp(spot.y / tall, 0.0, 1.0) + 0.16 * clamp(length(spot.xz) / 20.0, 0.0, 1.0)
		+ 0.14 * soft(spot * 1.3) + 0.06 * grain(spot * 9.0);
	float left = form * 1.06 - wait;
	if (left < 0.0) {
		discard;
	}
	float edge = (1.0 - smoothstep(0.0, 0.07, left)) * (1.0 - step(0.999, form));
	vec3 tone = stone;
	float shine = 0.0;
	if (kind < 0.35) {
		shine = 0.9 + 0.12 * sin(TIME * 5.0 + spot.x * 3.0 + spot.z);
	} else if (kind < 0.75) {
		float w = soft(vec3(spot.xz * 1.6 + vec2(TIME * 0.25, -TIME * 0.18), TIME * 0.35));
		float line = smoothstep(0.045, 0.0, abs(w - 0.5));
		tone = mix(stone * 0.8, stone * 1.35, w) + vec3(0.55, 0.65, 0.6) * line * 0.5;
		shine = 0.10 + 0.3 * line;
	}
	// brilho pálido na silhueta: bonita demais para ser de verdade
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	ALBEDO = mix(tone, vec3(1.0, 0.72, 0.34), edge * 0.8);
	EMISSION = tone * shine + vec3(1.0, 0.56, 0.18) * edge * 1.5 + vec3(0.36, 0.62, 0.72) * rim * 0.16;
	ROUGHNESS = 0.9;
	vec3 focus = (VIEW_MATRIX * vec4(occlusion_focus, 1.0)).xyz;
	float mask = step(0.35, VERTEX.z - focus.z) * (1.0 - smoothstep(1.4, 2.6, length(VERTEX.xy - focus.xy)));
	mask = max(mask, threat_mask(VIEW_MATRIX, VERTEX));
	float threshold = fract(dot(floor(FRAGCOORD.xy), vec2(0.75488, 0.56984)));
	if (mask * 0.96 > threshold) {
		discard;
	}
}
