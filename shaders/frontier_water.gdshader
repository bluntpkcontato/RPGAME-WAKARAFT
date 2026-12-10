shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

// Stylized reflective RPG water with:
//  - 3D animated wave surface
//  - Smooth value-noise / domain-warped organic flow streaks (zero polka-dot grid!)
//  - Screen-space riverbed refraction + Beer-Lambert turquoise-to-deep-blue depth
//  - Screen-space reflection of trees, bridges, lanterns & sky
//  - Crisp animated shoreline foam + subtle player water ripples
global uniform vec3 occlusion_focus;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform vec2 water_center;
uniform vec2 water_radii = vec2(4.72, 0.0);
uniform vec4 deep_color : source_color = vec4(0.035, 0.23, 0.36, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.12, 0.56, 0.54, 1.0);
uniform vec4 sky_reflect_color : source_color = vec4(0.56, 0.84, 0.98, 1.0);
uniform vec4 ripple_color : source_color = vec4(0.86, 0.98, 0.98, 1.0);
uniform vec4 foam_color : source_color = vec4(0.94, 0.98, 0.95, 1.0);
uniform float current : hint_range(0.0, 2.5) = 0.82;
uniform float wave_height : hint_range(0.0, 0.08) = 0.030;
uniform float reflect_strength : hint_range(0.0, 1.0) = 0.58;

varying vec2 world_xz;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + vec2(3.1, 1.7);
		a *= 0.48;
	}
	return v;
}

float wave_field(vec2 p, float t) {
	vec2 flow_a = vec2(p.x * 0.55, p.y * 0.36 - t * 0.65);
	vec2 flow_b = vec2(p.x * 0.92 + 1.4, p.y * 0.62 - t * 0.42);
	return (fbm(flow_a) * 0.62 + fbm(flow_b) * 0.38) * 2.0 - 1.0;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = wp.xz;
	vec2 rel = wp.xz - water_center;
	bool pond = water_radii.y > 0.0;
	float dist_c = pond ? length(rel / water_radii) * water_radii.x : abs(rel.x + sin(rel.y * 0.29) * 0.16);
	float bank_mask = smoothstep(0.05, 1.15, water_radii.x - dist_c);
	float w = sin(rel.y * 1.1 - TIME * current * 1.5 + sin(rel.x * 0.8) * 0.7);
	VERTEX.y += w * wave_height * bank_mask;
}

void fragment() {
	vec2 position = world_xz - water_center;
	bool pond = water_radii.y > 0.0;
	float distance_from_center = abs(position.x + sin(position.y * 0.29) * 0.16);
	if (pond) {
		distance_from_center = length(position / water_radii) * water_radii.x;
	}
	float bank = water_radii.x - distance_from_center;
	bank += (sin(position.y * 1.74 + position.x) + sin(position.y * 3.05)) * 0.065;
	if (bank < 0.0) {
		discard;
	}

	float t = TIME * max(current, 0.30);
	// Domain-warped organic flow normals (no regular dot grid!).
	float eps = 0.12;
	float h0 = wave_field(position, t);
	float hx = wave_field(position + vec2(eps, 0.0), t);
	float hz = wave_field(position + vec2(0.0, eps), t);

	// Subtle interactive water ripples near the player.
	vec2 to_player = world_xz - occlusion_focus.xz;
	float pdist = length(to_player);
	float pmask = (1.0 - smoothstep(0.4, 3.0, pdist)) * (1.0 - smoothstep(0.25, 1.6, abs(occlusion_focus.y)));
	float pring = sin(pdist * 8.5 - TIME * 4.8) * pmask * 0.35;
	vec2 pgrad = normalize(to_player + vec2(0.0001)) * cos(pdist * 8.5 - TIME * 4.8) * pmask * 0.14;

	float dx = (h0 - hx) * 1.55 - pgrad.x;
	float dz = (h0 - hz) * 1.55 - pgrad.y;
	vec3 world_n = normalize(vec3(dx, 1.0, dz));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Depth gradient (0 = deep center, 1 = shallow translucent edge).
	float shallow = 1.0 - smoothstep(0.08, 2.25, bank + h0 * 0.22);

	// Screen-space refracted riverbed.
	vec2 refract_uv = clamp(SCREEN_UV + vec2(dx, dz) * 0.014, vec2(0.005), vec2(0.995));
	vec3 refracted = texture(screen_tex, refract_uv).rgb;

	vec3 water_tint = mix(deep_color.rgb * (0.90 + h0 * 0.14), shallow_color.rgb, shallow);
	vec3 body = mix(water_tint, refracted * mix(vec3(0.45, 0.80, 0.86), vec3(0.80, 0.95, 0.92), shallow), 0.18 + shallow * 0.44);

	// Organic elongated flow streaks & subtle caustics along the current.
	float streak_noise = fbm(vec2(position.x * 1.65 + h0 * 0.45, position.y * 0.34 - t * 0.95));
	float flow_streaks = smoothstep(0.64, 0.86, streak_noise) * (0.38 + shallow * 0.42);
	float fine_glint = smoothstep(0.78, 0.94, fbm(vec2(position.x * 2.9 - t * 0.35, position.y * 1.35 - t * 1.25)));
	body = mix(body, ripple_color.rgb, flow_streaks * 0.26 + fine_glint * 0.36 + max(pring, 0.0) * 0.18);

	// Screen-space reflection of trees, bridges, lanterns & sky!
	vec2 refl_uv = clamp(vec2(
		SCREEN_UV.x + dx * 0.036,
		SCREEN_UV.y - (0.09 + (1.0 - shallow) * 0.08) - dz * 0.026
	), vec2(0.005), vec2(0.995));
	vec3 scene_refl = texture(screen_tex, refl_uv).rgb;
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = clamp(pow(1.0 - ndotv, 2.0) * 0.82 + 0.20, 0.0, 0.86);
	vec3 sky_grad = mix(sky_reflect_color.rgb * 0.88, sky_reflect_color.rgb * 1.22, clamp(world_n.x * 0.5 + world_n.z * 0.35 + 0.55, 0.0, 1.0));
	vec3 combined_refl = mix(scene_refl * 1.18, sky_grad, 0.36);
	body = mix(body, combined_refl, fresnel * reflect_strength * (1.0 - shallow * 0.40));

	// Organic wavy shoreline foam.
	float foam_noise = fbm(vec2(position.x * 2.2, position.y * 1.4 - t * 0.75));
	float shore_band = (1.0 - smoothstep(0.02, 0.32, bank - foam_noise * 0.18));
	float edge_line = (1.0 - smoothstep(0.02, 0.12, abs(bank - (0.22 + foam_noise * 0.12)))) * smoothstep(0.35, 0.75, foam_noise);
	float foam = clamp(max(shore_band * 0.85, edge_line * 0.70) + max(pring, 0.0) * 0.22, 0.0, 1.0);
	body = mix(body, foam_color.rgb, foam * 0.78);

	ALBEDO = body;
	ROUGHNESS = mix(0.05, 0.28, foam * 0.8 + shallow * 0.10);
	METALLIC = 0.14;
	SPECULAR = 0.92;
	EMISSION = ripple_color.rgb * (fine_glint * 0.22 + flow_streaks * 0.08) + sky_reflect_color.rgb * (fresnel * 0.07) + foam_color.rgb * (foam * 0.05);
}
