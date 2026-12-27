shader_type spatial;
render_mode shadows_disabled, specular_disabled;
// Poeira e lascas facetadas do vfx_pool.gd, iluminadas pelo sol e pelas luzes do jogo.
// `soft` clareia o lado da sombra (poeira deixa a luz passar).
uniform float soft = 0.0;

void fragment() {
	vec3 tone = pow(COLOR.rgb, vec3(2.2));      // a cor das cópias chega em sRGB
	ALBEDO = tone;
	ROUGHNESS = 1.0;
	EMISSION = tone * soft;
}
