shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color;
uniform float progress = 1.0;
uniform float fade = 1.0;
uniform float spin = 0.0;
uniform float seed = 0.0;

float line(float d, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(d));
}

// Cinco crânios marcam os setores do Exército. Os dentes e as órbitas são vazados.
float skull(vec2 q, float aa) {
	q.x = abs(q.x);
	float dome = length((q-vec2(0.0,0.16))*vec2(1.05,1.0)) - 0.72;
	float jaw = max(q.x-0.44, abs(q.y+0.50)-0.31);
	float eye = length((q-vec2(0.30,0.025))*vec2(0.98,1.15)) - 0.22;
	float nose = q.x + abs(q.y+0.28)*0.65 - 0.11;
	float tooth = max(abs(q.x-0.16)-0.05, q.y+0.53);
	return 1.0 - smoothstep(-aa,aa,max(min(dome,jaw),-min(eye,min(nose,tooth))));
}

void fragment() {
	vec2 p = (UV*2.0-1.0)/max(0.05,progress);
	float r = length(p);
	float aa = max(0.001,fwidth(r));
	float a = atan(p.y,p.x+0.00001)/TAU;
	float turn = a + TIME * spin * 0.048;
	float beat = 0.72 + 0.28*sin(10.0*PI*turn + seed);
	float border = min(abs(r-0.916),abs(r-0.75));
	float ink = 0.72*line(border,0.004,aa);
	ink += step(0.18,fract(turn*15.0)) * line(r-0.947,0.006,aa);
	float sector = fract(a*5.0+0.5)-0.5;
	vec2 sigil = vec2(sector*1.05,r-0.832);
	ink += skull(sigil/0.082,aa*8.0);
	vec2 glyph = vec2((fract(a*40.0+0.5)-0.5)*0.13,r-0.832);
	float diamond = abs(glyph.x)*1.45 + abs(glyph.y);
	float stem = max(abs(glyph.x),abs(glyph.y)-0.056);
	ink += step(0.09,abs(sector)) * (line(diamond-0.041,0.004,aa) + 0.52*line(stem,0.002,aa));
	float spoke = abs(fract(turn*5.0+0.5)-0.5);
	float star = abs(r*cos(spoke*TAU/5.0)-0.358);
	ink += 0.42*line(star,0.004,aa) + 0.46*line(r-0.448,0.005,aa);
	ink += 0.32*line(r-0.26,0.006,aa);
	float haze = exp(-26.0*border)*0.32 + 0.15*exp(-16.0*star);
	float mask = 1.0-smoothstep(0.95,1.0,r);
	ALBEDO = mix(vec3(0.004,0.032,0.036),color.rgb*(1.18+beat*0.5),min(1.0,ink+haze));
	ALPHA = min(0.95,0.20+ink*beat+haze)*fade*color.a*mask;
}
