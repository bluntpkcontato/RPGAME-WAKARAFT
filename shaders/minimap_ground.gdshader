shader_type canvas_item;
// Fundo do minimapa: a foto do mundo (ou a planta da caverna) recortada num
// círculo macio, girada com a câmera, com a luz da hora do dia.

uniform sampler2D ground : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 area;          // retângulo da foto no mundo: x, z, largura, altura (m)
uniform vec2 focus;         // herói (x, z)
uniform vec2 right_dir;     // direita da câmera no chão
uniform vec2 forward_dir;   // frente da câmera no chão
uniform float reach = 52.0; // metros do centro à borda
uniform vec4 void_color : source_color = vec4(0.17, 0.21, 0.16, 1.0);
uniform float soften = 0.0; // negativo: mais nítido
uniform float night = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec2 world = focus + right_dir * p.x * reach - forward_dir * p.y * reach;
	vec2 uv = (world - area.xy) / area.zw;
	vec4 photo = texture(ground, uv, soften);
	// A beirada da foto é transparente: o que falta é a cor de fora do mundo.
	vec3 c = mix(void_color.rgb, photo.rgb, photo.a);
	vec2 off = max(-uv, uv - 1.0) * area.zw;
	c = mix(c, void_color.rgb, smoothstep(0.0, 6.0, max(off.x, off.y)));
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(grey), c, 1.06);
	// Noite azulada, mas ainda legível.
	c *= mix(vec3(1.0), vec3(0.50, 0.60, 0.82), night);
	// Sombra leve na beira: dá profundidade e destaca os avisos da borda.
	c *= 1.0 - 0.38 * smoothstep(0.74, 1.0, r);
	float aa = fwidth(r);
	COLOR = vec4(c, 1.0 - smoothstep(1.0 - aa, 1.0, r));
}
