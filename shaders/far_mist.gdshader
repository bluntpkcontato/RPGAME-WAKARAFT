shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Névoa baixa em lâmina: some na borda, perto do que ela toca e em volta do herói.
global uniform vec3 occlusion_focus;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 tone : source_color = vec4(0.62, 0.80, 0.76, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.5;
uniform float night : hint_range(0.0, 1.0) = 0.0;
varying vec3 at;

float h21(vec2 p) {
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 16u;
	return float(n >> 8u) / 16777215.0;
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = vn(at.xz * 0.16 + vec2(TIME * 0.05, TIME * 0.03)) * 0.6 + vn(at.xz * 0.41 - vec2(TIME * 0.07, 0.0)) * 0.4;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_tex, SCREEN_UV, 0.0).r, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	vec2 c = abs(UV - 0.5) * 2.0;
	float rim = 1.0 - smoothstep(0.55, 1.0, max(length(c), max(c.x, c.y)));
	float hero = smoothstep(1.5, 5.0, distance(at.xz, occlusion_focus.xz));
	ALBEDO = tone.rgb * mix(1.0, 0.16, night);
	ALPHA = clamp(smoothstep(0.25, 0.75, n) * strength * rim * smoothstep(0.0, 1.6, gap) * mix(0.35, 1.0, hero), 0.0, 1.0);
}
