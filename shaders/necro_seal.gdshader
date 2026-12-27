shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float charge : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001) / TAU + TIME / 12.0;
	float w = max(fwidth(r), 0.005);
	float outer = abs(r - 0.82);
	float arc = 1.0 - smoothstep(0.010,0.016+w,outer);
	float broken = step(0.28,fract(a*6.0)) * (1.0-smoothstep(0.006,0.012+w,abs(r-0.91)));
	vec2 rune = vec2(fract(a*12.0)-0.5, (r-0.67)*2.0);
	float glyph = 1.0-smoothstep(0.021,0.035+w,abs(abs(rune.x)+abs(rune.y)-0.18));
	float pulse = 0.5 + 0.5*cos(3.0*TAU*a);
	float ink = arc * 0.62 + broken*0.45 + glyph * (0.28+0.72*pulse);
	float halo = exp(-15.0*outer);
	ALBEDO = mix(vec3(0.023,0.8,0.59),vec3(0.42,1.0,0.9),charge) * (1.0+charge*1.8);
	ALPHA = min(1.0,(ink*(0.62+0.38*pulse)+halo*(0.16+charge*0.45))) * (1.0-smoothstep(0.94,1.0,r));
}
