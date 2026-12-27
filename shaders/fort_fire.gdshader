shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, cull_disabled;
// Fogueira de braseiro (cave_fort.gd): folha virada para a câmera com línguas que sobem,
// se partem e soltam farrapos. INSTANCE_CUSTOM = (fase, largura, altura, tipo): 0 chama, 1 clarão.
#include "res://shaders/fire_ramp.gdshaderinc"
varying float phase;
varying float halo;

void vertex() {
	phase = INSTANCE_CUSTOM.x * 37.0;
	halo = INSTANCE_CUSTOM.w;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	// Em pé, mas meio deitada para a câmera: vista de cima a chama não achata.
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[1].xyz, halo > 0.5 ? 1.0 : 0.55));
	vec3 heart = MODEL_MATRIX[3].xyz;
	vec3 at = heart + right * VERTEX.x * INSTANCE_CUSTOM.y + up * (VERTEX.y + 0.5 - 0.5 * halo) * INSTANCE_CUSTOM.z;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

float field(vec2 p, float t) {
	return fire_noise(vec3(p.x, p.y - t, phase)) * 0.62 + fire_noise(vec3(p.x * 2.1 + 7.0, p.y * 2.0 - t * 1.7, phase + 3.0)) * 0.38;
}

void fragment() {
	if (halo > 0.5) {
		float d = length(UV - 0.5) * 2.0;
		float beat = 0.88 + 0.12 * fire_noise(vec3(TIME * 5.0, phase, 1.0));
		float g = pow(max(0.0, 1.0 - d), 2.4) * 0.17 * beat;
		ALBEDO = vec3(1.0, 0.36, 0.07) * g;
		ALPHA = 0.0;
	} else {
		float y = 1.0 - UV.y;
		float x = (UV.x - 0.5) * 2.0;
		float t = TIME;
		// O corpo todo serpenteia, cada vez mais para cima.
		x += (fire_noise(vec3(phase, y * 2.2 - t * 1.9, 5.0)) - 0.5) * 1.15 * y;
		x += sin(y * 7.0 - t * 6.0 + phase) * 0.07 * y;
		float wide = 0.92 * pow(max(0.0, 1.0 - y), 0.62) * (0.55 + 0.45 * smoothstep(0.0, 0.16, y));
		float n = field(vec2(x * 2.3, y * 2.7), t * 2.5);
		float body = 1.0 - abs(x) / max(wide, 0.001);
		// Três línguas: as laterais morrem cedo, a do meio vai até o topo.
		float comb = 0.5 + 0.5 * cos(x * 9.5 + sin(t * 2.3 + phase) * 1.1);
		float flame = body + (n - 0.52) * (0.9 + 2.1 * y) - (1.0 - comb) * 1.15 * smoothstep(0.10, 0.62, y);
		flame -= smoothstep(0.55, 1.0, y) * 2.2;   // afina até sumir, sem topo cortado
		float mask = smoothstep(0.02, 0.10, flame);
		float hot = clamp(flame * 1.25 - y * 0.62 + 0.10, 0.0, 1.0);
		// Degraus de cor com passagem curta, como pintura.
		vec3 c = vec3(0.62, 0.085, 0.004);
		c = mix(c, vec3(1.05, 0.27, 0.006), smoothstep(0.06, 0.13, hot));
		c = mix(c, vec3(1.35, 0.60, 0.03), smoothstep(0.24, 0.33, hot));
		c = mix(c, vec3(1.45, 0.92, 0.12), smoothstep(0.50, 0.62, hot));
		c = mix(c, vec3(1.7, 1.30, 0.42), smoothstep(0.88, 1.0, hot));
		float a = mask * mix(0.72, 0.95, smoothstep(0.1, 0.4, hot)) * smoothstep(0.0, 0.05, y);
		ALBEDO = c * a;
		ALPHA = a * 0.85;
	}
}
