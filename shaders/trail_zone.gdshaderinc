// Trilhas de terra batida: distância até a borda da trilha mais perto, em metros
// (negativa dentro). A imagem é escrita por scripts/world/trail_map.gd: cruzamentos já
// chegam fundidos em curva, então não há emenda. Vale para o chão e para o mato.
global uniform sampler2D trail_mask : filter_linear, repeat_disable;
const vec2 TRAIL_FROM = vec2(-300.0, -270.0);
const vec2 TRAIL_SIZE = vec2(560.0, 820.0);

float trail_edge(vec2 p) {
	vec2 uv = (p - TRAIL_FROM) / TRAIL_SIZE;
	if (uv.x <= 0.0 || uv.y <= 0.0 || uv.x >= 1.0 || uv.y >= 1.0) { return 2.0; }
	return (textureLod(trail_mask, uv, 0.0).r - 0.5) * 4.0;
}
