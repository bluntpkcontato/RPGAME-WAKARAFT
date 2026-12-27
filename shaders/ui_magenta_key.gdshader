shader_type canvas_item;

// As placas vieram com fundo magenta de recorte (#ff00ff). A cor é removida
// na GPU para manter os PNGs originais e permitir que o mundo apareça ao redor.
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	// A borda de recorte é suavizada pelo PNG; usar só #ff00ff deixava um
	// halo rosa em volta da placa. A diferença entre vermelho/azul e verde
	// também remove os pixels intermediários da borda.
	float chroma = min(c.r, c.b) - c.g;
	float saturation = min(c.r, c.b);
	float key = smoothstep(0.045, 0.26, chroma) * smoothstep(0.16, 0.53, saturation);
	// Despill the residual pink antialiasing at the edge of the cutout.
	float spill = max(0.0, min(c.r, c.b) - c.g);
	vec3 rgb = c.rgb;
	rgb.b = max(0.0, rgb.b - spill * 0.85);
	COLOR = vec4(rgb, c.a * (1.0 - key));
}
