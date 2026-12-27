shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Algas (balançam pela altura), corais (rígidos ou leque suave) e peixes (onda lateral na cauda).
// Cor por vértice x cor da instância (MultiMesh).
uniform bool fish = false;
uniform float sway = 0.22;
// Peixe com textura própria: a cor da instância vira só variação de claro/escuro, e
// INSTANCE_CUSTOM.y gira a matiz do cardume (0 = cor da arte), sem mexer no branco e no preto.
uniform bool painted = false;
uniform sampler2D skin : source_color, filter_linear_mipmap;
varying flat vec2 look;

vec3 turn_hue(vec3 c, float turn) {
	vec3 k = vec3(0.57735);
	float a = turn * TAU;
	return max(c * cos(a) + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - cos(a)), vec3(0.0));
}

void vertex() {
	look = vec2(1.0, 0.0);
	if (painted) {
		look = vec2(clamp(dot(COLOR.rgb, vec3(0.3333)), 0.8, 1.15), INSTANCE_CUSTOM.y);
	}
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (fish) {
		// Natação carangiforme: cabeça (-Z) firme, onda lateral cresce até a cauda (+Z).
		float tail = smoothstep(-0.12, 0.52, VERTEX.z);
		VERTEX.x += sin(TIME * 10.5 + INSTANCE_CUSTOM.x * TAU - VERTEX.z * 6.5) * 0.14 * tail;
	} else if (sway > 0.001) {
		VERTEX.x += sin(TIME * 1.3 + at.x * 0.9 + at.z * 0.7 + VERTEX.y * 2.0) * sway * VERTEX.y * VERTEX.y;
	}
}

void fragment() {
	vec3 tone = painted ? turn_hue(texture(skin, UV).rgb, look.y) * look.x : COLOR.rgb;
	ALBEDO = tone;
	ROUGHNESS = 0.92;
	BACKLIGHT = tone * 0.25;
}
