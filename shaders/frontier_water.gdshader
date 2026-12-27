shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, shadows_disabled;
// Apaga a marca do personagem onde a água o cobre: os traços internos não riscam por cima dela.
stencil_mode write, compare_always, 0;

// Água transparente de RPG estilizado. O que manda é a profundidade REAL embaixo de cada pixel:
//  - o fundo aparece (refratado) e perde o vermelho primeiro, então vai de areia clara a turquesa
//  - fundo demais vira a cor da própria água; não há reflexo de tela
//  - luz ondulando (cáustica) no fundo, sombras caem no fundo e não na superfície
//  - branco só em traço nítido: brilhos soltos, linhas de praia, anéis do nadador
global uniform vec3 occlusion_focus;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform vec2 water_center;
uniform vec2 water_radii = vec2(4.72, 0.0);
uniform bool ocean = false;
uniform vec4 deep_color : source_color = vec4(0.012, 0.40, 0.54, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.12, 0.72, 0.70, 1.0);
uniform vec4 sky_reflect_color : source_color = vec4(0.62, 0.88, 0.98, 1.0);
uniform vec4 foam_color : source_color = vec4(0.97, 1.0, 0.98, 1.0);
// Quanto a água tampa o fundo por metro (0,2 = cristalina, 0,6 = turva).
uniform float murk : hint_range(0.05, 1.5) = 0.30;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float current : hint_range(0.0, 2.5) = 0.82;
uniform float wave_height : hint_range(0.0, 0.08) = 0.030;
// Bichos grandes (coastal_life.gd): xy = lugar no mapa, z = altura, w = rumo em radianos.
uniform int big_count = 0;
uniform vec4 big_swimmers[5];
uniform float big_sizes[5];      // 1 = baleia
// Quedas na água: xy = lugar, z = segundos desde o baque, w = força (0 = vazio).
uniform vec4 big_hits[6];

// Pontes baixas do rio: a água passa rente ao tabuleiro.
uniform int bridge_count = 0;
uniform float bridge_z[8];

varying vec2 world_xz;
varying float surface_y;

float hash21(vec2 p) {
	// Conta inteira, exata: a versão com fract() perdia precisão longe da origem e cada canto
	// saía diferente conforme a célula vizinha, o que quebrava a água em cacos de borda reta.
	uvec2 q = uvec2(ivec2(p)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 16u;
	return float(n >> 8u) / 16777215.0;
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	// Quintic fade: the cubic one leaves a crease on every cell edge, which the
	// normals and the reflection turned into a diamond grid.
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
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

float coast_z(float x) {
	return 324.0 + sin(x * 0.018) * 7.0 + sin(x * 0.055) * 2.0;
}

float river_width(float z) {
	return water_radii.x + smoothstep(248.0, 337.0, z) * 22.0;
}

// Rio principal visto também pelo mar: na foz as duas lâminas usam a mesma margem.
float inlet_bank(vec2 wp) {
	return 4.72 + smoothstep(248.0, 337.0, wp.y) * 22.0 - abs(wp.x + 45.0 + sin(wp.y * 0.29) * 0.16);
}

float channel_bank(vec2 wp) {
	float channel = river_width(wp.y) - abs(wp.x - water_center.x + sin(wp.y * 0.29) * 0.16);
	float plunge_pool = (1.0 - length((wp - vec2(-45.0, -174.0)) / vec2(12.0, 15.0))) * 12.0;
	return max(channel, plunge_pool);
}

// Three coherent swells: displacement and normals use the same waves.
vec3 swell(vec2 p, float t) {
	vec2 a = vec2(0.35, 0.94);
	vec2 b = vec2(-0.72, 0.69);
	vec2 c = vec2(0.94, 0.34);
	float fa = ocean ? 0.38 : 1.1;
	float fb = ocean ? 0.63 : 1.8;
	float fc = ocean ? 1.05 : 2.7;
	float wa = dot(p, a) * fa - t * 1.3;
	float wb = dot(p, b) * fb - t * 1.1;
	float wc = dot(p, c) * fc - t * 1.7;
	float height = sin(wa) * 0.60 + sin(wb) * 0.28 + sin(wc) * 0.12;
	vec2 gradient = a * cos(wa) * fa * 0.60 + b * cos(wb) * fb * 0.28 + c * cos(wc) * fc * 0.12;
	return vec3(gradient.x, height, gradient.y);
}

// Rede de luz no fundo: ondas dobradas sobre si mesmas (sem células nem azulejos).
float water_caustics(vec2 p, float t) {
	vec2 q = mod(p * 1.05, TAU) - 250.0;
	vec2 i = q;
	float c = 1.0;
	for (int n = 0; n < 4; n++) {
		float s = t * (1.0 - 3.5 / float(n + 1));
		i = q + vec2(cos(s - i.x) + sin(s + i.y), sin(s - i.y) + cos(s + i.x));
		c += 1.0 / length(vec2(q.x / (sin(i.x + s) / 0.005), q.y / (cos(i.y + s) / 0.005)));
	}
	c = 1.17 - pow(c / 4.0, 1.4);
	return clamp(pow(abs(c), 8.0), 0.0, 1.0);
}

vec3 world_at(vec2 uv, mat4 inv_proj, mat4 inv_view) {
	float depth = textureLod(depth_tex, uv, 0.0).r;
	vec3 ndc = vec3(uv * 2.0 - 1.0, depth);
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		ndc.z = depth * 2.0 - 1.0;
	#endif
	vec4 at = inv_proj * vec4(ndc, 1.0);
	return (inv_view * vec4(at.xyz / at.w, 1.0)).xyz;
}

// Slope of three crossing swells. Analytic on purpose: differences of value noise
// left a diamond grid in the reflection.
vec2 ripple_slope(vec2 p, float t) {
	vec2 slope = vec2(0.0);
	vec2 d = vec2(0.60, 0.80);
	slope += d * cos(dot(p, d) * 1.7 - t * 1.3 + sin(dot(p, d.yx) * 0.9) * 1.6) * 0.050;
	d = vec2(-0.83, 0.56);
	slope += d * cos(dot(p, d) * 2.9 - t * 1.8 + sin(dot(p, d.yx) * 1.3) * 1.3) * 0.032;
	d = vec2(0.24, -0.97);
	slope += d * cos(dot(p, d) * 4.6 - t * 2.4 + sin(dot(p, d.yx) * 2.1) * 1.1) * 0.018;
	return slope;
}

// Água empurrada por bicho grande: xy = inclinação, z = branco da espuma.
vec3 big_wake(vec2 p, float y0, float time) {
	vec2 push = vec2(0.0);
	float white = 0.0;
	for (int i = 0; i < big_count; i++) {
		vec4 b = big_swimmers[i];
		float size = big_sizes[i];
		vec2 d = (p - b.xy) / size;
		if (dot(d, d) > 2000.0) {
			continue;
		}
		// Perto da superfície a esteira é forte; do fundo sobe só um ondular fraco.
		float near = smoothstep(-5.4, -1.6, (b.z - y0) / size) * (1.0 - smoothstep(1.0, 3.0, (b.z - y0) / size));
		vec2 fwd = vec2(cos(b.w), sin(b.w));
		vec2 lat = vec2(-fwd.y, fwd.x);
		float along = dot(d, fwd);
		float side = dot(d, lat);
		float back = 5.6 - along;
		float trail = smoothstep(0.0, 2.5, back) * exp(-max(back, 0.0) / 15.0);
		float arm = 1.0 + max(back, 0.0) * 0.34;
		float off = abs(side) - arm;
		float wide = 0.7 + max(back, 0.0) * 0.05;
		float crest = exp(-off * off / (wide * wide)) * trail;
		push += normalize(lat * sign(side) + fwd * 0.45) * cos(off * 3.0) * crest * mix(0.14, 0.55, near);
		float inside = 1.0 - smoothstep(arm * 0.6, arm, abs(side));
		push += fwd * sin(back * 1.6 - time * 3.2) * trail * inside * mix(0.05, 0.16, near);
		float torn = vnoise(p * 1.5 + vec2(time * 0.5, 0.0));
		white = max(white, smoothstep(0.66, 0.74, exp(-off * off / 0.09) * trail * 1.7 * (0.35 + torn)) * smoothstep(0.35, 0.7, near));
	}
	for (int i = 0; i < 6; i++) {
		vec4 h = big_hits[i];
		if (h.w <= 0.0) {
			continue;
		}
		vec2 d = p - h.xy;
		float dist = length(d);
		float age = h.z;
		float front = 1.2 + age * 4.6;
		if (dist > front + 3.0) {
			continue;
		}
		float fade = h.w * exp(-age * 0.62);
		float gap = dist - front;
		float train = smoothstep(1.2, 0.0, gap) * exp(gap * 0.20);
		float wave = sin(gap * 2.3);
		push += d / max(dist, 0.01) * wave * train * fade * 0.6;
		float torn = vnoise(p * 1.8 + 7.0);
		white = max(white, smoothstep(0.42, 0.50, (wave * 0.5 + 0.5) * train * fade * (0.45 + torn * 0.8)));
		// mancha de espuma que se rasga e some no lugar da queda
		float patch_ = (1.0 - smoothstep(min(1.5, 2.0 * h.w), 4.8 * h.w, dist)) * exp(-age * 0.45) * h.w;
		float shred = vnoise(p * 2.4 + time * 0.25) * 0.65 + vnoise(p * 6.1) * 0.35;
		white = max(white, smoothstep(0.50, 0.56, shred * 0.62 + patch_ * 0.42) * step(0.05, patch_));
	}
	return vec3(push, white);
}

// Distância até o tabuleiro mais perto; 0 embaixo dele.
float deck_gap(vec2 p) {
	float gap = 100.0;
	for (int i = 0; i < bridge_count; i++) {
		vec2 d = max(abs(p - vec2(water_center.x, bridge_z[i])) - vec2(5.6, 1.62), vec2(0.0));
		gap = min(gap, length(d));
	}
	return gap;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = wp.xz;
	surface_y = wp.y;
	vec2 rel = wp.xz - water_center;
	bool pond = water_radii.y > 0.0;
	float radius = pond ? water_radii.x : river_width(wp.z);
	float dist_c = pond ? length(rel / water_radii) * water_radii.x : abs(rel.x + sin(wp.z * 0.29) * 0.16);
	float bank = ocean ? wp.z - coast_z(wp.x) : radius - dist_c;
	if (!ocean && !pond) { bank = channel_bank(wp.xz); }
	float bank_mask = smoothstep(0.05, ocean ? 9.0 : 1.15, bank);
	if (!pond) {
		// As ondas morrem na emenda da foz: as duas superfícies se encontram na mesma altura.
		bank_mask *= mix(1.0, smoothstep(0.0, 12.0, abs(wp.z - coast_z(wp.x))), smoothstep(-4.0, 1.0, inlet_bank(wp.xz)));
	}
	bank_mask *= smoothstep(0.0, 1.6, deck_gap(wp.xz));      // sem onda subindo pelas tábuas
	vec3 wave = swell(wp.xz, TIME * max(current, 0.3));
	VERTEX.y += wave.y * wave_height * bank_mask;
}

void fragment() {
	// O mar conta a partir do rio, para o desenho da água continuar de uma lâmina para a outra.
	vec2 position = world_xz - (ocean ? vec2(-45.0, 74.5) : water_center);
	bool pond = water_radii.y > 0.0;
	float distance_from_center = abs(position.x + sin(world_xz.y * 0.29) * 0.16);
	if (pond) {
		distance_from_center = length(position / water_radii) * water_radii.x;
	}
	float radius = pond ? water_radii.x : river_width(world_xz.y);
	float bank = ocean ? world_xz.y - coast_z(world_xz.x) : radius - distance_from_center;
	if (!ocean && !pond) { bank = channel_bank(world_xz); }
	float offshore = world_xz.y - coast_z(world_xz.x);
	float inlet = pond ? -100.0 : inlet_bank(world_xz);
	float ragged_edge = (sin(position.y * 1.74 + position.x) + sin(position.y * 3.05)) * 0.065;
	bank += ragged_edge;
	// O rio termina onde o mar começa, na mesma linha exata: sem sobra, sem fresta.
	if (ocean ? (inlet > 0.0 ? offshore < 0.0 : bank < 0.0) : (bank < 0.0 || (!pond && offshore >= 0.0))) {
		discard;
	}
	float deck = deck_gap(world_xz);
	if (deck <= 0.0) {
		discard;      // embaixo do tabuleiro ninguém vê a água
	}
	// 0 na emenda, 1 longe dela: some com o que as duas águas desenham diferente.
	float seam = mix(1.0, smoothstep(0.5, 12.0, abs(offshore)), smoothstep(-5.0, 0.5, inlet));
	if (ocean) {
		bank = max(bank, inlet + ragged_edge);   // dentro da foz não há praia
	}

	float sea = ocean ? 1.0 : (pond ? 0.0 : smoothstep(262.0, 309.0, world_xz.y));
	float haze = mix(murk, 0.13, sea);
	float t = TIME * max(current, 0.30);
	vec2 slope = ripple_slope(position, t);
	vec3 wave = swell(world_xz, t);
	if (ocean) {
		// Mar: ondas tortas, não em fileiras.
		vec2 bend = vec2(fbm(world_xz * 0.045 + t * 0.03), fbm(world_xz * 0.045 + vec2(4.7, 9.1))) * 9.0;
		wave = swell(world_xz + bend, t);
	}
	wave *= seam;

	// Anéis finos em volta de quem nada.
	vec2 to_player = world_xz - occlusion_focus.xz;
	float pdist = length(to_player);
	float swimmer = (1.0 - smoothstep(0.5, 2.3, pdist)) * (1.0 - smoothstep(0.25, 0.55, abs(occlusion_focus.y - surface_y)));
	float phase = pdist * 7.5 - TIME * 5.0;
	float ring = smoothstep(0.965, 0.988, sin(phase + vnoise(world_xz * 2.0) * 1.2)) * swimmer;
	vec2 pgrad = normalize(to_player + vec2(0.0001)) * cos(phase) * swimmer * 0.10;

	vec3 wake = ocean ? big_wake(world_xz, surface_y, TIME) : vec3(0.0);
	vec2 tilt = vec2(-wave.x, -wave.z) * wave_height + slope * 0.55 - pgrad - wake.xy;
	vec3 world_n = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Fundo visto através da superfície. Se o desvio cair em algo fora da água, usa o pixel reto.
	vec3 floor_at = world_at(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float straight = max(surface_y - floor_at.y, 0.0);
	vec2 uv = clamp(SCREEN_UV + tilt * 0.11 * min(straight, 1.6) / max(-VERTEX.z * 0.12, 1.0), vec2(0.002), vec2(0.998));
	vec3 bent_at = world_at(uv, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	if (bent_at.y < surface_y - 0.03) {
		floor_at = bent_at;
	} else {
		uv = SCREEN_UV;
	}
	float depth = max(surface_y - floor_at.y, 0.0);
	vec3 below = textureLod(screen_tex, uv, 0.0).rgb;

	// Cáustica no ponto do fundo, some no raso demais e no fundo demais.
	float web = water_caustics(floor_at.xz + tilt, TIME * 0.55);
	below *= 1.0 + web * 2.4 * smoothstep(0.05, 0.5, depth) * exp(-depth * 0.30);

	// Vermelho some primeiro, depois o verde: é isso que dá o turquesa.
	vec3 clear = exp(-depth * vec3(1.05, 0.13, 0.17) * (haze / 0.30));
	float cover = 1.0 - exp(-depth * haze);
	vec3 water = mix(shallow_color.rgb, deep_color.rgb, smoothstep(0.4, mix(3.4, 9.0, sea), depth));
	water *= 0.94 + 0.12 * fbm(position * 0.22 + vec2(0.0, -t * 0.10));

	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float sheen = pow(1.0 - ndotv, 3.0) * 0.45;
	water = mix(water, sky_reflect_color.rgb, sheen);
	cover = max(cover, sheen);

	// --- Branco: sempre traço nítido e pouco. ---
	float flow = ocean ? 0.18 : 0.55;
	vec2 drift = vec2(position.x, position.y - t * flow);
	// brilhos: manchas rasgadas que aparecem em alguns lugares só
	float where_ = smoothstep(0.80, 0.90, vnoise(drift * vec2(0.34, 0.22) + vec2(t * 0.05, 3.0)));
	float shred = vnoise(drift * vec2(5.2, 2.6) + slope * 9.0) * 0.6 + vnoise(drift * vec2(12.0, 6.5) + t * 0.4) * 0.4;
	float glint = smoothstep(0.64, 0.67, shred) * where_;
	float dots = smoothstep(0.955, 0.970, vnoise(drift * vec2(4.6, 3.0) + 31.0));
	float white = max(glint * 0.85, dots * 0.8) * seam;
	white = max(white, ring * 0.55);
	white = max(white, wake.z * 0.92);

	// margem: fio de espuma no encontro com a terra e com o que sai da água
	float ragged = fbm(vec2(position.x * 1.9, position.y * 1.5 - t * 0.6));
	float contact = 1.0 - smoothstep(0.03, 0.05, straight - ragged * 0.05);
	contact *= smoothstep(0.12, 0.45, deck);      // a madeira da ponte não vira praia
	float lip = 1.0 - smoothstep(0.03, 0.06, bank - ragged * 0.13);
	float beach = 1.0 - smoothstep(1.1, 1.7, straight);   // na foz é fundo: ali não há praia
	white = max(white, max(contact, lip * beach) * 0.92);
	// linhas soltas que vêm chegando na praia
	float reach = ocean ? 15.0 : 1.9;
	float spacing = ocean ? 4.2 : 0.85;
	float roll = fract(bank / spacing + TIME * (ocean ? 0.10 : 0.16) + ragged * 0.35);
	float width = (ocean ? 0.045 : 0.05) * (1.0 - bank / reach);
	float line = 1.0 - smoothstep(width, width + 0.02, abs(roll - 0.5));
	line *= smoothstep(0.42, 0.50, vnoise(vec2(world_xz.x, world_xz.y) * (ocean ? 0.22 : 0.7) + t * 0.05));
	white = max(white, line * step(bank, reach) * (1.0 - bank / reach) * (1.0 - smoothstep(3.0, 4.5, straight)) * 0.8 * (ocean ? 1.0 - smoothstep(-16.0, -2.0, inlet) : 1.0 - sea));

	// O fundo já vem iluminado da tela: entra como emissão. A cor da água recebe a luz do dia.
	water *= mix(1.0, 0.40, night);   // de noite a cor da água não pode brilhar mais que a terra
	white *= mix(1.0, 0.6, night);
	ALBEDO = mix(water * cover, foam_color.rgb, white);
	EMISSION = below * clear * (1.0 - cover) * (1.0 - white);
	ROUGHNESS = 0.16 + white * 0.6;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
