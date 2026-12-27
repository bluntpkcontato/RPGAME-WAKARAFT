shader_type spatial;
render_mode cull_back, shadows_disabled;
// Constructo sólido facetado (cometa glacial, obeliscos de gelo, meteoro vulcânico,
// presas de magma, cratera de pedra): normal reta por faceta, veios emissivos e rim.

uniform vec4 base_color : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform vec4 glow_color : source_color = vec4(0.25, 0.72, 1.0, 1.0);
uniform float emission_strength : hint_range(0.0, 4.0) = 1.2;
uniform float rim_strength : hint_range(0.0, 3.0) = 1.1;
uniform float roughness_val : hint_range(0.05, 1.0) = 0.25;
uniform float flow_speed : hint_range(-6.0, 6.0) = 1.6;
uniform float vein_amount : hint_range(0.0, 1.0) = 0.45;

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
	NORMAL = n;
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.1);
	float vein = smoothstep(0.52, 0.9, noise(vec2(UV.x * 9.0, UV.y * 7.0 - TIME * flow_speed)));
	float pulse = 0.88 + 0.12 * sin(TIME * 10.0 + UV.y * 5.0);

	ALBEDO = mix(base_color.rgb, glow_color.rgb, vein * vein_amount * 0.45);
	ROUGHNESS = roughness_val;
	METALLIC = 0.08;
	EMISSION = glow_color.rgb * (rim * rim_strength + vein * vein_amount * emission_strength + 0.18 * emission_strength) * pulse;
	if (power_ink) {
		float facing = dot(ink_normal, VIEW);
		float d = facing * facing;
		float px = clamp(fwidth(d), 0.0001, 0.055);
		float ink = 0.83 * (1.0 - smoothstep(0.7 * px, 2.0 * px, d));
		ALBEDO = mix(ALBEDO, vec3(0.005, 0.014, 0.04), ink);
		EMISSION *= 1.0 - ink;
	}
}
