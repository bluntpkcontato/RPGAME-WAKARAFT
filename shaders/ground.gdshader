shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Low-poly meadow: soft patches of light and dark grass, clover spots and a
// darker rim toward the forest edge. Colors are Inspector-tunable.
uniform vec4 grass_light : source_color = vec4(0.27, 0.40, 0.18, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.13, 0.24, 0.16, 1.0);
uniform vec4 grass_dry : source_color = vec4(0.36, 0.38, 0.21, 1.0);
uniform vec4 forest_floor : source_color = vec4(0.105, 0.18, 0.13, 1.0);
uniform vec4 riverbank : source_color = vec4(0.38, 0.37, 0.23, 1.0);
uniform vec4 shale : source_color = vec4(0.33, 0.32, 0.36, 1.0);
uniform float patch_scale = 0.16;
uniform float clearing_radius = 13.0;
// Slow cloud shadows drifting over the land (0 = off).
uniform float cloud_shadow : hint_range(0.0, 0.5) = 0.16;
uniform vec2 cloud_wind = vec2(1.1, 0.45);
uniform vec2 pond_center = vec2(105.0, 52.0);

varying vec3 world_pos;
varying vec3 world_normal;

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
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	float n = noise(p * patch_scale) * 0.6 + noise(p * patch_scale * 2.7) * 0.3 + noise(p * 1.7) * 0.1;
	// Soft painterly transitions, with fine moss/earth variation underneath.
	vec3 col = mix(grass_dark.rgb, grass_light.rgb, n);
	float dry = smoothstep(0.62, 0.8, noise(p * 0.09 + 17.0));
	col = mix(col, grass_dry.rgb, dry * 0.55);
	float edge = smoothstep(clearing_radius - 3.0, clearing_radius + 3.0, max(abs(p.x), abs(p.y)));
	col = mix(col, mix(forest_floor.rgb, grass_dark.rgb, n), edge * 0.72);
	float moss = noise(p * 2.4) * 0.65 + noise(p * 6.2) * 0.35;
	float earth = smoothstep(0.56, 0.76, noise(p * 0.42 + 9.3));
	col = mix(col, vec3(0.115, 0.105, 0.057), earth * edge * 0.34);
	col *= mix(0.82, 1.15, moss);
	float damp_bank = 1.0 - smoothstep(4.0, 10.0 + n * 2.0, abs(p.x + 45.0));
	col = mix(col, riverbank.rgb * mix(0.72, 1.09, n), damp_bank);
	float orchard = 1.0 - smoothstep(0.38, 1.1, length((p - vec2(-105.0, 4.0)) / vec2(47.0, 38.0)) + n * 0.13);
	float meadow = 1.0 - smoothstep(0.35, 1.05, length((p - vec2(42.0, 104.0)) / vec2(66.0, 44.0)) + n * 0.12);
	col = mix(col, grass_dry.rgb * mix(0.67, 1.02, n), max(meadow * 0.72, orchard * 0.62));
	float highland = 1.0 - smoothstep(0.42, 1.12, length((p - vec2(106.0, -95.0)) / vec2(50.0, 47.0)) + n * 0.14);
	col = mix(col, mix(grass_dark.rgb, shale.rgb, 0.42 + n * 0.34), highland);
	float ridge = 1.0 - smoothstep(0.64, 1.12, length((p - vec2(37.0, -35.0)) / vec2(23.0, 24.0)) + n * 0.12);
	float cave = 1.0 - smoothstep(0.76, 1.17, length((p - vec2(39.0, -36.0)) / vec2(12.0, 16.0)));
	col = mix(col, shale.rgb * mix(0.61, 1.05, n) * mix(1.0, 0.67, cave), ridge);
	vec2 leaf_cell = floor(p * 2.7);
	vec2 leaf_local = fract(p * 2.7) - 0.5;
	float leaf_seed = hash(leaf_cell + 8.1);
	leaf_local -= vec2(hash(leaf_cell + 3.2), hash(leaf_cell + 21.4)) * 0.42 - 0.21;
	leaf_local.x += leaf_local.y * (leaf_seed * 1.45 - 0.70);
	float leaf = (1.0 - smoothstep(0.12, 0.24, length(leaf_local * vec2(1.42, 2.35)))) * step(0.93, leaf_seed) * (1.0 - ridge);
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float hill_shade = smoothstep(0.035, 0.16, slope);
	float cliff = smoothstep(0.10, 0.26, slope + (n - 0.5) * 0.06);
	col = mix(col, grass_dry.rgb * 1.17, leaf * 0.31 * (1.0 - cliff));
	// Sunlit hillside warmth vs cool shadow slope (makes hills pop cleanly in isometric view).
	float aspect = dot(world_normal.xz, normalize(vec2(0.65, 0.55)));
	col *= mix(0.84, 1.18, smoothstep(-0.45, 0.45, aspect) * hill_shade + (1.0 - hill_shade) * 0.45);
	// Wet, darker sand ring around the pond.
	float pond_d = length((p - pond_center) / vec2(7.48, 6.95)) * 7.2;
	float pond_bank = 1.0 - smoothstep(7.0, 10.5 + n * 1.6, pond_d);
	col = mix(col, riverbank.rgb * mix(0.62, 0.95, n), pond_bank * 0.85);
	// Exposed cliff rock & mountain strata on steep slopes and climbing faces.
	float strata = noise(vec2(world_pos.y * 2.6 + n * 1.5, p.x * 0.14 + p.y * 0.14));
	vec3 cliff_col = mix(vec3(0.23, 0.22, 0.25), vec3(0.42, 0.39, 0.35), strata) * mix(0.84, 1.14, moss);
	col = mix(col, cliff_col, cliff * 0.94);
	// High altitude granite crags and deep slate mountain crests framing the horizon.
	float alpine = smoothstep(4.5, 13.0, world_pos.y + n * 2.2);
	vec3 granite = mix(vec3(0.22, 0.24, 0.29), vec3(0.36, 0.38, 0.41), n) * mix(0.86, 1.12, strata);
	col = mix(col, granite, alpine * 0.72);
	float ridge_shadow = smoothstep(9.0, 21.0, world_pos.y + n * 2.5) * smoothstep(0.10, 0.45, slope);
	col = mix(col, vec3(0.18, 0.20, 0.25), ridge_shadow * 0.42);
	// Tiny wildflower specks scattered in gentle grassy valleys.
	vec2 bloom_cell = floor(p * 3.3);
	float bloom_seed = hash(bloom_cell + 41.7);
	vec2 bloom_local = fract(p * 3.3) - 0.5 - (vec2(hash(bloom_cell + 5.1), hash(bloom_cell + 9.7)) - 0.5) * 0.5;
	float bloom = (1.0 - smoothstep(0.06, 0.13, length(bloom_local))) * step(0.972, bloom_seed) * (1.0 - ridge) * (1.0 - damp_bank) * (1.0 - highland) * (1.0 - cliff);
	vec3 bloom_col = hash(bloom_cell + 2.3) > 0.5 ? vec3(0.96, 0.86, 0.42) : (hash(bloom_cell + 7.9) > 0.5 ? vec3(0.95, 0.94, 0.88) : vec3(0.74, 0.58, 0.9));
	col = mix(col, bloom_col, bloom * 0.8);
	// Cloud shadows.
	vec2 cp = p * 0.011 + TIME * cloud_wind * 0.0035;
	float cloud = noise(cp) * 0.65 + noise(cp * 2.3 + 4.0) * 0.35;
	cloud = smoothstep(0.52, 0.74, cloud);
	col *= 1.0 - cloud * cloud_shadow;
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
