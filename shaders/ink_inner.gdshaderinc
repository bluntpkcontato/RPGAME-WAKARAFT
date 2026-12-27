// Linhas internas de anime (passada de tela): onde o personagem tem uma quina de profundidade
// (braço na frente do tronco, placa sobre placa) ou a superfície dobra (sulco, aba, joelho),
// escurece um traço fino. Só pinta onde o stencil marca o personagem (ink_inner_*.gdshader),
// então chão, grama e céu ficam intactos. Usa só a profundidade (o Compatibility não tem
// textura de normais). Pinta a linha por cima com transparência.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// Largura do traço em pixels numa tela de 1080 de altura.
uniform float line_px : hint_range(0.5, 4.0) = 1.5;
// Quina de profundidade: o vizinho está esta distância (m) mais perto da câmera.
uniform float depth_jump : hint_range(0.005, 0.5) = 0.04;
// Dobra: curvatura da superfície (1/m) que vira traço; não depende da distância da câmera.
uniform float crease : hint_range(0.0, 400.0) = 80.0;
uniform float crease_strength : hint_range(0.0, 1.0) = 0.6;
// A dobra é medida com vizinhos mais longe (px): a imprecisão da profundidade vira pelo se perto.
uniform float crease_step : hint_range(1.0, 8.0) = 6.0;
uniform vec3 line_tint : source_color = vec3(0.16, 0.1, 0.11);
uniform float strength : hint_range(0.0, 1.0) = 0.9;
// De longe (pixel grande no mundo, m) a dobra some e fica só o traço de quina: senão o
// boneco pequeno na tela vira um borrão escuro.
uniform vec2 crease_fade_m = vec2(0.006, 0.014);
uniform vec2 jump_fade_m = vec2(0.02, 0.045);

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);   // quadro na tela toda
}

float view_dist(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 p = inv_proj * vec4(vec3(uv, d) * 2.0 - 1.0, 1.0);
#else
	vec4 p = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
#endif
	return -p.z / p.w;
}

void fragment() {
	float w = line_px * max(VIEWPORT_SIZE.y / 1080.0, 0.75);
	vec2 px = w / VIEWPORT_SIZE;
	float c = view_dist(SCREEN_UV, INV_PROJECTION_MATRIX);
	float l = view_dist(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = view_dist(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float u = view_dist(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d = view_dist(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	// quina: o traço cai do lado de trás (como o contorno de fora)
	float jump = max(max(c - l, c - r), max(c - u, c - d));
	float e = smoothstep(depth_jump, depth_jump * 2.0, jump);
	// tamanho de um pixel no mundo (m)
	float d0 = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc0 = vec3(SCREEN_UV * 2.0 - 1.0, d0 * 2.0 - 1.0);
#else
	vec3 ndc0 = vec3(SCREEN_UV * 2.0 - 1.0, d0);
#endif
	vec4 a = INV_PROJECTION_MATRIX * vec4(ndc0, 1.0);
	vec4 b = INV_PROJECTION_MATRIX * vec4(ndc0 + vec3(2.0 / VIEWPORT_SIZE.x, 0.0, 0.0), 1.0);
	float m1 = max(length(b.xyz / b.w - a.xyz / a.w), 1e-6);
	e *= 1.0 - smoothstep(jump_fade_m.x, jump_fade_m.y, m1);
	// dobra: segunda derivada da profundidade em vizinhos afastados, sem contar as quinas
	float far_fade = 1.0 - smoothstep(crease_fade_m.x, crease_fade_m.y, m1);
	if (far_fade > 0.0 && crease_strength > 0.0) {
		vec2 cp = px * crease_step / line_px;
		float l2 = view_dist(SCREEN_UV - vec2(cp.x, 0.0), INV_PROJECTION_MATRIX);
		float r2 = view_dist(SCREEN_UV + vec2(cp.x, 0.0), INV_PROJECTION_MATRIX);
		float u2 = view_dist(SCREEN_UV - vec2(0.0, cp.y), INV_PROJECTION_MATRIX);
		float d2 = view_dist(SCREEN_UV + vec2(0.0, cp.y), INV_PROJECTION_MATRIX);
		float lap = max(abs(l2 + r2 - 2.0 * c), abs(u2 + d2 - 2.0 * c));
		float near_jump = max(max(abs(c - l2), abs(c - r2)), max(abs(c - u2), abs(c - d2)));
		float flat_ok = 1.0 - step(depth_jump, near_jump);
		float dist_m = cp.x * VIEWPORT_SIZE.x * m1;   // distância das amostras no mundo
		float k = lap / (dist_m * dist_m);
		e = max(e, smoothstep(crease, crease * 2.0, k) * crease_strength * flat_ok * far_fade);
	}
	// mistura com transparência (não multiplica): o tonemapping do jogo transforma o branco em
	// cinza, e multiplicar escureceria o personagem inteiro mesmo sem traço
	ALBEDO = line_tint;
	ALPHA = e * strength;
}
