shader_type spatial;
render_mode cull_back;
// Cristal do marco de viagem: facetas com tom próprio, arestas claras e luz que sobe por dentro.
// COLOR.r = tom da faceta; COLOR.gba = distância às arestas (1 em tudo esconde a diagonal).

uniform vec4 deep : source_color = vec4(0.01, 0.13, 0.38, 1.0);
uniform vec4 bright : source_color = vec4(0.10, 0.66, 0.88, 1.0);
uniform vec4 edge : source_color = vec4(0.86, 1.0, 1.0, 1.0);
uniform float glow : hint_range(0.0, 3.0) = 0.38;

varying float tall;

void vertex() {
	tall = VERTEX.y;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float near_edge = min(COLOR.g, min(COLOR.b, COLOR.a));
	float line = 1.0 - smoothstep(0.02, 0.075, near_edge);
	float flow = 0.5 + 0.5 * sin(tall * 5.0 - TIME * 1.7 + COLOR.r * 4.0);
	vec3 body = mix(deep.rgb, bright.rgb, clamp(COLOR.r * 0.75 + tall * 0.16 + flow * 0.12, 0.0, 1.0));
	ALBEDO = mix(body, edge.rgb, line * 0.5);
	ROUGHNESS = 0.16;
	SPECULAR = 0.8;
	EMISSION = body * glow * (0.7 + flow * 0.5) + bright.rgb * rim * 0.35 + edge.rgb * line * 0.16;
}
