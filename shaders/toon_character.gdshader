// Cel shading da base humanoide (SK_Humanoid_Base.glb).
// Duas faixas (luz / sombra) com borda ajustável, brilho de borda opcional e
// máscara de regiões do corpo (anti-clipping de roupas e armaduras).
//
// Máscara: cada face guarda o id da região em bits na cor de vértice (RGBA = bits 0..3).
// Ids: 1 cabeça, 2 pescoço, 3 tronco, 4 pelve, 5 braço, 6 antebraço, 7 mão,
//      8 coxa, 9 panturrilha, 10 pé. Para esconder a região N: hidden_regions |= 1 << N.
// O contorno (toon_outline.gdshader) entra como next_pass e usa a mesma máscara.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// O contorno só é desenhado fora do que foi marcado aqui (toon_outline.gdshaderinc).
stencil_mode write, 1;

uniform vec3 albedo : source_color = vec3(0.953, 0.788, 0.643);
uniform vec3 shade_color : source_color = vec3(0.843, 0.604, 0.502);
uniform float shade_threshold : hint_range(-1.0, 1.0) = 0.1;
uniform float shade_softness : hint_range(0.0, 0.3) = 0.09;
// Variação de pintura (aparência artesanal, sem textura): 0 desliga.
uniform float paint_variation : hint_range(0.0, 0.2) = 0.05;
uniform float paint_scale = 9.0;
uniform vec3 rim_color : source_color = vec3(1.0, 0.945, 0.878);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.35;
uniform float rim_width : hint_range(0.0, 1.0) = 0.3;
// Segundo tom de sombra (núcleo, só nas partes de costas para a luz). 0 = desligado.
uniform float shade2_strength : hint_range(0.0, 1.0) = 0.0;
uniform float shade2_threshold : hint_range(-1.0, 1.0) = -0.45;
uniform int hidden_regions = 0;
uniform bool neck_seam_fill = false;
uniform bool waist_seam_fill = false;   // pele sob o cós da calça/bermuda, onde o corte da região é serrilhado
// Roupas geradas (Hunyuan) trazem a cor nos vértices em vez de uma cor lisa.
uniform bool use_vertex_color = false;
// Roupa de NPC: o vértice traz só o tom do pano; a cor é a do morador.
uniform vec3 dye : source_color = vec3(1.0);
// Peças com textura UV (Tripo: armaduras novas, NPCs).
uniform bool use_albedo_tex = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
// Brilho espectral discreto (ex.: Armadura do Dragão Espiritual). vec3(0) = desligado.
uniform vec3 soul_dye : source_color = vec3(0.0);
uniform vec3 spirit_tint : source_color = vec3(0.0);
varying vec3 tint;
// Luz própria mínima: o herói não afunda na sombra das copas (0 = desligado).
uniform float self_light : hint_range(0.0, 0.5) = 0.0;
// Borda de luz também no lado da sombra (separa a silhueta do fundo escuro).
uniform float rim_in_shade : hint_range(0.0, 1.0) = 0.0;
// Piscada de dano (rgb = cor, a = força).
uniform vec4 flash = vec4(1.0, 0.25, 0.2, 0.0);
// Brilho em anel do cabelo de anime (0 = desligado).
uniform float hair_shine : hint_range(0.0, 1.0) = 0.0;
// Cabelo de build_fitted_hair.py: a cor do vértice traz a mecha (R raiz->ponta, G de lado a
// lado, B número da mecha, A profundidade) e os fios são pintados seguindo o penteado.
uniform bool hair_strands = false;
varying vec4 strand;
// Hybrid sculpted shading, opt-in on shared hero materials only.
// 1 skin, 2 woven cloth, 3 hair, 4 leather, 5 armor; 0 keeps the original cel pass.
uniform int sculpt_surface = 0;
uniform sampler2D cloth_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float cloth_normal_strength = 0.045;
// Cabelo pintado na pele da cabeça: 1 = nuca e laterais raspadas (undercut), 2 = franja
// que desce pela testa e cobre as têmporas (cabelo médio).
uniform int scalp_mode = 0;
uniform vec4 scalp_color : source_color = vec4(0.2, 0.12, 0.08, 1.0);
// Face chapada (low poly facetado): usa a normal de cada triângulo em vez da suave.
uniform float faceted : hint_range(0.0, 1.0) = 0.0;
// Roupa de baixo da armadura: regiões marcadas aqui saem com esta cor no lugar da pele
// (mesma codificação de hidden_regions). Nada de pele à mostra entre as peças.
uniform int suit_regions = 0;
uniform vec3 suit_color : source_color = vec3(0.2, 0.15, 0.14);
uniform int glove_regions = 0;   // luva pintada na pele (mão do herói), cor do set
uniform vec3 glove_color : source_color = vec3(0.25, 0.18, 0.15);
// Metal de anime: reflexo duro, sombra mais funda, faixa de céu no alto e arranhados de
// textura (triplanar no espaço do modelo). 0 = desligado.
uniform float metal : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D metal_detail : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D metal_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float metal_scale = 3.0;
uniform float metal_detail_strength : hint_range(0.0, 1.0) = 0.22;
uniform float metal_detail_mid = 0.27;   // tom médio da textura (vira 1.0)
uniform float metal_normal_strength : hint_range(0.0, 1.0) = 0.10;
uniform float spec_edge : hint_range(0.5, 1.0) = 0.988;
uniform float spec_strength : hint_range(0.0, 2.0) = 0.42;

// Pintura do herói (24/12): volume, calor da pele, mechas e costura entram na COR, não na luz.
// Assim o corpo tem forma também na sombra das árvores, e à noite nada brilha sozinho.
uniform float painted : hint_range(0.0, 1.0) = 0.0;
// A malha traz a posição de descanso em UV (x, y) e UV2 (z): a pintura não escorrega ao correr.
uniform bool has_rest = false;
uniform int garment = 0;   // 1 = bermuda/calça da base (cós e pespontos), 2 = barra

varying flat int region;
varying vec3 posed_pos;
varying vec3 model_pos;
varying vec3 model_nrm;
varying float metal_mask;
// De longe (câmera do jogo, ~30 m) o boneco tem ~100 px: o relevo miúdo da escultura vira
// pintinhas de luz/sombra e o ruído de pintura vira chiado. far_soften > 0 suaviza a borda
// da sombra e tira o ruído só à distância; de perto (criador, retrato) nada muda.
uniform float far_soften : hint_range(0.0, 1.0) = 0.0;
varying float far_mix;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

int decode_region(vec4 c) {
	return int(c.r > 0.5) | (int(c.g > 0.5) << 1) | (int(c.b > 0.5) << 2) | (int(c.a > 0.5) << 3);
}

void vertex() {
	region = (use_vertex_color || use_albedo_tex) ? 0 : decode_region(COLOR);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	tint = pow(COLOR.rgb, vec3(0.4545));   // no Compatibility o glTF chega escurecido em dobro
#else
	tint = COLOR.rgb;
#endif
	strand = vec4(tint, COLOR.a);
	posed_pos = VERTEX;
	model_pos = has_rest ? vec3(UV, UV2.x) : VERTEX;
	model_nrm = NORMAL;
	// a pele coberta pela armadura encolhe um pouco: senão fura as placas e de longe
	// vira pontinho escuro
	if (((suit_regions >> region) & 1) == 1) {
		VERTEX -= NORMAL * 0.014;
	}
}

vec3 triplanar_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z);
}

float blob(vec3 p, vec3 at, float radius) {
	vec3 d = (vec3(abs(p.x), p.yz) - at) / radius;
	return exp(-dot(d, d));
}

vec3 saturate_color(vec3 c, float amount) {
	return max(mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, amount), vec3(0.0));
}

// Tudo aqui multiplica a cor; n = normal na câmera, p = pose de descanso.
vec3 paint_hero(vec3 color, vec3 n, vec3 view, vec3 p, float grain, bool bare_skin) {
	float form = smoothstep(-0.30, 0.92, dot(n, normalize(vec3(-0.38, 0.62, 0.69))));
	float edge = pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 3.0) * smoothstep(-0.1, 0.7, n.y);
	vec3 low = vec3(0.60, 0.57, 0.68);
	vec3 high = vec3(1.12, 1.10, 1.05);
	float near = 1.0 - far_mix;
	if (bare_skin) {
		// pele clara perdia a cor na sombra; a morena e a negra já são ricas e não precisam
		float pale = smoothstep(0.16, 0.42, dot(color, vec3(0.2126, 0.7152, 0.0722)));
		color = saturate_color(color, mix(0.90, 1.22, pale)) * mix(vec3(1.0), vec3(1.0, 0.955, 0.90), pale);
		low = mix(vec3(0.62, 0.55, 0.56), vec3(0.70, 0.50, 0.47), pale);   // sombra quente: pele viva, não cinza
		high = vec3(1.05, 1.02, 0.97);
		if (has_rest) {
			float warm = blob(p, vec3(0.205, 1.43, -0.01), 0.075) * 0.7   // ombros
					+ blob(p, vec3(0.10, 0.50, 0.03), 0.075) * 0.8          // joelhos
					+ blob(p, vec3(0.0, 1.592, 0.150), 0.022) * 0.9         // ponta do nariz
					+ blob(p, vec3(0.105, 1.635, -0.03), 0.035) * 0.9;      // orelhas
			warm += region == 7 ? 0.40 : (region == 10 ? 0.30 : 0.0);
			color *= mix(vec3(1.0), vec3(1.05, 0.84, 0.80), clamp(warm, 0.0, 1.0));
		}
	} else if (sculpt_surface == 3) {
		low = vec3(0.50, 0.44, 0.52);
		high = vec3(1.22, 1.16, 1.08);
		if (hair_strands) {
			bool base = strand.b < 0.045;   // touca: a volta inteira cabe em G
			bool dots = base && strand.b > 0.010;   // raspado e crespo: pontilhado no lugar de fios
			float across = strand.g * (base ? 60.0 : 5.0) + strand.b * 91.0;
			float wide = value_noise(vec3(across, strand.r * 1.6, strand.b * 37.0));
			float fine = value_noise(vec3(across * 2.7, strand.r * 2.6, strand.b * 53.0 + 9.0));
			float lock = mix(0.5, wide * 0.6 + fine * 0.4, 0.35 + 0.65 * near);
			if (dots) {
				float speck = value_noise(p * 330.0) * 0.6 + value_noise(p * 150.0) * 0.4;
				lock = mix(0.5, speck, near);
			}
			color *= base ? mix(0.60, 1.40, lock) : mix(0.74, 1.26, lock);
			color *= mix(0.90, 1.12, fract(strand.b * 7.31));             // cada mecha com seu tom
			color *= mix(0.46, 1.0, smoothstep(0.0, 0.95, strand.a));     // fundo escuro entre mechas
			color *= mix(0.94, 1.12, smoothstep(0.35, 1.0, strand.r));    // pontas mais claras
			float ring = n.y + (lock - 0.5) * 0.30;
			color *= 1.0 + 0.62 * smoothstep(0.40, 0.52, ring) * (1.0 - smoothstep(0.62, 0.76, ring)) * strand.a * (dots ? 0.15 : 1.0);
		} else if (has_rest) {
			float turn = atan(p.x, p.z + 0.03);
			float lock = value_noise(vec3(turn * 9.0, p.y * 5.0, 2.0)) * 0.6 + value_noise(vec3(turn * 26.0, p.y * 9.0, 7.0)) * 0.4;
			color *= mix(1.0, mix(0.72, 1.30, lock), 0.45 + 0.55 * near);
			// faixa de brilho quebrada pelas mechas
			float ring = n.y + (lock - 0.5) * 0.34;
			color *= 1.0 + 0.85 * smoothstep(0.42, 0.52, ring) * (1.0 - smoothstep(0.62, 0.74, ring));
			color *= mix(0.80, 1.06, smoothstep(1.50, 1.80, p.y));
		}
	} else if (sculpt_surface == 5) {
		low = vec3(0.70, 0.70, 0.78);
		high = vec3(1.12, 1.11, 1.08);
	}
	if (garment > 0 && has_rest) {
		// dobras largas do pano, puxadas na diagonal
		float fold = value_noise(vec3(p.x * 13.0 + p.y * 7.0, p.y * 17.0 - abs(p.x) * 16.0, p.z * 11.0));
		color *= mix(0.80, 1.18, smoothstep(0.25, 0.75, fold));
		if (garment == 1) {
			float belt = smoothstep(0.985, 0.988, p.y);
			color = mix(color, color * vec3(1.65, 1.45, 1.20), belt);          // cós mais claro
			color *= 1.0 - 0.55 * smoothstep(0.006, 0.002, abs(p.y - 0.985));  // sombra embaixo do cós
			float stitch = step(0.42, fract((p.x + p.z) * 55.0));
			float seam = smoothstep(0.0022, 0.0010, abs(p.y - 0.996)) * stitch;
			color = mix(color, color * 2.2, seam * near * 0.8);
		}
	}
	color *= mix(low, high, form);
	color *= 1.0 + edge * (sculpt_surface == 5 ? 0.55 : 0.80);
	if (has_rest || sculpt_surface == 5) {   // a mão da arma vive no osso: ali y não é altura
		color *= mix(0.80, 1.03, smoothstep(0.05, 1.05, posed_pos.y));   // pés mais escuros, rosto em destaque
	}
	return color;
}

void fragment() {
	bool neck_overlap = neck_seam_fill && region == 3 && model_pos.y > 1.40 && abs(model_pos.x) < 0.16;
	if (((hidden_regions >> region) & 1) == 1 && !neck_overlap && !(waist_seam_fill && region == 4 && model_pos.y > 0.90)) {
		discard;
	}
	if (faceted > 0.0) {
		vec3 flat_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		if (dot(flat_normal, NORMAL) < 0.0) {
			flat_normal = -flat_normal;
		}
		NORMAL = normalize(mix(NORMAL, flat_normal, faceted));
	}
	far_mix = far_soften * smoothstep(9.0, 22.0, length(VERTEX));
	float n = value_noise(model_pos * paint_scale) * 0.65 + value_noise(model_pos * paint_scale * 2.7) * 0.35;
	vec3 base_col = use_albedo_tex ? texture(albedo_tex, UV).rgb : (use_vertex_color ? tint * dye : albedo);
	if (dot(soul_dye, vec3(1.0)) > 0.001) {
		float lightness = dot(base_col, vec3(0.26, 0.55, 0.19));
		float trim = smoothstep(0.22, 0.65, lightness);
		vec3 pigment = mix(soul_dye, vec3(1.0, 0.9, 0.69), trim);
		base_col = mix(base_col, pigment * lightness * 1.3, 0.84);
	}
	ALBEDO = base_col * (1.0 + (n - 0.5) * 2.0 * paint_variation * (1.0 - far_mix));
	bool suit = ((suit_regions >> region) & 1) == 1;
	if (suit) {
		ALBEDO = suit_color * (1.0 + (n - 0.5) * 0.25);
	}
	if (((glove_regions >> region) & 1) == 1) {
		ALBEDO = glove_color * (1.0 + (n - 0.5) * 0.25);
	}
	if (sculpt_surface == 1 && !suit) {
		// Low-frequency skin pigmentation preserves the palette, not painted black lines.
		float warm = smoothstep(0.0, 0.75, n) * 0.075;
		ALBEDO *= mix(vec3(0.94, 0.90, 0.87), vec3(1.07, 1.0, 0.95), warm * 8.0);
	}
	if (sculpt_surface == 2 || (sculpt_surface == 1 && suit)) {
		// Stable, mipmapped weave on the actual curved surface. Fade at subpixel scale.
		float pixel_m = max(length(dFdx(model_pos)), length(dFdy(model_pos)));
		float detail = (1.0 - smoothstep(0.004, 0.018, pixel_m)) * (1.0 - far_mix * 0.6);
		if (detail > 0.01) {
			vec3 w = triplanar_w(model_nrm);
			vec3 p = model_pos * 5.5;
			vec2 tx = texture(cloth_normal, p.zy).xy * 2.0 - 1.0;
			vec2 ty = texture(cloth_normal, p.xz).xy * 2.0 - 1.0;
			vec2 tz = texture(cloth_normal, p.xy).xy * 2.0 - 1.0;
			vec3 bump = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
			NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bump, 0.0)).xyz * cloth_normal_strength * detail);
		}
		ALBEDO *= mix(0.97, 1.03, n);
	}
	metal_mask = 0.0;
	if (metal > 0.0) {
		// traço e malha escuros do desenho não brilham
		float lum = dot(ALBEDO, vec3(0.3, 0.59, 0.11));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		metal_mask = metal * smoothstep(0.18, 0.26, lum);
#else
		metal_mask = metal * smoothstep(0.04, 0.085, lum);
#endif
		vec3 w = triplanar_w(model_nrm);
		vec3 p = model_pos * metal_scale;
		float d = texture(metal_detail, p.zy).r * w.x + texture(metal_detail, p.xz).r * w.y + texture(metal_detail, p.xy).r * w.z;
		ALBEDO *= 1.0 + (d - metal_detail_mid) * 2.0 * metal_detail_strength * metal_mask;
		if (metal_normal_strength > 0.001) {
			vec2 tx = texture(metal_normal, p.zy).xy * 2.0 - 1.0;
			vec2 ty = texture(metal_normal, p.xz).xy * 2.0 - 1.0;
			vec2 tz = texture(metal_normal, p.xy).xy * 2.0 - 1.0;
			vec3 bump = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
			vec3 bump_v = (VIEW_MATRIX * MODEL_MATRIX * vec4(bump, 0.0)).xyz;
			// soma na normal já facetada/suave sem apagar o facetamento
			NORMAL = normalize(NORMAL + bump_v * metal_normal_strength * metal_mask * (1.0 - 0.7 * faceted));
		}
		// céu refletido discreto: faixa fria no topo e leve queda no horizonte (multiplica ALBEDO, nunca zera com EMISSION negativo)
		vec3 world_nrm = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float up = world_nrm.y;
		float sky_hi = smoothstep(0.55, 0.65, up) * 0.16;
		float horizon = (smoothstep(-0.08, 0.02, up) - smoothstep(0.14, 0.24, up)) * 0.14;
		ALBEDO *= 1.0 + (sky_hi - horizon) * metal_mask;
	}
	if (scalp_mode > 0 && !suit) {
		vec3 q = model_pos;
		float wob = value_noise(q * vec3(70.0, 45.0, 70.0)) * 0.010;
		float paint = 0.0;
		if (scalp_mode == 1) {
			// nuca e lados atrás das orelhas, com a borda irregular de cabelo curto
			float nape = 1.55 + wob + 0.05 * smoothstep(0.0, 0.06, abs(q.x));
			// atrás da orelha (ela ocupa z de -0.085 a -0.02)
			paint = step(nape, q.y) * step(q.z, -0.09 - 0.30 * max(0.0, 1.66 - q.y) + wob);  // borda inclinada
			paint = max(paint, step(1.69 + wob, q.y) * step(0.055, abs(q.x)) * step(q.z, 0.02));
		} else if (scalp_mode == 3) {
			// cabelo curto bagunçado: nuca como no modo 1 e linha do cabelo baixa, rente à sobrancelha
			float nape3 = 1.55 + wob + 0.05 * smoothstep(0.0, 0.06, abs(q.x));
			paint = step(nape3, q.y) * step(q.z, -0.09 - 0.30 * max(0.0, 1.66 - q.y) + wob);
			float line = 1.688 - 0.03 * smoothstep(0.05, 0.10, abs(q.x)) + wob * 2.2;
			paint = max(paint, step(line, q.y) * step(-0.02, q.z));
		} else {
			// franja em cortina: mais alta no repartido, descendo pelas têmporas até a altura dos olhos
			float line = 1.706 - 0.075 * smoothstep(0.055, 0.095, abs(q.x))
					+ 0.014 * (1.0 - smoothstep(0.0, 0.022, abs(q.x))) + wob * 1.6;
			paint = step(line, q.y) * step(-0.02, q.z);
		}
		ALBEDO = mix(ALBEDO, scalp_color.rgb * (1.0 + (n - 0.5) * 0.3), paint);
	}
	if (painted > 0.0) {
		bool bare_skin = sculpt_surface == 1 && !suit && ((glove_regions >> region) & 1) == 0;
		ALBEDO = mix(ALBEDO, paint_hero(ALBEDO, normalize(NORMAL), VIEW, model_pos, n, bare_skin), painted);
	}
	EMISSION += flash.rgb * flash.a * 0.8 + ALBEDO * self_light;
	if (dot(spirit_tint, vec3(1.0)) > 0.001) {
		float fres = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
		float jade = smoothstep(0.04, 0.28, base_col.g - max(base_col.r, base_col.b));
		EMISSION += spirit_tint * (fres * 0.32 + jade * 0.14);
	}
	ALBEDO = mix(ALBEDO, flash.rgb, flash.a * 0.5);
	if (hair_shine > 0.0) {
		// uma faixa fina de luz (o "anel de anjo"), só no que olha para a câmera
		float jag = value_noise(model_pos * vec3(40.0, 5.0, 40.0)) * 0.10;
		float up = NORMAL.y + jag;
		float ring = smoothstep(0.50, 0.53, up) * (1.0 - smoothstep(0.60, 0.63, up)) * smoothstep(0.15, 0.45, NORMAL.z);
		EMISSION += mix(ALBEDO, vec3(1.0), 0.35) * ring * hair_shine;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float thr = mix(shade_threshold, shade_threshold + 0.12, metal_mask);
	float soft_base = mix(shade_softness, max(shade_softness, 0.12), far_mix);
	float soft = mix(soft_base, min(soft_base, 0.015), metal_mask);
	float band = smoothstep(thr - soft, thr + soft, ndl);
	band *= step(0.5, ATTENUATION);
	vec3 ratio = shade_color / max(albedo, vec3(0.001));
	// metal tem contraste mais fundo e sombra mais fria que pele/tecido
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 metal_ratio = vec3(0.46, 0.49, 0.56);
	float metal_core = 0.34;
	float metal_hi_gain = 0.20;
#else
	vec3 metal_ratio = vec3(0.28, 0.31, 0.38);
	float metal_core = 0.42;
	float metal_hi_gain = 0.32;
#endif
	vec3 dark_tone = mix(ratio, metal_ratio, metal_mask);
	vec3 tone = mix(dark_tone, vec3(1.0), band);
	// plano claro do aço (terceira faixa de cel shading nos chanfros virados para o sol)
	float hi_band = smoothstep(0.66 - soft, 0.66 + soft, ndl) * band;
	tone *= 1.0 + hi_band * metal_hi_gain * metal_mask;
	float core = 1.0 - smoothstep(shade2_threshold - soft_base, shade2_threshold + soft_base, ndl);
	tone *= 1.0 - core * shade2_strength * mix(0.28, metal_core, metal_mask);
	float rim = smoothstep(1.0 - rim_width, 1.0 - rim_width + 0.02, 1.0 - max(dot(NORMAL, VIEW), 0.0));
	// no metal a borda de luz é mais contida e acompanha a cor do aço, sem virar halo branco
	vec3 rim_tint = mix(rim_color / max(albedo, vec3(0.001)) - 1.0, vec3(0.26, 0.30, 0.36), metal_mask);
	// borda de luz só no lado iluminado, mais forte onde a luz bate de frente (rim_in_shade
	// fica sem efeito: antes a borda aparecia também no lado da sombra)
	float rim_lit = band * pow(max(ndl, 0.0), 0.3);
	tone += rim * rim_lit * rim_strength * rim_tint;
	if (sculpt_surface == 5) {
		// Soft continuous form lighting, with a broad satin-metal reflection.
		// Keep the painted trim dark, and keep the stylized silhouette.
		float form = pow(clamp((ndl + 0.13) / 1.13, 0.0, 1.0), 0.88);
		vec3 nonmetal = mix(vec3(0.28, 0.24, 0.22), vec3(0.96), form);
		vec3 plate = mix(vec3(0.20, 0.24, 0.29), vec3(1.02), form);
		vec3 armor_tone = mix(nonmetal, plate, metal_mask);
		DIFFUSE_LIGHT += armor_tone * ATTENUATION * LIGHT_COLOR / PI;
		float ndh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
		float shine = pow(ndh, 24.0) * 0.16 + pow(ndh, 76.0) * 0.10;
		vec3 spec_col = mix(ALBEDO * 0.5, vec3(0.65, 0.72, 0.76), 0.35);
		SPECULAR_LIGHT += shine * spec_col * metal_mask * max(ndl, 0.0) * ATTENUATION * LIGHT_COLOR;
	} else if (sculpt_surface > 0 && metal_mask < 0.01) {
		// Retain a softly stylized terminator, but restore the continuous light
		// response of the sculpted normals (the former band was nearly flat).
		float wrapped = clamp((ndl + 0.18) / 1.18, 0.0, 1.0);
		float form = pow(wrapped, 0.86);
		float shadow = smoothstep(-0.40, 0.25, ndl);
		vec3 warm_shadow = mix(vec3(0.48, 0.40, 0.38), vec3(0.75, 0.68, 0.64), shadow);
		vec3 sculpt_tone = mix(warm_shadow * 0.28, vec3(0.93), form);
		sculpt_tone = mix(sculpt_tone, tone * (0.32 + 0.62 * form), 0.17);
		DIFFUSE_LIGHT += sculpt_tone * ATTENUATION * LIGHT_COLOR / PI;
		float ndh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
		float gloss = sculpt_surface == 3 ? 28.0 : (sculpt_surface == 1 ? 32.0 : 13.0);
		float gain = sculpt_surface == 3 ? 0.09 : (sculpt_surface == 1 ? 0.045 : 0.032);
		vec3 sheen = mix(vec3(0.63, 0.57, 0.49), ALBEDO, sculpt_surface == 3 ? 0.55 : 0.27);
		SPECULAR_LIGHT += pow(ndh, gloss) * gain * sheen * max(ndl, 0.0) * ATTENUATION * LIGHT_COLOR;
	} else {
		DIFFUSE_LIGHT += tone * LIGHT_COLOR / PI;
	}
	if (metal_mask > 0.0 && sculpt_surface != 5) {
		// reflexo de aço de anime: pequeno, duro e tingido pela cor do próprio metal
		float ndh = dot(NORMAL, normalize(LIGHT + VIEW));
		float s = smoothstep(spec_edge - 0.004, spec_edge + 0.004, ndh) * band;
		// segundo fio bem fino no pico do brilho, dá leitura de chapa polida sem virar mancha
		float glint = smoothstep(min(0.999, spec_edge + 0.007) - 0.002, min(0.999, spec_edge + 0.007) + 0.002, ndh) * band;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 spec_col = ALBEDO * 1.25 + vec3(0.08, 0.09, 0.11);
#else
		vec3 spec_col = ALBEDO * 1.45 + vec3(0.03, 0.035, 0.045);
#endif
		SPECULAR_LIGHT += (s * spec_strength + glint * spec_strength * 0.55) * metal_mask * spec_col * LIGHT_COLOR;
	}
}
