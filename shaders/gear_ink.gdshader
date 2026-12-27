shader_type spatial;
// Traço de nanquim por dentro da roupa: contorna cada placa, pena, debrum e pedra dos sets.
// O contorno do boneco (toon_outline) só existe fora da silhueta; este é o casco invertido da
// roupa SEM essa trava, fino, e quem o esconde é a profundidade: só sobra na beirada de cada
// peça que está na frente de outra. Pele e rosto não usam este passo.
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 ink_color : source_color = vec4(0.035, 0.025, 0.03, 1.0);
// Largura em pixels numa tela de 1080 de altura.
uniform float ink_px : hint_range(0.0, 6.0) = 2.2;
// Espessura máxima no mundo (m): de longe afina junto com o boneco.
uniform float ink_max_m = 0.010;
// De longe o traço nunca fica mais fino que isto (px), senão some no serrilhado.
uniform float ink_min_px = 0.45;
// O casco se aproxima da câmera para o debrum meio enterrado no pano também ganhar traço. O
// quanto vem gravado no alfa do vértice (alfaiate.py, traco()): menos que a espessura da peça,
// senão furava penas e escamas de 2 mm. Alfa 1 = roupa sem essa medida: só a beirada sobe.
uniform float lift = 0.004;
uniform float sink = 0.002;

void vertex() {
	vec3 n_view = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float cap_px = ink_max_m * abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y * 0.5 / max(-view.z, 0.1);
	float rim = 1.0 - smoothstep(0.10, 0.55, abs(n_view.z));
	float near = COLOR.a > 0.998 ? mix(-sink, lift, rim) : (1.0 - COLOR.a) * 0.024;
	view.xyz *= 1.0 - near / max(length(view.xyz), 0.1);
	vec4 clip = PROJECTION_MATRIX * view;
	vec2 dir = n_view.xy / max(length(n_view.xy), 0.0001);
	float screen = max(VIEWPORT_SIZE.y / 1080.0, 0.75);
	float width = min(ink_px * screen, max(cap_px, ink_min_px * screen));
	clip.xy += dir * width * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = ink_color.rgb;
}
