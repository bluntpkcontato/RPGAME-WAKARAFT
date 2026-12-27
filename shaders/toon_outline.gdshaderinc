// Contorno de anime: casco invertido aberto em pixels, desenhado só FORA da silhueta.
// Quem desenha o personagem grava um número no stencil (1 = heróis/NPCs, 2 = monstros);
// o contorno só aparece onde esse número não está, então a linha pode ser grossa sem
// manchar o rosto nem as dobras. Cada arquivo .gdshader define o seu stencil_mode.

uniform vec4 outline_color : source_color = vec4(0.055, 0.035, 0.05, 1.0);
// Largura em pixels numa tela de 1080 de altura (acompanha a resolução).
uniform float outline_px : hint_range(0.0, 10.0) = 4.2;
uniform int hidden_regions = 0;
// Recuo do casco, para longe da câmera (não passa por cima de quem está na frente).
uniform float depth_push = 0.02;
// Espessura máxima no mundo (m): de longe o traço afina junto com o boneco, em vez de
// virar uma borda preta grossa; de perto (criador, retrato) vale a largura em pixels.
uniform float outline_max_m = 0.028;

// Abaixo desta altura (m no mundo) o traço some: a água é desenhada antes do contorno e, sem
// isto, as pernas submersas viravam um desenho oco por cima dela.
uniform float water_level = -1000.0;

varying flat int region;
varying float world_y;

void vertex() {
	region = int(COLOR.r > 0.5) | (int(COLOR.g > 0.5) << 1) | (int(COLOR.b > 0.5) << 2) | (int(COLOR.a > 0.5) << 3);
	vec3 n_view = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	world_y = (INV_VIEW_MATRIX * view).y;
	view.z -= depth_push;
	vec4 clip = PROJECTION_MATRIX * view;
	vec2 dir = n_view.xy / max(length(n_view.xy), 0.0001);
	float screen = max(VIEWPORT_SIZE.y / 1080.0, 0.75);
	float cap_px = outline_max_m * PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / max(-view.z, 0.1);
	float width = min(outline_px * screen, max(abs(cap_px), 1.4 * screen));
	clip.xy += dir * width * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	if (world_y < water_level || ((hidden_regions >> region) & 1) == 1) {
		discard;
	}
	ALBEDO = outline_color.rgb;
	ALPHA = 1.0;
}
