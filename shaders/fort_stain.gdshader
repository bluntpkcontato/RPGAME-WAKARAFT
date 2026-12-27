shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled, specular_schlick_ggx;
// Marcas chapadas do Forte Caído. INSTANCE_CUSTOM = (semente, tipo, comprimento, força).
// 0 poça de sangue, 1 rastro de arrasto, 2 respingo que escorre na parede, 3 geada no chão.
#include "res://shaders/fire_ramp.gdshaderinc"
varying vec4 data;

void vertex() {
	data = INSTANCE_CUSTOM;
}

float grain(vec2 p, float k) {
	return fire_noise(vec3(p * k, data.x * 91.0));
}

float drops(vec2 p, float cells, float keep, float size) {
	vec2 q = p * cells;
	vec2 cell = floor(q);
	float r = fire_hash(vec3(cell, data.x * 53.0));
	vec2 off = vec2(fire_hash(vec3(cell, 3.0)), fire_hash(vec3(cell, 9.0))) * 0.5 + 0.25;
	return step(keep, r) * smoothstep(size * (r * 1.4 - 0.4) , size * 0.35, length(fract(q) - off));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float a = 0.0;
	float rim = 0.0;
	if (data.y < 0.5) {
		float edge = 0.30 + 0.34 * grain(p, 2.2) + 0.14 * grain(p, 6.5);
		a = smoothstep(edge + 0.03, edge - 0.03, d);
		rim = smoothstep(edge - 0.13, edge - 0.02, d);
		a = max(a, drops(p + 3.0, 6.0, 0.55, 0.26) * smoothstep(1.0, 0.55, d));
	} else if (data.y < 1.5) {
		vec2 q = vec2(p.x * data.z, p.y);
		float path = p.y + (grain(vec2(p.x, 0.0), 1.6) - 0.5) * 0.7;
		float hair = fire_noise(vec3(q.x * 0.9, path * 13.0, data.x * 91.0));
		float along = smoothstep(-1.0, -0.86, p.x) * smoothstep(1.0, 0.15, p.x);
		a = smoothstep(0.62, 0.30, abs(path) + hair * 0.42 + (1.0 - along) * 0.55);
		a *= smoothstep(0.16, 0.5, hair + along * 0.42);
		rim = hair;
	} else if (data.y < 2.5) {
		vec2 c = p + vec2(0.0, 0.42);
		float edge = 0.20 + 0.30 * grain(p, 3.4);
		a = smoothstep(edge + 0.03, edge - 0.02, length(c));
		a = max(a, drops(p + 5.0, 7.0, 0.5, 0.28) * smoothstep(0.95, 0.35, length(c)));
		float column = floor(p.x * 9.0);
		float run = fire_hash(vec3(column, data.x * 77.0, 1.0));
		float mid = abs(fract(p.x * 9.0) - 0.5);
		float reach = -0.42 + run * 1.25 * smoothstep(0.5, 0.0, abs(p.x));
		a = max(a, step(-0.45, p.y) * smoothstep(reach + 0.02, reach - 0.02, p.y) * smoothstep(0.30, 0.18, mid) * step(0.35, run));
		rim = smoothstep(edge - 0.10, edge, length(c));
	} else {
		float n = grain(p, 1.7) * 0.6 + grain(p, 5.0) * 0.28 + grain(p, 13.0) * 0.12;
		a = smoothstep(0.40, 0.62, n * 1.25 - d * d * 0.55) * 0.62;
	}
	bool frost = data.y > 2.5;
	float dry = grain(p, 9.0);
	vec3 blood = mix(vec3(0.105, 0.004, 0.008), vec3(0.034, 0.002, 0.005), clamp(rim * 0.8 + dry * 0.35, 0.0, 1.0));
	ALBEDO = frost ? vec3(0.62, 0.76, 0.92) : blood;
	ROUGHNESS = frost ? 0.7 : mix(0.48, 0.75, dry);
	SPECULAR = frost ? 0.3 : 0.35;
	ALPHA = a * data.w * (frost ? 1.0 : 0.93);
}
