shader_type spatial;
// Olhos e boca de anime desenhados sobre a cara de um monstro (malha "face_patch", ver
// mob_face.gd). UV2 = posição (x, y) em metros do modelo em pose de descanso, então as
// medidas são reais. Tudo simétrico em x = 0.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, specular_disabled;

uniform sampler2D iris_tex : source_color, filter_linear_mipmap;
uniform vec3 iris_tint : source_color = vec3(1.0);
uniform vec3 sclera : source_color = vec3(0.98, 0.96, 0.9);
uniform vec3 ink : source_color = vec3(0.05, 0.025, 0.035);

uniform vec2 eye_at = vec2(0.1, 0.0);          // centro do olho da direita (x > 0)
uniform vec2 eye_size = vec2(0.05, 0.045);     // meia largura, meia altura
uniform float eye_on = 1.0;
uniform float tilt = 0.0;                      // > 0: cantos de dentro mais baixos (bravo)
uniform float lid = 0.0;                       // pálpebra de cima baixada
uniform float blink = 0.0;
uniform float iris_size = 1.0;
uniform float shine = 0.5;                     // tamanho dos brilhos (menor = olhar mais frio)
uniform bool slit = false;
uniform bool brows = false;
uniform float glow = 0.0;                      // olho brilha (esqueleto, mecalobo)
uniform float eye_light = 0.25;

uniform vec2 mouth_at = vec2(0.0, 0.0);
uniform float mouth_w = 0.08;                  // meia largura
uniform float mouth_curve = 0.25;              // > 0 sorriso, < 0 careta
uniform float mouth_open = 0.0;                // 0..1, anima no ataque
uniform float mouth_depth = 0.06;
uniform float mouth_th = 0.006;
uniform float mouth_on = 1.0;
uniform float fangs = 2.0;
uniform float fang_h = 0.02;
uniform vec3 mouth_in : source_color = vec3(0.42, 0.06, 0.1);
uniform vec3 fang_color : source_color = vec3(0.98, 0.95, 0.85);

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

void fragment() {
	float soft_m = max(fwidth(face.y), 0.0002);
	vec3 color = vec3(0.0);
	float alpha = 0.0;
	float glow_amount = 0.0;

	if (eye_on > 0.5) {
		float side = face.x < 0.0 ? -1.0 : 1.0;
		vec2 p = vec2(abs(face.x) - eye_at.x, face.y - eye_at.y);   // +x = canto de fora
		float a = tilt;
		vec2 q = vec2(p.x * cos(a) + p.y * sin(a), -p.x * sin(a) + p.y * cos(a));
		float open_amount = 1.0 - clamp(blink, 0.0, 1.0) * 0.92;
		vec2 n = q / eye_size;
		n.y /= open_amount;
		float soft = max(soft_m / eye_size.y, 0.02);
		float d = length(n);
		float top = 1.0 - lid * 1.3;

		// contorno grosso de anime
		float ring = edge(1.2 - d, soft) * edge(top + 0.24 - n.y, soft);
		float inside = edge(1.0 - d, soft) * edge(top - n.y, soft);
		over(color, alpha, ink, ring);
		if (inside > 0.0) {
			vec3 eye = mix(sclera, sclera * vec3(0.72, 0.72, 0.85), smoothstep(top - 0.6, top - 0.1, n.y));
			vec2 i = vec2(n.x / (0.62 * iris_size), (n.y + 0.06) / (0.92 * iris_size));
			float r = length(i);
			float iris = edge(1.0 - r, soft * 1.4);
			if (iris > 0.0) {
				vec3 tone = texture(iris_tex, vec2(0.5) + vec2(i.x, -i.y) * 0.48).rgb * iris_tint;
				if (slit) {
					float blade = 0.17 * (1.0 - min(i.y * i.y * 1.5, 1.0));
					tone = mix(tone, vec3(0.02), edge(blade - abs(i.x), soft));
				}
				tone *= mix(1.45, 0.5, smoothstep(-0.65, 0.65, i.y));
				tone = mix(tone, ink, smoothstep(0.84, 0.98, r));
				eye = mix(eye, tone, iris);
				glow_amount = iris * glow;
			}
			vec2 h = vec2(n.x * side, n.y);        // brilhos do mesmo lado nos dois olhos
			eye = mix(eye, vec3(1.0), edge(0.22 * shine - length((h - vec2(-0.26, 0.3)) * vec2(1.0, 0.85)), soft));
			eye = mix(eye, vec3(1.0), 0.9 * edge(0.1 * shine - length(h - vec2(0.25, -0.42)), soft));
			over(color, alpha, eye, inside);
		}
		if (brows) {
			vec2 b = vec2(n.x, n.y - 1.55 - n.x * 0.32);
			float bar = edge(0.2 - abs(b.y), soft) * edge(1.45 - abs(n.x + 0.1), soft);
			over(color, alpha, ink, bar);
		}
	}

	if (mouth_on > 0.5) {
		vec2 m = (face - mouth_at) / mouth_w;
		float t = m.x;
		float yu = mouth_curve * (t * t - 0.5) * mouth_w;
		float yl = yu - mouth_open * mouth_depth * (1.0 - t * t);
		float y = m.y * mouth_w;
		float soft = soft_m;
		float span = edge(1.0 - abs(t), 0.04);
		float th = mouth_th * (1.0 - 0.55 * t * t);
		if (mouth_open > 0.04) {
			float inner = span * edge(yu - y, soft) * edge(y - yl, soft);
			vec3 cavity = mouth_in;
			vec2 tg = vec2(t / 0.5, (y - (yl + mouth_depth * mouth_open * 0.2)) / (mouth_depth * mouth_open * 0.35 + 0.001));
			cavity = mix(cavity, vec3(0.9, 0.35, 0.4), edge(1.0 - length(tg), 0.2));
			over(color, alpha, cavity, inner);
		}
		float upper = span * edge(th - abs(y - yu), soft);
		float lower = span * edge(th - abs(y - yl), soft) * step(0.04, mouth_open);
		over(color, alpha, ink, max(upper, lower));
		// presas: triângulos para baixo a partir do lábio de cima
		for (int k = 0; k < 4; k++) {
			if (float(k) >= fangs) {
				break;
			}
			float pair = float(k / 2);
			float sgn = (k % 2 == 0) ? 1.0 : -1.0;
			float at = (fangs <= 2.0 ? 0.55 : (0.34 + 0.3 * pair)) * sgn;
			float tall = fang_h * (fangs <= 2.0 ? 1.0 : (1.0 - 0.35 * pair));
			float width = 0.11;
			float drop = yu - y;
			float tri = edge(tall * (1.0 - abs(t - at) / width) - drop, soft) * edge(drop + th, soft);
			float body = tri * span;
			over(color, alpha, ink, body);
			float fill = edge(tall * (1.0 - abs(t - at) / width) - drop - th * 0.9, soft) * edge(drop - th * 0.3, soft) * span;
			over(color, alpha, fang_color, fill);
		}
	}

	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = color;
	ALPHA = alpha;
	EMISSION = color * (eye_light + glow_amount * 1.4);
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += mix(0.8, 1.0, step(0.0, dot(NORMAL, LIGHT))) * step(0.5, ATTENUATION) * LIGHT_COLOR / PI;
}
