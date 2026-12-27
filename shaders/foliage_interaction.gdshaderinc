// Mato pisado. foliage_press guarda onde cada pé apertou o chão (m por ponto = CELL,
// repetido a cada CELL * SIZE metros): xy = para onde deitou, z = força, w = hora do passo.
// Escrito por scripts/world/foliage_interaction.gd.
global uniform sampler2D foliage_press;
global uniform float foliage_clock;
#include "res://shaders/trail_zone.gdshaderinc"
const float PRESS_CELL = 0.125;
const int PRESS_SIZE = 256;

// Quanto e para onde o mato com a raiz em root (mundo) está deitado: 0 em pé, 1 no chão.
vec2 foliage_push(vec3 root, vec3 body) {
	ivec2 cell = ivec2(floor(root.xz / PRESS_CELL)) & ivec2(PRESS_SIZE - 1);
	vec4 press = texelFetch(foliage_press, cell, 0);
	float age = foliage_clock - press.w;
	// Deita rápido, fica marcado um instante e volta devagar.
	float held = smoothstep(0.0, 0.11, age) * (1.0 - smoothstep(0.7, 3.6, age));
	vec2 push = press.xy * press.z * held;

	// As canelas só abrem passagem: raio do corpo, sem bolha em volta.
	vec2 away = root.xz - body.xz;
	float dist = length(away);
	float brush = 1.0 - smoothstep(0.10, 0.52, dist);
	brush *= 1.0 - smoothstep(0.9, 1.6, abs(root.y + 0.9 - body.y));
	push += away / max(dist, 0.06) * brush * 0.38;
	return push / max(1.0, length(push));
}

// Gira a lâmina em torno da raiz (não estica): offset = ponto - raiz, along = 0 raiz .. 1 ponta.
vec3 foliage_bend(vec3 offset, vec2 push, float along) {
	float amount = length(push);
	if (amount < 0.002) {
		return offset;
	}
	float angle = amount * 1.36 * mix(0.55, 1.0, along);
	float height = max(offset.y, 0.0);
	offset.xz += push / amount * height * sin(angle);
	offset.y = min(offset.y, 0.0) + height * cos(angle);
	return offset;
}

// Mato não nasce na terra batida: some no miolo da trilha e fica baixinho na beira.
float foliage_room(vec2 root) {
	return smoothstep(-0.30, 0.25, trail_edge(root));
}
