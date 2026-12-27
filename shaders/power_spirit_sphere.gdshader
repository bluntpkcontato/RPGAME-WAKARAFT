shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;
// Esfera espiritual/elemental turbulenta (referência Hira): espirais fluidas correndo
// sobre a malha esculpida no Blender, núcleo profundo saturado, veios cristalinos
// cintilantes e borda Fresnel incandescente.

uniform vec4 core_color : source_color = vec4(0.10, 0.56, 1.0, 0.92);
uniform vec4 mid_color : source_color = vec4(0.32, 0.88, 1.0, 0.95);
uniform vec4 rim_color : source_color = vec4(0.92, 0.99, 1.0, 1.0);
uniform float glow : hint_range(0.5, 3.0) = 1.48;
uniform float swirl_speed : hint_range(-8.0, 8.0) = 2.6;
uniform float wobble : hint_range(0.0, 0.12) = 0.032;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mult : hint_range(0.0, 1.0) = 1.0;

varying vec3 local_pos;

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

float fbm(vec2 p) {
	float v = 0.0;
	v += noise(p) * 0.55;
	v += noise(p * 2.1 + vec2(4.2, -2.7)) * 0.30;
	v += noise(p * 4.3 + vec2(-3.1, 5.4)) * 0.15;
	return v;
}

void vertex() {
	local_pos = VERTEX;
	float wave = sin(VERTEX.y * 7.0 - TIME * swirl_speed * 2.2 + VERTEX.x * 5.0)
			* cos(VERTEX.z * 6.0 + TIME * swirl_speed * 1.5);
	VERTEX += NORMAL * (wave * wobble);
}

uniform bool power_ink = false;

void fragment() {
	vec3 ink_normal = normalize(NORMAL);
	vec3 n = normalize(NORMAL);
	vec3 flat_n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	vec3 blend_n = normalize(mix(n, flat_n, 0.38));

	float ndv = clamp(abs(dot(blend_n, VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 1.75);
	float inner_core = pow(ndv, 1.35);

	// Fluxo turbulento duplo em espiral (efeito água/gelo/energia viva)
	float ang = atan(local_pos.z, local_pos.x) / TAU + 0.5;
	vec2 uv_a = vec2(ang * 5.0 + TIME * swirl_speed * 0.22, local_pos.y * 2.4 - TIME * swirl_speed * 0.38);
	vec2 uv_b = vec2(ang * 9.0 - TIME * swirl_speed * 0.35, local_pos.y * 4.0 + TIME * swirl_speed * 0.25);
	float turb = fbm(uv_a) * 0.62 + fbm(uv_b) * 0.38;
	float foam = smoothstep(0.56, 0.86, turb);

	// Brilho especular cristalino nas cristas
	float spec = pow(max(dot(blend_n, normalize(vec3(0.35, 0.8, 0.45))), 0.0), 10.0);

	// Dissolução suave com borda incandescente
	float edge = 0.0;
	if (dissolve > 0.001) {
		float d_mask = turb * 0.65 + (local_pos.y * 0.25 + 0.5) * 0.35;
		float cut = dissolve * 1.15;
		if (d_mask < cut - 0.14) {
			discard;
		}
		edge = smoothstep(cut + 0.12, cut - 0.12, d_mask);
	}

	vec3 col = mix(core_color.rgb, mid_color.rgb, clamp(turb * 0.95 + (1.0 - inner_core) * 0.45, 0.0, 1.0));
	col = mix(col, rim_color.rgb, clamp(rim * 0.92 + foam * 0.48 + spec * 0.55, 0.0, 1.0));
	col = mix(col, rim_color.rgb * 1.65, edge);

	float pulse = 0.92 + 0.08 * sin(TIME * 9.0 + local_pos.y * 4.0);
	ALBEDO = col * glow * pulse;
	ALPHA = clamp((0.66 + inner_core * 0.26 + rim * 0.32 + foam * 0.16 + edge * 0.35) * alpha_mult, 0.0, 0.98);
	if (power_ink) {
		float facing = dot(ink_normal, VIEW);
		float d = facing * facing;
		float px = clamp(fwidth(d), 0.0001, 0.055);
		float ink = 0.83 * (1.0 - smoothstep(0.7 * px, 2.0 * px, d));
		vec3 radial = VERTEX - NODE_POSITION_VIEW;
		float depth = dot(radial, VIEW);
		ink *= 1.0 - smoothstep(0.065, 0.28, depth * depth / max(dot(radial, radial), 0.0001));
		ALBEDO = mix(ALBEDO, vec3(0.005, 0.014, 0.04), ink);
	}
}
