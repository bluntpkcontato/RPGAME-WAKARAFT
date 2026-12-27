shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Ground shockwave / impact mark on a flat plane (organic_fx.gd).
// A ring front that travels outward with a noisy, uneven edge, a scuffed
// inner wash, optional radial cracks and a fade that breaks it apart.
uniform vec4 color : source_color = vec4(1.0, 0.85, 0.6, 1.0);
uniform vec4 dark_color : source_color = vec4(0.18, 0.13, 0.09, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;  // ring front 0..1 of the radius
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float thickness = 0.16;
uniform float wobble = 0.22;     // how uneven the front is
uniform float cracks = 0.0;      // 0..1 radial crack marks
uniform float scorch = 0.35;     // darkened ground under the blast
uniform float seed = 0.0;

#include "res://shaders/power_ink.gdshaderinc"

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	// Angle noise that wraps: sample on a circle.
	vec2 ring_uv = vec2(cos(ang), sin(ang)) * 2.4 + seed;
	float edge_n = vnoise(ring_uv) * 0.65 + vnoise(ring_uv * 2.7 + 5.0) * 0.35;
	float front = progress * (1.0 - wobble * 0.5 + edge_n * wobble);
	float th = thickness * (0.6 + edge_n * 0.8) * (1.0 - progress * 0.55);
	float ring = 1.0 - smoothstep(0.0, th, abs(r - front));
	ring *= smoothstep(front + th, front - th * 0.2, r) * 0.6 + 0.4;

	// Scuffed wash behind the front.
	float grain = vnoise(p * 7.0 + seed * 3.0);
	float wash = step(r, front) * (0.35 + grain * 0.5) * scorch * (1.0 - progress * 0.5);

	// Radial cracks: thin jagged spokes inside the front.
	float spokes = 7.0 + floor(hash(vec2(seed, 2.0)) * 5.0);
	float a = ang / 6.28318 * spokes + vnoise(vec2(r * 4.0, seed)) * 0.9;
	float crack = (1.0 - smoothstep(0.0, 0.06 + r * 0.04, abs(fract(a) - 0.5) * 2.0 - 0.9)) * step(r, front * 0.95) * step(0.12, r);
	crack *= cracks * step(0.35, vnoise(vec2(floor(a), seed)));

	// Breaking apart as it fades.
	float holes = smoothstep((1.0 - fade) - 0.1, (1.0 - fade) + 0.1, vnoise(p * 4.5 + seed * 1.7));

	vec3 col = mix(dark_color.rgb, color.rgb, ring);
	float alpha = max(ring * color.a, max(wash * dark_color.a, crack * dark_color.a * 0.85));
	col = mix(col, dark_color.rgb * 0.6, crack * (1.0 - ring));
	float line = ink_edge(ring, 0.1, 0.26) * color.a;
	col = mix(col, INK, line * 0.85);
	alpha = max(alpha, line * 0.6);
	ALBEDO = col;
	ALPHA = clamp(alpha * holes * fade, 0.0, 0.92);
}
