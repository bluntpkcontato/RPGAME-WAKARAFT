// Silhueta do herói quando algo (galho, tronco, copa, parede) fica entre ele e a câmera.
// Passe extra (next_pass) dos materiais do herói: só desenha onde a cena já tem algo
// bem mais perto da câmera que o próprio herói; o resto é descartado. A folga
// (occluder_gap) evita que o herói marque a si mesmo (braço atrás do tronco etc.), e o
// que estiver dentro do corpo, do escudo ou da espada dele também não conta: senão o
// escudo na frente do peito pintava o corpo por cima.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, depth_test_disabled, blend_mix, shadows_disabled;
// Onde o que se vê já é o próprio herói (stencil 1), não há nada na frente dele. Os volumes
// abaixo ficam só para a borda e para dentro da água, onde o stencil é apagado.
stencil_mode read, compare_not_equal, 1;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 xray_color : source_color = vec4(0.98, 0.86, 0.55, 0.55);
uniform float occluder_gap = 0.45;   // metros
uniform float edge_power = 2.0;

// Volumes do próprio herói, no mundo (atualizados a cada quadro pelo visual).
const int PARTS = 24;   // corpo + até 11 tiras de pano
uniform vec3 part_a[PARTS];
uniform vec3 part_b[PARTS];
uniform float part_r[PARTS];
// Mundo -> espaço do modelo do escudo / da espada (zerado = sem arma).
uniform mat4 shield_inv = mat4(0.0);
uniform mat4 sword_inv = mat4(0.0);
uniform vec3 sword_half = vec3(0.15, 0.53, 0.09);   // espada ou cajado

bool in_box(mat4 inv, vec3 p, vec3 half_size) {
	vec4 q = inv * vec4(p, 1.0);
	return q.w > 0.5 && all(lessThan(abs(q.xyz), half_size));
}

bool own_body(vec3 p) {
	for (int i = 0; i < PARTS; i++) {
		vec3 ab = part_b[i] - part_a[i];
		float t = clamp(dot(p - part_a[i], ab) / max(dot(ab, ab), 0.00001), 0.0, 1.0);
		if (distance(p, part_a[i] + ab * t) < part_r[i]) {
			return true;
		}
	}
	return in_box(shield_inv, p, vec3(0.38, 0.53, 0.12)) || in_box(sword_inv, p, sword_half);
}

vec3 view_position(vec2 uv, float raw, mat4 inv_proj) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 ndc = vec4(uv * 2.0 - 1.0, raw * 2.0 - 1.0, 1.0);
#else
	vec4 ndc = vec4(uv * 2.0 - 1.0, raw, 1.0);
#endif
	vec4 view = inv_proj * ndc;
	return view.xyz / view.w;
}

void fragment() {
	float scene_raw = texture(depth_tex, SCREEN_UV).r;
	vec3 scene_view = view_position(SCREEN_UV, scene_raw, INV_PROJECTION_MATRIX);
	float scene_d = -scene_view.z;
	float self_d = -VERTEX.z;
	if (scene_d > self_d - occluder_gap) {
		discard;
	}
	if (own_body((INV_VIEW_MATRIX * vec4(scene_view, 1.0)).xyz)) {
		discard;
	}
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), edge_power);
	ALBEDO = xray_color.rgb;
	ALPHA = xray_color.a * (0.45 + 0.55 * rim);
}
