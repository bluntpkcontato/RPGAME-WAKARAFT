shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Vulto de luz que o herói deixa ao avançar, girar ou soltar um poder: borda acesa,
// miolo quase vazio, e ele se desfaz de baixo para cima.

uniform vec4 tint : source_color = vec4(0.4, 0.8, 1.0, 1.0);
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float swell = 0.0;      // metros que a silhueta cresce para fora
uniform float feet = 0.0;       // altura do chão no mundo
varying float tall;

void vertex() {
	VERTEX += NORMAL * swell;
	tall = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - feet;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 1.7);
	float gone = smoothstep(-0.25, 0.25, tall - (1.0 - fade) * 2.1);
	// mistura em vez de somar: cabelo e roupa em camadas estouravam num borrão branco
	ALBEDO = mix(tint.rgb * 0.85, tint.rgb * 1.5 + 0.12, rim * rim);
	ALPHA = clamp(fade * 1.3, 0.0, 1.0) * gone * tint.a * (0.07 + rim * 0.62);
}
