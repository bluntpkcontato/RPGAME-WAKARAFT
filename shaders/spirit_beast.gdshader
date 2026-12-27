shader_type spatial;
// Corpo das formas do Druida: pintura jade, marcas que pulsam (alfa da textura = quanto
// acende), luz correndo do focinho à cauda e borda espiritual.
render_mode diffuse_toon, specular_disabled, cull_disabled;
stencil_mode write, 2;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float gain = 0.78;
uniform vec4 spirit : source_color = vec4(0.25, 1.0, 0.6, 1.0);
uniform float glow = 1.5;
uniform float edge = 0.55;       // luz na borda; pena e pelo soltos pedem menos
uniform vec4 flash : source_color = vec4(1.0, 1.0, 1.0, 0.0);

varying vec3 body;

void vertex() {
	body = VERTEX;
}

void fragment() {
	vec4 tex = texture(paint, UV);
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 3.0);
	float wave = 0.72 + 0.28 * sin(TIME * 2.4 - body.z * 4.0);
	float run = smoothstep(0.86, 1.0, sin(TIME * 1.9 + body.z * 2.6 + body.y * 1.2));
	ALBEDO = mix(tex.rgb * gain, flash.rgb, flash.a);
	ROUGHNESS = 0.9;
	EMISSION = spirit.rgb * (tex.a * glow * wave + run * 0.16 + rim * edge) + flash.rgb * flash.a * 0.8;
}
