shader_type spatial;
// Rosto de anime pintado sobre a face do herói (malha "face_features", ver anime_face.gd):
// olhos grandes com as íris geradas, cílios, sobrancelhas, rubor com risquinhos e o traço da boca,
// sempre em cima da fenda esculpida (a boca que vinha nos olhares desenhados não é usada).
// UV2 = posição em metros na pose de descanso (x, y), então as medidas abaixo são reais.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, specular_disabled;
// Só pinta onde a pele já marcou o herói: de lado, o olho de longe não passa do contorno do rosto.
stencil_mode read, compare_equal, 1;

uniform sampler2D iris_tex : source_color, filter_linear_mipmap;
uniform vec3 lash_color : source_color = vec3(0.09, 0.05, 0.06);
uniform vec3 brow_color : source_color = vec3(0.22, 0.12, 0.09);
uniform vec3 mouth_color : source_color = vec3(0.45, 0.14, 0.14);
uniform vec3 blush_color : source_color = vec3(0.98, 0.45, 0.45);
uniform float blush = 0.5;
uniform float feminine = 0.0;
uniform bool slit = false;
uniform float self_light = 0.2;
uniform bool sculpted_face = false;
// Olhar desenhado (tools/make_olhares.py): textura de olhos, sobrancelhas e boca. Máscara:
// R = abertura do olho, B = sobrancelha (pega a cor do cabelo).
uniform bool use_look = false;
uniform sampler2D look_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D look_mask : filter_linear_mipmap, repeat_disable;
uniform vec3 iris_color : source_color = vec3(0.35, 0.22, 0.12);
uniform float look_scale = 1.10;
uniform float look_open = 0.5;   // abre os olhos na vertical (a câmera do jogo olha de cima e achata)

// Medidas da cabeça do corpo do Tripo (órbitas, sobrancelha e boca esculpidas).
// O nariz, o queixo e a mandíbula são da própria escultura: aqui não se desenham.
const vec2 EYE_AT = vec2(0.050, 1.6425);
const vec2 EYE_SIZE = vec2(0.0265, 0.0185);
const float MOUTH_Y = 1.545;
const float LOOK_FLOOR = 1.584;   // o olhar desenhado acaba aqui: abaixo vinham o nariz e a boca da folha
// A textura do olhar cobre 0,2076 m (384 px a 1850 px/m); o meio dos olhos fica em (0,5 ; 0,3516).
const float LOOK_SIZE = 0.2076;
const vec2 LOOK_MID = vec2(0.5, 0.3516);

varying vec2 face;

void vertex() {
	face = UV2;
}

float edge(float signed_distance, float soft) {
	return smoothstep(-soft, soft, signed_distance);
}

void over(inout vec3 color, inout float alpha, vec3 top, float amount) {
	amount = clamp(amount, 0.0, 1.0);
	float total = amount + alpha * (1.0 - amount);
	color = (top * amount + color * alpha * (1.0 - amount)) / max(total, 0.0001);
	alpha = total;
}

// Traço de nanquim de a até b, grosso no meio e fino nas pontas (metros).
float stroke(vec2 at, vec2 a, vec2 b, float width) {
	vec2 way = b - a;
	float along = clamp(dot(at - a, way) / dot(way, way), 0.0, 1.0);
	float thick = width * (0.25 + 0.75 * sin(PI * along));
	return edge(thick - length(at - a - way * along), max(fwidth(at.y), 0.0003) * 0.8);
}

void fragment() {
	float side = face.x < 0.0 ? -1.0 : 1.0;
	// p.x > 0 = canto de fora do olho
	vec2 eye_size = EYE_SIZE * mix(vec2(1.0), vec2(1.10, 1.20), feminine);   // olhos maiores no feminino
	vec2 p = (vec2(abs(face.x), face.y) - EYE_AT) / eye_size;
	float soft = max(fwidth(face.y) / eye_size.y, 0.02);
	vec3 color = vec3(0.0);
	float alpha = 0.0;

	// rubor
	vec2 cheek = (vec2(abs(face.x), face.y) - vec2(0.064, 1.598)) / vec2(0.020, 0.008);
	over(color, alpha, blush_color, smoothstep(1.0, 0.2, length(cheek)) * blush * 0.8);
	// três risquinhos inclinados na bochecha
	vec2 h = vec2(abs(face.x) - 0.064, face.y - 1.598);
	h.x -= h.y * 0.45;
	float hatch_soft = max(fwidth(face.y), 0.0003);
	float hatch = 0.0;
	for (int k = -1; k <= 1; k++) {
		float reach = 0.0052 - 0.0012 * abs(float(k));
		hatch = max(hatch, edge(0.00075 * (1.0 - 0.6 * abs(h.y) / reach) - abs(h.x - float(k) * 0.0062), hatch_soft) * edge(reach - abs(h.y), hatch_soft));
	}
	over(color, alpha, blush_color * vec3(0.80, 0.42, 0.40), hatch * blush * mix(1.2, 1.9, feminine));

	if (use_look) {
		float dy = face.y - EYE_AT.y;
		float size = LOOK_SIZE * mix(look_scale, 1.0, smoothstep(0.010, 0.020, dy));   // olho maior, sobrancelha no tamanho dela
		dy /= 1.0 + look_open * exp(-pow(dy / 0.026, 2.0));   // só perto dos olhos; sobrancelha e boca ficam
		vec2 luv = vec2(LOOK_MID.x + face.x / size, LOOK_MID.y - dy / size);
		float box = step(0.0, luv.x) * step(luv.x, 1.0) * step(0.0, luv.y) * step(luv.y, 1.0)
				* smoothstep(LOOK_FLOOR - 0.0015, LOOK_FLOOR + 0.0015, face.y);
		vec4 t = texture(look_tex, luv);
		vec3 m = texture(look_mask, luv).rgb;
		vec3 ink = mix(t.rgb, brow_color, smoothstep(0.2, 0.8, m.b));
		// dentro do olho tudo é desenhado aqui; da folha ficam só os cílios, as dobras e a sobrancelha
		vec2 g = vec2(face.x - side * (EYE_AT.x - 0.0025), dy + 0.0005) / look_scale;
		float d = length(g * vec2(1.0, 0.82)) / 0.0112;
		float fine_eye = max(fwidth(face.y) / 0.0112, 0.03);
		vec3 eye = mix(vec3(0.95, 0.95, 0.97), vec3(0.68, 0.68, 0.80), smoothstep(0.0025, 0.0060, g.y));   // sombra da pálpebra
		vec3 tone = iris_color * mix(1.7, 0.6, smoothstep(-0.008, 0.005, g.y));      // degradê de anime: claro embaixo
		tone = mix(tone, vec3(0.02), edge(0.40 - d, fine_eye));                      // pupila
		tone = mix(tone, lash_color, edge(d - 0.84, fine_eye));                      // aro escuro
		eye = mix(eye, tone, edge(1.0 - d, fine_eye));
		eye = mix(eye, vec3(1.0), edge(0.0027 - length((g - vec2(-0.0046, 0.0022)) * vec2(1.0, 0.85)), 0.0005));
		eye = mix(eye, vec3(1.0), 0.85 * edge(0.0014 - length(g - vec2(0.0042, -0.0050)), 0.0004));
		over(color, alpha, ink, t.a * box * (1.0 - m.r));
		over(color, alpha, eye, m.r * box);
	} else {
	float top = 0.74 - 0.40 * p.x * p.x + 0.12 * p.x + (side > 0.0 ? 0.0 : 0.06);   // pálpebra de cima um pouco caída
	float bottom = -0.88 + 0.52 * p.x * p.x + 0.08 * p.x;
	float inside = edge(top - p.y, soft) * edge(p.y - bottom, soft) * edge(1.0 - abs(p.x), soft);
	if (inside > 0.0) {
		vec3 eye = mix(vec3(0.98, 0.97, 0.96), vec3(0.66, 0.66, 0.82), smoothstep(top - 0.55, top - 0.1, p.y));
		// q não é espelhado: o brilho fica do mesmo lado nos dois olhos
		vec2 q = vec2((face.x - side * EYE_AT.x) / eye_size.x, p.y + 0.05);
		vec2 i = q / vec2(0.60, 0.92);
		float d = length(i);
		float iris = edge(1.0 - d, soft * 1.4);
		if (iris > 0.0) {
			vec3 tone = texture(iris_tex, vec2(0.5) + vec2(i.x, -i.y) * 0.48).rgb;
			if (slit) {
				if (d < 0.42) {      // cobre a pupila redonda com a própria cor da íris
					tone = texture(iris_tex, vec2(0.5) + normalize(i + vec2(0.001)) * vec2(1.0, -1.0) * 0.27).rgb;
				}
				float blade = 0.17 * (1.0 - min(i.y * i.y * 1.7, 1.0));
				tone = mix(tone, vec3(0.02), edge(blade - abs(i.x), soft));
			}
			tone *= mix(1.5, 0.5, smoothstep(-0.65, 0.65, i.y));      // degradê de anime
			tone = mix(tone, lash_color, smoothstep(0.82, 0.98, d));   // aro escuro
			eye = mix(eye, tone, iris);
		}
		eye = mix(eye, vec3(1.0), edge(0.21 - length((q - vec2(-0.24, 0.30)) * vec2(1.0, 0.85)), soft));
		eye = mix(eye, vec3(1.0), 0.85 * edge(0.09 - length(q - vec2(0.24, -0.46)), soft));
		over(color, alpha, eye, inside);
	}

	// cílio de cima, mais grosso no canto de fora, com a pontinha
	float thick = 0.25 + 0.07 * feminine + 0.10 * max(p.x, 0.0);
	float lash = edge(p.y - top + 0.04, soft) * edge(top + thick - p.y, soft) * edge(1.08 - abs(p.x), soft);
	float tip = top + (p.x - 0.9) * (0.35 + 0.35 * feminine);
	lash = max(lash, edge(p.x - 0.85, soft) * edge(1.28 + 0.15 * feminine - p.x, soft)
			* edge(0.13 * (1.45 + 0.15 * feminine - p.x) - abs(p.y - tip), soft));
	over(color, alpha, lash_color, lash);
	// linha de baixo (só na metade de fora) e a dobra da pálpebra
	float under = edge(0.055 - abs(p.y - bottom), soft) * smoothstep(0.0, 0.45, p.x) * edge(0.98 - p.x, soft);
	over(color, alpha, lash_color, under * 0.75);
	float fold = edge(0.035 - abs(p.y - (top + thick + 0.16)), soft) * edge(0.6 - abs(p.x - 0.1), soft);
	over(color, alpha, lash_color, fold * 0.6);

	// sobrancelha
	// expressão: olhar decidido (cantos de dentro da sobrancelha para baixo) e a sobrancelha
	// do lado esquerdo do personagem levantada
	float brow_y = 1.62 - 0.14 * p.x * p.x + 0.07 * p.x - 0.16 * (1.0 - clamp(p.x + 0.4, 0.0, 1.0)) + (side > 0.0 ? 0.0 : 0.14);
	float brow_w = mix(0.23, 0.15, feminine) * (1.0 - 0.45 * clamp(p.x, 0.0, 1.0));
	float brow = edge(brow_w - abs(p.y - brow_y), soft) * edge(p.x + 0.72, soft * 3.0) * edge(1.05 - p.x, soft * 3.0);
	over(color, alpha, brow_color, brow);

	}

	float fine = max(fwidth(face.y), 0.0004);
	// boca: um sorriso leve, na fenda da boca esculpida
	float w = 0.022;
	float along = clamp(abs(face.x) / w, 0.0, 1.0);
	float curve = MOUTH_Y + 0.0022 * along * along - 0.0006 + 0.0012 * clamp(face.x / w, -1.0, 1.0);   // sorriso de canto
	float line = edge(0.0021 * (1.0 - 0.65 * along) - abs(face.y - curve), fine) * edge(w - abs(face.x), fine);
	if (feminine > 0.0) {
		vec2 lip = (face - vec2(0.0, MOUTH_Y - 0.0055)) / vec2(0.012, 0.0045);
		over(color, alpha, vec3(0.86, 0.36, 0.38), smoothstep(1.0, 0.55, length(lip)) * 0.55 * feminine);
	}
	over(color, alpha, mouth_color, line);

	// traços pretos de anime. Nada entre o nariz e a boca: ali viraria bigode.
	vec2 at = vec2(abs(face.x), face.y);
	float lines = stroke(at, vec2(0.0175, 1.5865), vec2(0.0150, 1.5765), 0.0011);        // asa do nariz
	lines = max(lines, stroke(face, vec2(0.0080, 1.6180), vec2(0.0105, 1.5960), 0.0010));   // um lado do nariz
	lines = max(lines, stroke(at, vec2(0.0360, 1.6195), vec2(0.0540, 1.6165), 0.0009));     // debaixo do olho
	lines = max(lines, stroke(face, vec2(-0.0065, 1.5340), vec2(0.0065, 1.5340), 0.0010));  // lábio de baixo
	float cheek_line = stroke(at, vec2(0.0665, 1.5840), vec2(0.0560, 1.5620), 0.0012);
	lines = max(lines, cheek_line * (1.0 - feminine));      // maçã do rosto marcada, só no masculino
	over(color, alpha, lash_color, lines * 0.9);

	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = sculpted_face ? color * mix(1.0, 0.82, smoothstep(0.55, 0.92, max(color.r, max(color.g, color.b)))) : color;
	ALPHA = alpha;
	EMISSION = color * self_light;
	ROUGHNESS = 1.0;
}

void light() {
	// luz chapada: o rosto não ganha a sombra da cavidade dos olhos esculpidos
	if (sculpted_face) {
		float form = pow(clamp((dot(NORMAL, LIGHT) + 0.25) / 1.25, 0.0, 1.0), 0.75);
		DIFFUSE_LIGHT += mix(0.43, 0.95, form) * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += mix(0.82, 1.0, step(0.0, dot(NORMAL, LIGHT))) * step(0.5, ATTENUATION) * LIGHT_COLOR / PI;
	}
}
