shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Low-poly meadow: soft patches of light and dark grass, clover spots and a
// darker rim toward the forest edge. Colors are Inspector-tunable.
uniform vec4 grass_light : source_color = vec4(0.31, 0.44, 0.20, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.18, 0.29, 0.14, 1.0);
uniform vec4 grass_dry : source_color = vec4(0.44, 0.42, 0.22, 1.0);
uniform vec4 forest_floor : source_color = vec4(0.12, 0.18, 0.11, 1.0);
uniform float patch_scale = 0.16;
uniform float clearing_radius = 13.0;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float n = noise(p * patch_scale) * 0.6 + noise(p * patch_scale * 2.7) * 0.3 + noise(p * 1.7) * 0.1;
	// Posterize a little for the flat-shaded look.
	n = floor(n * 6.0) / 6.0;
	vec3 col = mix(grass_dark.rgb, grass_light.rgb, n);
	float dry = smoothstep(0.62, 0.8, noise(p * 0.09 + 17.0));
	col = mix(col, grass_dry.rgb, dry * 0.55);
	float edge = smoothstep(clearing_radius - 3.0, clearing_radius + 3.0, max(abs(p.x), abs(p.y)));
	col = mix(col, forest_floor.rgb, edge);
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
