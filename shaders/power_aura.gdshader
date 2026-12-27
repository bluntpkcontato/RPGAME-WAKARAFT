shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Camada externa de aura espiritual (halo Fresnel aditivo ao redor do constructo 3D).

uniform vec4 aura_color : source_color = vec4(1.0, 0.84, 0.22, 0.72);
uniform float rim_power : hint_range(0.5, 5.0) = 1.6;
uniform float flow_speed : hint_range(-8.0, 8.0) = 3.2;
uniform float intensity : hint_range(0.1, 4.0) = 1.35;
uniform float alpha_mult : hint_range(0.0, 1.0) = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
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

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	float rim = pow(1.0 - clamp(abs(dot(n, VIEW)), 0.0, 1.0), rim_power);
	float streak = noise(vec2(UV.x * 8.0, UV.y * 10.0 - TIME * flow_speed));
	float mask = clamp((0.18 + rim * 1.15) * (0.65 + streak * 0.55), 0.0, 1.0);
	ALBEDO = aura_color.rgb * intensity;
	ALPHA = mask * aura_color.a * alpha_mult;
}
