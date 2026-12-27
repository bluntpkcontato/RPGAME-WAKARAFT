shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Diegetic warning of a heavy blow from above (the troll's crushing fist):
// no painted outline, no neon fill. The shadow of what is coming down closes
// over the exact area it will hit, deepening as it nears; hairline cracks open
// from the centre and glow with the rift's charge in the last instant.
// After the blow (scar > 0) it becomes the scar: sharp cracks and a crushed,
// darker centre that fade away.
//
// The plane is 2.8 x radius across (room for the wide early shadow):
// uv distance 1.0 = the real hit radius.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float scar : hint_range(0.0, 1.0) = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform vec4 shadow_color : source_color = vec4(0.09, 0.05, 0.05, 0.68);
uniform vec4 glow_color : source_color = vec4(0.72, 0.45, 1.0, 1.0);
uniform vec4 dust_color : source_color = vec4(0.78, 0.7, 0.58, 1.0);
uniform float seed = 0.0;
uniform float world_radius = 3.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * a;
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// Radial cracks: wobbling lines from the centre out to `reach` (0..1).
float cracks(vec2 p, float d, float reach, float width) {
	float ang = atan(p.y, p.x);
	float n = fbm(vec2(ang * 1.7 + seed, d * 3.0)) - 0.5;
	float lines = 9.0;
	float k = abs(fract(ang / 6.2831853 * lines + n * 0.55 + seed * 0.13) - 0.5);
	// Thinner far out; branches appear where the noise forks.
	float w = width * (1.2 - d * 0.6);
	float line = 1.0 - smoothstep(w * 0.4, w, k * (0.6 + d * 2.4));
	float branch_k = abs(fract(ang / 6.2831853 * lines * 2.0 + n * 1.3 + 0.37) - 0.5);
	float branch = (1.0 - smoothstep(w * 0.3, w * 0.8, branch_k * (0.6 + d * 2.4))) * smoothstep(0.35, 0.6, d) * step(0.55, vnoise(vec2(ang * 5.0, seed)));
	float len = 1.0 - smoothstep(reach - 0.06, reach, d + n * 0.08);
	return max(line, branch * 0.8) * len * smoothstep(0.04, 0.12, d);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.8;
	float d = length(p);
	vec2 wp = p * world_radius * 0.6 + seed;
	float n = fbm(wp);
	float n2 = vnoise(wp * 4.0 + 7.0);

	if (scar < 0.001) {
		// The shadow closes in: wide and faint, then exactly the hit area and dark.
		float t = progress;
		float r = mix(1.32, 1.0, smoothstep(0.0, 0.42, t));
		float edge = d + (n - 0.5) * 0.13 + (n2 - 0.5) * 0.04;
		float inside = 1.0 - smoothstep(r - 0.16 * (1.0 - t * 0.6), r, edge);
		// Darker towards the centre like a real cast shadow, and a slightly denser
		// band near the edge (where the ground is about to be pushed out).
		float core = mix(0.55, 1.0, 1.0 - smoothstep(0.0, r, d));
		float band = smoothstep(r - 0.22, r - 0.05, edge) * (1.0 - smoothstep(r - 0.05, r, edge));
		float dark = shadow_color.a * (0.3 + 0.7 * smoothstep(0.0, 0.85, t));
		// Contact band: the boundary reads as a darker lip once the shadow has settled.
		float lip = band * smoothstep(0.3, 0.6, t);
		float alpha = inside * dark * (core * 0.85 + band * 0.35 + lip * 0.3);
		vec3 col = shadow_color.rgb;
		// Hairline cracks open from the middle as the fist comes down, glowing
		// with the rift's charge at the very end.
		float reach = smoothstep(0.5, 0.95, t);
		float c = cracks(p, d, reach, 0.05) * inside;
		float glow = smoothstep(0.78, 1.0, t);
		col = mix(col, mix(shadow_color.rgb * 0.4, glow_color.rgb, glow * 0.85), c);
		alpha = max(alpha, c * (0.5 + 0.5 * glow));
		// Dust settling on the edge catches the light: the boundary, not a line.
		float grit = smoothstep(0.62, 0.82, n2) * band * smoothstep(0.2, 0.6, t);
		col = mix(col, dust_color.rgb, grit * 0.6);
		alpha = max(alpha, grit * 0.35);
		if (alpha < 0.004) {
			discard;
		}
		ALBEDO = col;
		ALPHA = clamp(alpha * fade, 0.0, 0.85);
	} else {
		// The scar: crushed centre, sharp cracks to the very edge, a ring of
		// pushed-out earth; fades with `fade`.
		float edge = d + (n - 0.5) * 0.12;
		float inside = 1.0 - smoothstep(0.92, 1.02, edge);
		float crushed = (1.0 - smoothstep(0.0, 0.45, d + (n - 0.5) * 0.2)) * 0.55;
		float rim = smoothstep(0.82, 0.95, edge) * (1.0 - smoothstep(0.95, 1.06, edge)) * smoothstep(0.35, 0.65, n2);
		float c = cracks(p, d, 1.0, 0.065) * inside;
		float ember = c * (1.0 - smoothstep(0.0, 0.5, scar)) ;
		vec3 col = mix(shadow_color.rgb, dust_color.rgb * 0.55, rim);
		float alpha = max(crushed * shadow_color.a, rim * 0.45);
		col = mix(col, mix(shadow_color.rgb * 0.3, glow_color.rgb, ember), c);
		alpha = max(alpha, c * 0.85);
		if (alpha < 0.004) {
			discard;
		}
		ALBEDO = col;
		ALPHA = clamp(alpha * fade, 0.0, 0.9);
	}
}
