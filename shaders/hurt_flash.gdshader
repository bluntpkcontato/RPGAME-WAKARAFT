shader_type canvas_item;
render_mode blend_mix, unshaded;
// Golpe levado: as bordas da tela fecham em vermelho, mais forte do lado de onde ele veio.
// O meio fica limpo para dar para reagir.

uniform vec4 tint : source_color = vec4(0.62, 0.03, 0.02, 1.0);
uniform float amount = 0.0;
uniform vec2 from_side = vec2(0.0);   // na tela, y para baixo; zero = de todo lado

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float edge = smoothstep(0.62, 1.35, length(p));
	float side = smoothstep(0.45, 1.05, dot(p, from_side)) * step(0.01, length(from_side));
	COLOR = vec4(tint.rgb, clamp(edge * 0.55 + side * 0.75, 0.0, 1.0) * amount);
}
