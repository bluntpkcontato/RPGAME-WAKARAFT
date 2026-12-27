shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

// Energy ribbon for weapon arcs, projectile trails and dashes (vfx_ribbon.gd).
// UV.x runs from the tail (0) to the head (1); UV.y across the band.
// COLOR.a carries the per-point life fade written by the mesh builder.
// The band is eroded by fractal noise: a ragged edge, fibrous streaks and a
// dissolve that eats the tail first and glows along its frontier.
uniform vec4 core_color : source_color = vec4(1.0, 0.97, 0.88, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.72, 0.32, 1.0);
uniform float dissolve : hint_range(0.0, 1.5) = 0.0;
uniform float tail_fade = 0.55;      // how much sooner the tail dissolves
uniform float core_bias = 0.0;       // -1..1 moves the bright core across the band
uniform float raggedness = 0.45;     // edge noise amplitude
uniform float streaks = 0.55;        // fibrous lines along the band
uniform float noise_scale = 5.0;
uniform float flow = 2.5;            // noise scroll speed along the band
uniform float seed = 0.0;
uniform float opacity = 1.0;
uniform float pixel_grid = 0.0;      // >0 snaps the noise to this many cells across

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

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.3 + 11.0) * 0.3 + vnoise(p * 5.1 + 23.0) * 0.15;
}

void fragment() {
	vec2 uv = UV;
	if (pixel_grid > 0.0) {
		uv = floor(uv * vec2(pixel_grid * 4.0, pixel_grid)) / vec2(pixel_grid * 4.0, pixel_grid);
	}
	float across = abs((uv.y * 2.0 - 1.0) - core_bias * 0.6);
	vec2 np = vec2(uv.x * noise_scale - TIME * flow + seed * 7.13, uv.y * 2.2 + seed);
	float n = fbm(np);

	// Ragged body; the head end is sharper, the tail frays.
	float fray = mix(1.6, 0.6, uv.x);
	float body = 1.0 - smoothstep(0.42, 1.0, across + (n - 0.5) * raggedness * fray);
	float line = ink_edge(body, 0.08, 0.34);
	float core = 1.0 - smoothstep(0.0, 0.5, across + (n - 0.5) * 0.25);
	float fiber = vnoise(vec2(uv.x * noise_scale * 6.0 - TIME * flow * 2.0, uv.y * 9.0 + seed * 3.0));
	body *= mix(1.0, 0.55 + fiber * 0.9, streaks);

	// Dissolve: tail first, ragged frontier, embers on the frontier.
	float d = dissolve + (1.0 - uv.x) * tail_fade * dissolve;
	float keep = smoothstep(d - 0.06, d + 0.06, n * 0.85 + 0.15 * uv.x);
	float frontier = (1.0 - smoothstep(0.0, 0.14, abs(n * 0.85 + 0.15 * uv.x - d))) * step(0.02, dissolve);

	vec3 col = mix(edge_color.rgb, core_color.rgb, core);
	col = mix(col, edge_color.rgb * 1.35, frontier * 0.7);
	ALBEDO = col;
	ALPHA = clamp(body * keep * COLOR.a * opacity + frontier * 0.35 * COLOR.a * keep, 0.0, 1.0) * edge_color.a;
	ALBEDO = mix(ALBEDO, INK, line * 0.9);
	ALPHA = max(ALPHA, line * 0.78 * keep * COLOR.a * opacity * edge_color.a);
}
