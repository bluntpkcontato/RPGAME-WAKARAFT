shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// Rochas, paredes e pilares das cavernas: textura procedural em espaço do mundo
// com estratificação geológica, micro-grão mineral, umidade na base e realce
// de musgo/minério no topo conforme o bioma.

uniform vec3 rock_color : source_color = vec3(0.45, 0.40, 0.36);
uniform vec3 dark_color : source_color = vec3(0.27, 0.23, 0.20);
uniform vec3 accent_color : source_color = vec3(0.32, 0.46, 0.30);
uniform float accent_strength : hint_range(0.0, 1.0) = 0.22;
uniform float carved : hint_range(0.0, 1.0) = 0.0;
// Textura de pedra real (CC0, Poly Haven) projetada em três eixos por cima da
// cor procedural: dá o grão e o relevo, a paleta de cada caverna continua sua.
uniform sampler2D detail_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_nor : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float detail_scale = 0.32;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.75;
uniform float normal_strength = 1.0;

varying vec3 world_pos;
varying vec3 world_nrm;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * noise3(p);
		p = p * 2.13 + vec3(3.7, 1.9, 5.1);
		a *= 0.48;
	}
	return v;
}

vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(5.0));
	return w / (w.x + w.y + w.z);
}

// Cor da textura nos três planos, só luminosidade (tira o laranja/cinza da foto).
float tri_luma(vec3 p, vec3 w) {
	vec3 x = texture(detail_tex, p.zy * detail_scale).rgb;
	vec3 y = texture(detail_tex, p.xz * detail_scale).rgb;
	vec3 z = texture(detail_tex, p.xy * detail_scale).rgb;
	vec3 c = x * w.x + y * w.y + z * w.z;
	return dot(c, vec3(0.3, 0.59, 0.11));
}

// Normal em três planos (mistura "whiteout"), devolvida no mundo.
vec3 tri_normal(vec3 p, vec3 n, vec3 w) {
	vec3 tx = texture(detail_nor, p.zy * detail_scale).xyz * 2.0 - 1.0;
	vec3 ty = texture(detail_nor, p.xz * detail_scale).xyz * 2.0 - 1.0;
	vec3 tz = texture(detail_nor, p.xy * detail_scale).xyz * 2.0 - 1.0;
	tx.xy *= normal_strength;
	ty.xy *= normal_strength;
	tz.xy *= normal_strength;
	vec3 nx = vec3(tx.xy + n.zy, abs(tx.z) * n.x).zyx;
	vec3 ny = vec3(ty.xy + n.xz, abs(ty.z) * n.y).xzy;
	vec3 nz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(nx * w.x + ny * w.y + nz * w.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = world_pos;
	vec3 n = normalize(world_nrm);

	// Estratos horizontais distorcidos para rocha natural.
	float warp = fbm3(p * 0.55) * 1.1;
	float strata = sin(p.y * 5.2 + warp * 4.5) * 0.5 + 0.5;
	float grain = fbm3(p * 2.4);
	float fine = noise3(p * 9.5);

	vec3 col = mix(dark_color, rock_color, smoothstep(0.2, 0.85, strata * 0.55 + grain * 0.45));
	col *= 0.86 + 0.28 * fine;
	vec3 tw = tri_weights(n);
	float luma = tri_luma(p, tw);
	col *= mix(1.0, clamp(luma * 2.5, 0.45, 1.7), detail_strength);

	// Rachaduras escuras / juntas talhadas na cripta.
	if (carved > 0.5) {
		vec2 wall_uv = abs(n.x) > abs(n.z) ? p.zy : p.xy;
		float row_idx = floor(wall_uv.y * 1.52);
		vec2 block_uv = vec2(wall_uv.x * 0.95 + mod(row_idx, 2.0) * 0.5, wall_uv.y * 1.52);
		vec2 seam = abs(fract(block_uv) - 0.5);
		float joint = smoothstep(0.44, 0.49, max(seam.x, seam.y));
		col = mix(col, dark_color * 0.48, joint * 0.8);
	} else {
		float fissure = 1.0 - smoothstep(0.02, 0.075, abs(fbm3(p * 1.15 + 4.0) - 0.5));
		col = mix(col, dark_color * 0.52, fissure * 0.55);
	}

	// Base úmida próxima ao chão (y < 0.75) + realce mineral/musgo no topo.
	float damp = 1.0 - smoothstep(0.0, 0.75, p.y);
	col *= mix(1.0, 0.72, damp);

	float top_mask = smoothstep(0.45, 0.82, n.y) * smoothstep(0.28, 0.78, grain);
	col = mix(col, accent_color, top_mask * accent_strength);

	// Leve clareamento nas cristas altas para leitura isométrica.
	float rim_top = smoothstep(0.6, 0.95, n.y) * 0.1;
	col += rock_color * rim_top;

	vec3 world_n = tri_normal(p, n, tw);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.42, damp * 0.75 + (1.0 - fine) * 0.15);
	METALLIC = 0.04;
	SPECULAR = mix(0.22, 0.55, damp);
}
