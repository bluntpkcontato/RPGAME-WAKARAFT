shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Stylized painterly meadow & frontier terrain: multi-octave brushed grass grain,
// damp riverbanks, mossy forest floor, stratified cliff rock, subtle micro-normal
// relief so low-angle sun and firelight graze across the earth, and cloud shadows.
uniform vec4 grass_light : source_color = vec4(0.25, 0.38, 0.16, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.11, 0.21, 0.14, 1.0);
uniform vec4 grass_dry : source_color = vec4(0.35, 0.36, 0.19, 1.0);
uniform vec4 forest_floor : source_color = vec4(0.09, 0.15, 0.11, 1.0);
uniform vec4 riverbank : source_color = vec4(0.31, 0.28, 0.19, 1.0);
uniform vec4 shale : source_color = vec4(0.29, 0.29, 0.33, 1.0);
uniform float patch_scale = 0.16;
uniform float clearing_radius = 13.0;
// Slow cloud shadows drifting over the land (0 = off).
uniform float cloud_shadow : hint_range(0.0, 0.5) = 0.20;
uniform vec2 cloud_wind = vec2(1.1, 0.45);
uniform vec2 pond_center = vec2(105.0, 52.0);
uniform vec2 hearth_center = vec2(-2.85, -0.65);

#include "res://shaders/swamp_zone.gdshaderinc"
#include "res://shaders/trail_zone.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_normal;

// Sem sin(): longe do centro do mapa o sin() de números grandes perdia precisão
// e as manchas viravam quadrados de borda dura.
#include "res://shaders/painted_stone.gdshaderinc"
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.54;
	for (int i = 0; i < 3; i++) {
		v += a * noise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.07 + vec2(4.3, 1.9);
		a *= 0.48;
	}
	return v;
}

// Painterly micro-height field: brushed grass tufts + pebble grit.
float ground_relief(vec2 p) {
	vec2 warp = vec2(noise(p * 0.55), noise(p * 0.55 + vec2(11.3, 7.1))) * 0.65;
	float tufts = noise((p + warp) * vec2(2.8, 5.2));
	float grit = noise(p * 11.5);
	return tufts * 0.68 + grit * 0.32;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	// Domain-warped organic biome patches (breaks flat procedural look).
	vec2 warp = vec2(noise(p * 0.14 + 3.1), noise(p * 0.14 + 19.7)) * 2.2;
	float n = fbm3((p + warp * 0.45) * patch_scale);
	float brush = noise((p + warp * 0.3) * vec2(1.9, 3.6)) * 0.6 + noise(p * 7.8) * 0.4;

	// Painterly grass base with fine directional brushstroke variation.
	vec3 col = mix(grass_dark.rgb, grass_light.rgb, smoothstep(0.18, 0.82, n));
	col *= mix(0.86, 1.13, brush);

	float dry = smoothstep(0.58, 0.80, noise((p + warp * 0.35) * 0.09 + 17.0));
	col = mix(col, grass_dry.rgb * mix(0.88, 1.10, brush), dry * 0.55);

	// Colinas do Bule: relva aparada em faixas que giram em volta de dois redemoinhos.
	vec2 hill_p = p - vec2(110.0, 205.0);
	float hills = 1.0 - smoothstep(29.0, 38.0, length(hill_p) + n * 5.0);
	float edge = smoothstep(clearing_radius - 3.5, clearing_radius + 4.0, max(abs(p.x), abs(p.y)));
	col = mix(col, mix(forest_floor.rgb, grass_dark.rgb, n * 0.85) * mix(0.84, 1.12, brush), edge * 0.78);

	float moss = noise(p * 2.6) * 0.62 + noise(p * 6.8) * 0.38;
	float earth = smoothstep(0.54, 0.75, noise(p * 0.42 + 9.3));
	col = mix(col, vec3(0.12, 0.095, 0.055), earth * edge * 0.44);
	col *= mix(0.84, 1.14, moss);
	// Vila do Ermo e castelo: gramado cuidado, sem as manchas de terra da mata.
	vec2 town_q = max(abs(p - vec2(-202.0, -3.0)) - vec2(33.0, 42.0), vec2(0.0));
	vec2 keep_q = max(abs(p - vec2(-196.0, -65.0)) - vec2(20.0, 20.0), vec2(0.0));
	float town = 1.0 - smoothstep(0.0, 8.0, min(length(town_q), length(keep_q)) + (n - 0.5) * 6.0);
	vec3 turf = mix(vec3(0.050, 0.150, 0.030), vec3(0.135, 0.270, 0.050), n * 0.55 + brush * 0.45);
	col = mix(col, turf * mix(0.92, 1.08, moss), town * 0.94);
	if (hills > 0.0) {
		vec2 s1 = p - vec2(97.0, 199.0);
		vec2 s2 = p - vec2(125.0, 193.0);
		float pull = smoothstep(-6.0, 6.0, length(s1) - length(s2));
		float turn1 = length(s1) * 1.55 - atan(s1.y, s1.x) + n * 1.2;
		float turn2 = length(s2) * 1.55 + atan(s2.y, s2.x) + n * 1.2;
		float mow = mix(sin(turn1), sin(turn2), pull);
		vec3 lawn = mix(vec3(0.075, 0.27, 0.055), vec3(0.29, 0.50, 0.075), smoothstep(-0.55, 0.55, mow));
		col = mix(col, lawn * mix(0.88, 1.10, brush), hills);
	}

	// Damp sandy-silt riverbank & pond shore.
	float damp_bank = 1.0 - smoothstep(4.2, 10.2 + n * 2.4, abs(p.x + 45.0));
	col = mix(col, riverbank.rgb * mix(0.68, 1.12, n * 0.7 + brush * 0.3), damp_bank);

	float orchard = 1.0 - smoothstep(0.38, 1.1, length((p - vec2(-105.0, 4.0)) / vec2(47.0, 38.0)) + n * 0.13);
	float meadow = 1.0 - smoothstep(0.35, 1.05, length((p - vec2(42.0, 104.0)) / vec2(66.0, 44.0)) + n * 0.12);
	col = mix(col, grass_dry.rgb * mix(0.67, 1.04, n), max(meadow * 0.72, orchard * 0.62));

	float highland = 1.0 - smoothstep(0.42, 1.12, length((p - vec2(106.0, -95.0)) / vec2(50.0, 47.0)) + n * 0.14);
	col = mix(col, mix(grass_dark.rgb, shale.rgb, 0.42 + n * 0.34), highland);

	float ridge = 1.0 - smoothstep(0.64, 1.12, length((p - vec2(37.0, -35.0)) / vec2(23.0, 24.0)) + n * 0.12);
	col = mix(col, shale.rgb * mix(0.61, 1.05, n), ridge);

	// Fallen golden/russet leaves scattered naturally across the clearing & woods.
	vec2 pass_p = p - vec2(28.0, -206.0);
	float pass_d = length(pass_p / vec2(1.18, 1.0));
	float frost_edge = 1.0 - smoothstep(26.0, 46.0, pass_d + (n - 0.5) * 10.0);
	float frost_core = 1.0 - smoothstep(14.0, 30.0, pass_d + (n - 0.5) * 7.5);
	frost_core = max(frost_core, smoothstep(-196.0, -214.0, p.y) * (1.0 - smoothstep(20.0, 44.0, abs(pass_p.x) + (n - 0.5) * 8.0)));

	vec2 leaf_cell = floor(p * 2.7);
	vec2 leaf_local = fract(p * 2.7) - 0.5;
	float leaf_seed = hash(leaf_cell + 8.1);
	leaf_local -= vec2(hash(leaf_cell + 3.2), hash(leaf_cell + 21.4)) * 0.42 - 0.21;
	leaf_local.x += leaf_local.y * (leaf_seed * 1.45 - 0.70);
	float leaf_turn = leaf_seed * 97.0;
	leaf_local = mat2(vec2(cos(leaf_turn), sin(leaf_turn)), vec2(-sin(leaf_turn), cos(leaf_turn))) * leaf_local;
	float leaf_len = leaf_local.x / 0.25;
	float leaf_wide = 0.092 * (1.0 - leaf_len * leaf_len) * (1.15 - 0.45 * leaf_len);
	float leaf_shape = 1.0 - smoothstep(-0.012, 0.012, abs(leaf_local.y) - leaf_wide);
	float leaf_vein = 1.0 - smoothstep(0.004, 0.016, abs(leaf_local.y));
	leaf_shape = max(leaf_shape, leaf_vein * step(abs(leaf_local.x + 0.05), 0.27));      // cabinho
	float leaf = leaf_shape * step(0.92, leaf_seed) * (1.0 - ridge) * (1.0 - frost_edge);

	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	float hill_shade = smoothstep(0.035, 0.16, slope);
	float cliff = smoothstep(0.10, 0.26, slope + (n - 0.5) * 0.06);
	vec3 leaf_tint = leaf_seed > 0.96 ? vec3(0.46, 0.27, 0.13) : grass_dry.rgb * 1.15;
	leaf_tint *= mix(leaf_local.y > 0.0 ? 1.12 : 0.82, 0.55, leaf_vein * 0.8);
	col = mix(col, leaf_tint, leaf * 0.72 * (1.0 - cliff));

	// Sunlit hillside warmth vs cool shadow slope (makes hills pop cleanly in isometric view).
	float aspect = dot(world_normal.xz, normalize(vec2(0.65, 0.55)));
	col *= mix(0.84, 1.18, smoothstep(-0.45, 0.45, aspect) * hill_shade + (1.0 - hill_shade) * 0.45);

	// Wet, darker sand ring around the pond.
	float pond_d = length((p - pond_center) / vec2(7.48, 6.95)) * 7.2;
	float pond_bank = 1.0 - smoothstep(7.0, 10.5 + n * 1.6, pond_d);
	col = mix(col, riverbank.rgb * mix(0.58, 0.92, n), pond_bank * 0.88);

	// Packed dark ash & worn earth ring under the camp hearth.
	float hearth_d = length(p - hearth_center);
	float hearth_ring = 1.0 - smoothstep(0.9, 2.5 + n * 0.7, hearth_d);
	float hearth_core = 1.0 - smoothstep(0.35, 1.15, hearth_d);
	col = mix(col, vec3(0.17, 0.13, 0.09), hearth_ring * 0.72);
	col = mix(col, vec3(0.08, 0.07, 0.065), hearth_core * 0.85);

	// Exposed cliff rock & mountain strata on steep slopes and climbing faces.
	float strata = fbm3(vec2(world_pos.y * 2.4 + n * 1.5, p.x * 0.16 + p.y * 0.16));
	vec3 cliff_col = mix(vec3(0.20, 0.20, 0.24), vec3(0.40, 0.37, 0.34), strata) * mix(0.82, 1.15, moss);
	// Ravina do Bosque das Brumas: rocha escura e úmida, com musgo nas dobras.
	float gorge = 1.0 - smoothstep(34.0, 44.0, length(p - vec2(-165.0, -182.0)));
	vec3 mossy = mix(vec3(0.045, 0.062, 0.055), vec3(0.075, 0.150, 0.045), smoothstep(0.35, 0.65, moss * 0.5 + strata * 0.5));
	cliff_col = mix(cliff_col, mossy, gorge);
	col = mix(col, cliff_col, cliff * 0.95);

	// High altitude granite crags and deep slate mountain crests framing the horizon.
	float alpine = smoothstep(4.5, 13.0, world_pos.y + n * 2.2);
	vec3 granite = mix(vec3(0.20, 0.22, 0.28), vec3(0.35, 0.37, 0.41), n) * mix(0.84, 1.14, strata);
	col = mix(col, granite, alpine * 0.74);
	float ridge_shadow = smoothstep(9.0, 21.0, world_pos.y + n * 2.5) * smoothstep(0.10, 0.45, slope);
	col = mix(col, vec3(0.15, 0.17, 0.23), ridge_shadow * 0.46);

	// Tiny wildflower specks scattered in gentle grassy valleys.
	// Cada uma é uma florzinha pintada: cinco a sete pétalas, miolo, duas folhas e sombra.
	vec2 bloom_cell = floor(p * 1.55);
	float bloom_seed = hash(bloom_cell + 41.7);
	if (bloom_seed > 0.945) {
		float bloom_ok = (1.0 - ridge) * (1.0 - damp_bank) * (1.0 - highland) * (1.0 - cliff) * (1.0 - hearth_ring) * (1.0 - frost_edge);
		vec2 bl = fract(p * 1.55) - 0.5 - (vec2(hash(bloom_cell + 5.1), hash(bloom_cell + 9.7)) - 0.5) * 0.42;
		float turn = hash(bloom_cell + 13.3) * 6.283;
		float pick = hash(bloom_cell + 2.3);
		vec3 bloom_col = pick > 0.62 ? vec3(0.95, 0.74, 0.16) : (pick > 0.30 ? vec3(0.95, 0.94, 0.88) : vec3(0.60, 0.38, 0.86));
		vec3 eye_col = pick > 0.62 ? vec3(0.36, 0.16, 0.05) : vec3(0.98, 0.66, 0.12);
		float petals = pick > 0.62 ? 7.0 : (pick > 0.30 ? 9.0 : 5.0);
		float size = mix(0.13, 0.185, hash(bloom_cell + 27.1));
		float br = length(bl) / size;
		float ba = atan(bl.y, bl.x) + turn;
		float fold = abs(cos(ba * petals * 0.5));
		float petal = 1.0 - smoothstep(-0.06, 0.06, br - mix(0.52, 1.0, sqrt(fold)));
		vec2 lf = vec2(bl.x * cos(turn) - bl.y * sin(turn), bl.x * sin(turn) + bl.y * cos(turn)) / size;
		float leaves = 1.0 - smoothstep(0.85, 1.0, length(vec2((abs(lf.x) - 1.05) / 0.62, lf.y / 0.24)));
		float under = 1.0 - smoothstep(0.7, 1.35, length(bl / size - vec2(0.16, 0.20)));
		col = mix(col, col * 0.55, under * bloom_ok * 0.7);
		col = mix(col, vec3(0.16, 0.36, 0.08), leaves * bloom_ok);
		vec3 petal_col = bloom_col * mix(0.62, 1.05, smoothstep(0.15, 0.95, br)) * mix(0.72, 1.0, smoothstep(0.05, 0.55, fold));
		col = mix(col, petal_col, petal * bloom_ok);
		col = mix(col, eye_col * mix(1.15, 0.75, smoothstep(0.0, 0.3, br)), (1.0 - smoothstep(0.24, 0.32, br)) * bloom_ok);
	}

	// Passagem Gélida (norte): transição orgânica da mata fria para neve fofa e rocha gelada.
	if (frost_edge > 0.0) {
		float snow_n = fbm3(p * 0.12 + vec2(4.7, -9.2));
		float snow_fine = noise(p * 1.9) * 0.6 + noise(p * 5.2) * 0.4;
		float rip = sin(dot(p + warp * 1.6, vec2(1.1, 0.58)) * 1.35);
		// Borda fria: grama esfria e ganha manchas irregulares de geada.
		vec3 cold_grass = mix(vec3(0.14, 0.24, 0.26), vec3(0.24, 0.36, 0.40), snow_n);
		col = mix(col, cold_grass * mix(0.88, 1.12, brush), frost_edge * (1.0 - cliff) * 0.72);
		float patch_snow = smoothstep(0.42, 0.70, snow_n + frost_core * 0.62 - cliff * 0.55);
		float snow_cover = clamp(max(frost_core * 0.95, frost_edge * patch_snow), 0.0, 1.0) * (1.0 - cliff * 0.82);
		vec3 snow_col = mix(vec3(0.58, 0.71, 0.85), vec3(0.74, 0.84, 0.93), smoothstep(0.22, 0.74, snow_n));
		snow_col *= 1.0 + rip * 0.035 + (snow_fine - 0.5) * 0.05;
		snow_col = mix(snow_col, vec3(0.38, 0.57, 0.80), smoothstep(0.04, 0.24, slope) * 0.48);
		// Rocha gelada nos paredões atrás do portão.
		vec3 cold_rock = mix(vec3(0.16, 0.23, 0.35), vec3(0.34, 0.44, 0.57), strata) * mix(0.86, 1.12, snow_fine);
		col = mix(col, cold_rock, frost_edge * cliff * 0.9);
		// Cristais sutis piscando na neve perto do herói.
		vec2 scell = floor(p * 4.5);
		float sseed = hash(scell + 13.7);
		float spark = step(0.982, sseed) * (1.0 - smoothstep(0.06, 0.14, length(fract(p * 4.5) - 0.5)));
		spark *= smoothstep(0.55, 1.0, sin(TIME * 1.9 + sseed * 45.0));
		col = mix(col, snow_col + vec3(0.35, 0.45, 0.55) * spark, snow_cover);
	}

	// Leito do rio, do lago e do mar: areia clara, manchas de limo e seixos pintados.
	float bed = 1.0 - smoothstep(-0.40, -0.02, world_pos.y);
	// na beirada o relevo de 2 m é grosso: ali vale o contorno da lâmina d'água
	float pool = length((p - pond_center) / vec2(7.48, 6.95));
	bed = max(bed, 1.0 - smoothstep(0.95, 1.01, pool));
	if (p.y > -178.0 && p.y < 250.0) { bed = max(bed, (1.0 - smoothstep(4.45, 4.80, abs(p.x + 45.0 + sin(p.y * 0.29) * 0.16))) * (1.0 - smoothstep(0.1, 0.3, world_pos.y))); }
	if (bed > 0.0) {
		vec3 bed_col = mix(vec3(0.50, 0.44, 0.29), vec3(0.74, 0.67, 0.46), n * 0.7 + brush * 0.3);
		float slime = smoothstep(0.50, 0.62, noise(p * 0.55 + 41.0) * 0.7 + noise(p * 2.1) * 0.3);
		bed_col = mix(bed_col, mix(vec3(0.13, 0.30, 0.13), vec3(0.30, 0.48, 0.18), brush), slime * 0.85);
		vec2 cell = floor(p * 1.7);
		vec2 near_ = vec2(9.0);
		float pick = 0.0;
		for (int j = -1; j <= 1; j++) {
			for (int k = -1; k <= 1; k++) {
				vec2 c = cell + vec2(float(j), float(k));
				float d = length((p * 1.7 - c - vec2(hash(c + 3.7), hash(c + 17.9))) * vec2(1.0, 1.25)) + noise(p * 5.0) * 0.10;
				if (d < near_.x) { near_ = vec2(d, near_.x); pick = hash(c + 61.3); } else { near_.y = min(near_.y, d); }
			}
		}
		float pebble = (1.0 - smoothstep(0.30, 0.34, near_.x)) * step(0.48, pick);
		bed_col *= 1.0 - (1.0 - smoothstep(0.30, 0.44, near_.x)) * step(0.48, pick) * 0.35;   // sombra em volta
		bed_col = mix(bed_col, mix(vec3(0.33, 0.36, 0.33), vec3(0.62, 0.60, 0.50), pick) * mix(1.12, 0.78, near_.x * 3.0), pebble);
		col = mix(col, bed_col * vec3(0.80, 0.80, 0.76), bed);
	}

	// Brejo: turfa preta, lama molhada e musgo; limo claro na linha d'água.
	float bog = swamp_zone(p);
	float bog_wet = 0.0;
	if (bog > 0.0) {
		float patch_ = noise(p * 0.34 + 23.0) * 0.6 + noise(p * 1.3 + 7.0) * 0.4;
		vec3 peat = mix(vec3(0.030, 0.026, 0.016), vec3(0.088, 0.070, 0.040), n * 0.6 + brush * 0.4);
		vec3 lush = mix(vec3(0.036, 0.058, 0.018), vec3(0.092, 0.122, 0.034), brush);
		float mossy_ = smoothstep(0.42, 0.62, patch_ + (world_pos.y - 0.20) * 0.5);
		vec3 bog_col = mix(peat, lush, mossy_ * 0.9);
		float line_ = smoothstep(0.02, 0.07, world_pos.y) * (1.0 - smoothstep(0.09, 0.17, world_pos.y + (brush - 0.5) * 0.05));
		bog_col = mix(bog_col, vec3(0.120, 0.145, 0.040), line_ * 0.55);
		bog_wet = bog * (1.0 - smoothstep(0.06, 0.26, world_pos.y + mossy_ * 0.12));
		bog_col *= mix(1.0, 0.72, bog_wet);
		bog_col = mix(bog_col, peat * 0.55, 1.0 - smoothstep(-0.10, 0.03, world_pos.y + (noise(p * 1.9) - 0.5) * 0.08));
		col = mix(col, bog_col, smoothstep(0.0, 0.7, bog + (patch_ - 0.5) * 0.5) * (1.0 - cliff));
	}

	// Trilha de terra batida: miolo claro e pisado, dois sulcos, seixos meio enterrados e a
	// relva avançando em tufos pela beira. Pintada no próprio chão (ver trail_map.gd).
	float way = trail_edge(p);
	float road = 0.0;
	float road_dip = 0.0;
	float road_stone = 0.0;
	if (way < 1.0) {
		float wob = fbm3(p * 1.15);
		float tuft = noise(p * 6.5) * 0.6 + noise(p * 15.0) * 0.4;
		float rim_d = way + (wob - 0.5) * 0.55;
		road = (1.0 - smoothstep(-0.13, 0.05, rim_d + (tuft - 0.5) * 0.42)) * (1.0 - bed) * (1.0 - cliff * 0.6);
		float worn = fbm3(p * 0.55);
		float grit = noise(p * 9.5) * 0.6 + noise(p * 21.0) * 0.4;
		vec3 soil = mix(vec3(0.105, 0.066, 0.034), vec3(0.225, 0.146, 0.076), smoothstep(0.22, 0.60, worn));
		soil = mix(soil, vec3(0.330, 0.228, 0.126), smoothstep(0.50, 0.82, worn) * 0.8);
		soil *= mix(0.84, 1.14, grit);
		float inside = -way;
		float rut = exp(-pow((inside - 0.62) * 5.0, 2.0)) * smoothstep(0.25, 0.6, wob + 0.12);
		soil = mix(soil, soil * vec3(0.66, 0.62, 0.58), rut * 0.6);
		// beira úmida e escura, que mergulha na relva
		soil *= mix(0.60, 1.0, smoothstep(0.0, 0.42, inside + (wob - 0.5) * 0.3));
		vec2 sc = floor(p * 2.3);
		vec2 sl = fract(p * 2.3) - 0.5 - (vec2(hash(sc + 3.1), hash(sc + 9.7)) - 0.5) * 0.5;
		float sr = 0.085 + 0.095 * hash(sc + 1.7);
		vec2 chip = painted_stone(sl / sr, hash(sc + 6.6));
		float sd = chip.x * sr;
		float has = step(0.74, hash(sc));
		road_stone = has * (1.0 - smoothstep(sr * 0.92, sr, sd));
		soil *= 1.0 - has * (1.0 - smoothstep(sr, sr * 1.6, sd)) * 0.32;
		soil = mix(soil, mix(vec3(0.150, 0.125, 0.100), vec3(0.285, 0.245, 0.195), hash(sc + 5.3)) * chip.y, road_stone * 0.94);
		if (bog > 0.0) {
			float puddle = smoothstep(0.60, 0.70, noise(p * 0.9 + 13.0) * 0.7 + noise(p * 2.7) * 0.3) * bog;
			vec3 mud = mix(vec3(0.058, 0.044, 0.026), vec3(0.138, 0.105, 0.062), worn) * mix(0.82, 1.16, grit);
			soil = mix(soil, mix(mud, vec3(0.036, 0.032, 0.020), puddle), bog);
			bog_wet = mix(bog_wet, puddle, road);
		}
		// a relva em volta escurece um dedo antes da terra: ancora a trilha no chão
		col *= 1.0 - (1.0 - smoothstep(0.0, 0.55, rim_d)) * 0.22 * (1.0 - bed);
		col = mix(col, soil, road);
		road_dip = rut * road;
	}

	// Drifting cloud shadows across the meadow & hills.
	vec2 cp = p * 0.011 + TIME * cloud_wind * 0.0035;
	float cloud = noise(cp) * 0.65 + noise(cp * 2.3 + 4.0) * 0.35;
	cloud = smoothstep(0.50, 0.74, cloud);
	col *= 1.0 - cloud * cloud_shadow;

	// Dappled canopy sunlight (komorebi): gentle shifting sunlit flecks on the forest floor.
	vec2 dap_p = p * 0.42 + vec2(sin(TIME * 0.35) * 0.18, cos(TIME * 0.27) * 0.14);
	float dap = noise(dap_p) * 0.62 + noise(dap_p * 2.15 + 5.7) * 0.38;
	float dap_spot = smoothstep(0.56, 0.82, dap);
	float canopy_zone = clamp(edge * (1.0 - town * 0.75) * (1.0 - damp_bank) * (1.0 - cliff) * (1.0 - ridge), 0.0, 1.0);
	col *= mix(1.0, mix(0.88, 1.24, dap_spot), canopy_zone * 0.85);

	// Procedural micro-normal perturbation so directional sun & firelight catch terrain grain.
	float eps = 0.085;
	float h0 = ground_relief(p);
	float hx = ground_relief(p + vec2(eps, 0.0));
	float hz = ground_relief(p + vec2(0.0, eps));
	float bump_strength = mix(0.26, 0.75, max(cliff, ridge * 0.65));
	// o leito da trilha fica um pouco abaixo da relva: a beira pega luz de um lado só
	vec2 road_side = vec2(0.0);
	if (way < 0.9) {
		road_side = vec2(trail_edge(p + vec2(0.3, 0.0)) - way, trail_edge(p + vec2(0.0, 0.3)) - way) / 0.3;
		road_side *= -0.42 * (1.0 - smoothstep(0.0, 0.34, abs(way + 0.10)));
		h0 += road_stone * 0.5 - road_dip * 0.25;
	}
	vec3 bump_world = normalize(world_normal + vec3((h0 - hx) * bump_strength + road_side.x, 0.0, (h0 - hz) * bump_strength + road_side.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(bump_world, 0.0)).xyz);

	// Damp soil near water catches subtle sky sheen; grass & dry earth stay painterly matte.
	float wetness = clamp(max(damp_bank * 0.65, pond_bank * 0.78) * (1.0 - cliff), 0.0, 1.0);
	float coast = 324.0 + sin(p.x * 0.018) * 7.0 + sin(p.x * 0.055) * 2.0;
	float beach = smoothstep(coast - 24.0, coast - 10.0, p.y) * (1.0 - cliff * 0.7);
	// Ilha dos Náufragos: no alto a areia dá lugar à relva, com uma trilha clara no meio.
	float isle = step(coast + 20.0, p.y) * smoothstep(0.95, 1.35, world_pos.y + (n - 0.5) * 0.9);
	float isle_path = 1.0 - smoothstep(2.6, 4.4, abs(p.x - 78.0 - sin((p.y - 394.0) * 0.16) * 4.0) + n * 1.6);
	col = mix(col, mix(vec3(0.13, 0.32, 0.07), vec3(0.33, 0.50, 0.10), n * 0.6 + brush * 0.4), isle * (1.0 - cliff));
	beach *= 1.0 - isle * (1.0 - isle_path);
	beach *= 1.0 - road * 0.8;
	vec3 sand = mix(vec3(0.57, 0.43, 0.26), vec3(0.78, 0.66, 0.43), n * 0.8 + brush * 0.2);
	float wet_sand = smoothstep(coast - 4.0, coast + 3.0, p.y);
	col = mix(col, sand * mix(1.0, 0.63, wet_sand), beach * (1.0 - bed));
	wetness = max(wetness, beach * wet_sand * 0.8);
	wetness = max(wetness, bog_wet);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.91, 0.79, cliff), 0.56, wetness);
	SPECULAR = mix(0.22, 0.48, wetness);
}
