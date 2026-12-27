shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// One shader for the pooled particle layers (vfx_pool.gd). Each instance gets
// its colour in COLOR (alpha = life fade) and INSTANCE_CUSTOM =
// (seed, age 0..1, extra, unused). The quad is turned to the camera on the CPU.
// mode 0 spark: tapered streak along its length (UV.y), hot core.
// mode 3 ember: small glow that flickers.
uniform int mode = 0;

varying vec4 custom;

void vertex() {
	custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv * 2.0 - 1.0;
	float s = custom.x * 31.7;
	float age = custom.y;
	float alpha = 0.0;
	vec3 col = COLOR.rgb;

	if (mode == 0) {
		// Spark: thin, pointed at the front (uv.y = 0), fading tail.
		float len = uv.y;
		float w = mix(0.95, 0.12, len) * (1.0 - smoothstep(0.85, 1.0, len));
		float across = abs(p.x) / max(w, 0.05);
		alpha = (1.0 - smoothstep(0.55, 1.0, across)) * smoothstep(0.0, 0.08, len);
		col = mix(col, vec3(1.0), (1.0 - smoothstep(0.0, 0.5, across)) * (1.0 - len) * 0.65);
	} else {
		// Ember: bright point with a soft halo that flickers.
		float d = length(p);
		float flick = 0.75 + 0.25 * sin(TIME * 23.0 + s * 5.0);
		alpha = (1.0 - smoothstep(0.0, 0.35, d)) + (1.0 - smoothstep(0.2, 1.0, d)) * 0.35 * flick;
		col = mix(col, vec3(1.0), (1.0 - smoothstep(0.0, 0.25, d)) * 0.6);
	}
	ALBEDO = col;
	ALPHA = clamp(alpha * COLOR.a, 0.0, 1.0);
}
