shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 cloth : source_color = vec4(0.46, 0.19, 0.13, 1.0);
uniform vec4 thread : source_color = vec4(0.76, 0.53, 0.27, 1.0);

void vertex() {
	VERTEX.y += UV.y * (sin(TIME * 1.4 + UV.x * 5.3 - UV.y * 2.1) * 0.11
		+ sin(TIME * 0.7 - UV.x * 4.0) * 0.045);
}

void fragment() {
	vec2 p = UV;
	float edge = abs(p.x - 0.5);
	float hem = 0.94 + edge * 0.09 - 0.14 * (1.0 - smoothstep(0.0, 0.27, edge));
	if (p.y > hem) {
		discard;
	}
	float trim = max(smoothstep(0.43, 0.45, edge), max(1.0 - smoothstep(0.035, 0.050, p.y), smoothstep(0.012, 0.017, p.y - hem + 0.039)));
	vec2 rune = (p - vec2(0.5, 0.43)) * vec2(1.0, 1.55);
	float shape = abs(rune.x) + abs(rune.y);
	float glyph = 1.0 - smoothstep(0.010, 0.025, abs(shape - 0.185));
	glyph = max(glyph, (1.0 - smoothstep(0.013, 0.023, abs(rune.x))) * (1.0 - smoothstep(0.235, 0.258, abs(rune.y))));
	float weave = 0.94 + 0.06 * sin(p.x * 460.0) * sin(p.y * 650.0);
	ALBEDO = mix(cloth.rgb, thread.rgb, max(trim * 0.72, glyph)) * (0.74 + 0.26 * weave);
	ROUGHNESS = 0.94;
}
