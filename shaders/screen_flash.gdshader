shader_type canvas_item;
render_mode blend_add;
// Clarão de impacto nas bordas da tela (e um leve miolo): dá peso aos poderes
// grandes sem esconder o que acontece no centro.

uniform vec4 tint : source_color = vec4(1.0);
uniform float amount = 0.0;

void fragment() {
	float r = length(UV - vec2(0.5)) * 1.45;
	float edge = smoothstep(0.3, 1.0, r);
	float core = (1.0 - smoothstep(0.0, 0.55, r)) * 0.22;
	COLOR = vec4(tint.rgb * (edge * 0.85 + core) * amount, 1.0);
}
