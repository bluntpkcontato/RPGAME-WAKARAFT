// Copas que se abrem sobre os inimigos: durante o combate o monstro nunca fica
// escondido atrás de uma árvore. Os globais threat_0..3 guardam (xyz = peito do
// inimigo, w = raio do buraco; 0 = livre) e são atualizados pela câmera.
global uniform vec4 threat_0;
global uniform vec4 threat_1;
global uniform vec4 threat_2;
global uniform vec4 threat_3;

float threat_one(vec4 threat, mat4 view_matrix, vec3 vertex_view) {
	if (threat.w <= 0.0) {
		return 0.0;
	}
	vec3 f = (view_matrix * vec4(threat.xyz, 1.0)).xyz;
	// Só o que está entre a câmera e o inimigo e em volta dele na tela.
	float in_front = step(0.35, vertex_view.z - f.z);
	float near = 1.0 - smoothstep(threat.w * 0.55, threat.w, length(vertex_view.xy - f.xy));
	return in_front * near;
}

// 0..1: quão transparente a copa deve ficar neste fragmento por causa dos inimigos.
float threat_mask(mat4 view_matrix, vec3 vertex_view) {
	return max(max(threat_one(threat_0, view_matrix, vertex_view), threat_one(threat_1, view_matrix, vertex_view)),
		max(threat_one(threat_2, view_matrix, vertex_view), threat_one(threat_3, view_matrix, vertex_view)));
}
