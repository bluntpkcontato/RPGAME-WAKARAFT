shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform float awake=1.;
void fragment(){
	vec2 p=UV*2.-1.;
	float t=TIME*.65;
	float a=atan(p.y,p.x);
	float d=length(p);
	float u=d+.02*sin(a*6.+t*3.)+.016*cos(a*11.-t);
	float ring=smoothstep(.77,.8,u)-smoothstep(.82,.845,u);
	float sparks=pow(.5+.5*cos(24.*a+t),9.)*smoothstep(.6,.76,d);
	float spiral=pow(.5+.5*cos(21.*u+3.*a+3.*t),5.);
	float glow=exp(-8.*abs(.8-u));
	ALBEDO=mix(vec3(.005,.135,.19),vec3(1.,.45,.04),smoothstep(.51,.84,d))*(.6+1.32*spiral+glow*1.72)+vec3(2.,1.8,.88)*(ring+sparks+.8*exp(-9.*d));
	// adormecido: vidro fosco de areia parada
	ALBEDO=mix(vec3(.30,.19,.10)*(.55+.45*glow+.12*sin(d*22.+a*3.)),ALBEDO,awake);
	ALPHA=(1.-smoothstep(.88,1.,d))*(.94+.06*glow);
}
