shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

// Cilindro aberto. As labaredas sobem por fora do corpo e se desfazem no ar.
instance uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform vec3 soul : source_color = vec3(0.19, 1.0, 0.74);
uniform float spin = 1.0;

void vertex() {
	float h = VERTEX.y + 0.5;
	float a = TAU * UV.x;
	float wake = smoothstep(0.0, 0.2, phase);
	float sweep = spin * (h * 1.6 - phase * 2.8);
	float r = 0.54 + 0.44 * wake + h * (0.08 * sin(a*5.0 + phase*6.0) - 0.28);
	VERTEX.xz = mat2(vec2(cos(sweep), sin(sweep)), vec2(-sin(sweep),cos(sweep))) * VERTEX.xz * r;
	VERTEX.y = h * (0.18 + 0.82 * smoothstep(0.0, 0.41, phase)) - 0.5;
}

void fragment() {
	float h = 1.0 - UV.y;
	float a = UV.x * TAU;
	float t = phase * 7.0;
	float f = a + 0.06 * sin(6.0*a - h*8.0 + t) + 0.035 * sin(11.0*a + 13.0*h - t);
	float folds = 0.50 + 0.25*sin(f*7.0 + t) + 0.15*sin(f*15.0 - t) + 0.10*cos(f*31.0 + t);
	float tail = 1.0 - smoothstep(0.0, 0.16 + folds*0.82, h);
	float silk = pow(folds, 3.0) * 1.8 * tail;
	float filament = abs(fract(UV.x*3.0 - h + 0.42*phase + 0.04*sin(a*4.0)) - 0.5);
	float stroke = (1.0 - smoothstep(0.0,0.042,filament)) * (1.0-h);
	float light = silk + stroke + 0.48*exp(-12.0*h);
	float fade = smoothstep(0.0,0.11,phase) * (1.0 - smoothstep(0.32,1.0,phase));
	ALBEDO = mix(soul,vec3(0.78,1.0,0.96),stroke*0.78) * 2.4;
	ALPHA = min(light * 0.82,1.0) * fade;
}
