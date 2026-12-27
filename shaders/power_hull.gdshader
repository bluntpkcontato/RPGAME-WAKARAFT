shader_type spatial;
// Contorno das peças pequenas dos poderes (flechas, pedras, raízes, ossos): casco invertido
// opaco. A própria peça tampa o miolo pela profundidade, sem precisar copiar o material dela.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform float px = 2.6;          // numa tela de 1080
uniform float max_m = 0.035;     // de longe o traço afina junto com a peça

void vertex() {
	// as quinas das caixas têm normais separadas: puxar do centro fecha a linha nelas
	vec3 way = normalize(NORMAL) + normalize(VERTEX + vec3(0.00001)) * 0.6;
	vec3 n = (MODELVIEW_MATRIX * vec4(way, 0.0)).xyz;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.z -= 0.015;
	vec4 clip = PROJECTION_MATRIX * view;
	float screen = max(VIEWPORT_SIZE.y / 1080.0, 0.75);
	float cap = abs(max_m * PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * 0.5 / clip.w);
	float width = min(px * screen, max(cap, 1.2 * screen));
	clip.xy += n.xy / max(length(n.xy), 0.0001) * width * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = vec3(0.005, 0.014, 0.04);
}
