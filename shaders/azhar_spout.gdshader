shader_type spatial;
// Água no ar: jato e cortina. UV.x = largura 0..1, UV.y = metros percorridos, COLOR.r = quanto já virou espuma.
render_mode cull_disabled, blend_mix, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx;
uniform float speed = 2.6;
uniform float threads = 5.;
uniform float solid = .5;
float h(vec2 q){ return fract(sin(dot(q,vec2(41.3,289.1)))*4758.5453); }
float n(vec2 q){ vec2 i=floor(q),f=fract(q); f=f*f*(3.-2.*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
void vertex(){
	VERTEX+=NORMAL*(n(vec2(UV.x*4.,UV.y*5.-TIME*speed*4.))-.5)*.05*COLOR.r;
}
void fragment(){
	float run=UV.y-TIME*speed;
	float s=n(vec2(UV.x*threads*2.,run*3.))*.6+n(vec2(UV.x*threads*5.,run*7.))*.4;
	float white=clamp(smoothstep(.48,.78,s)+COLOR.r*.55,0.,1.);
	ALBEDO=mix(vec3(.30,.78,.88),vec3(.95,1.,1.),white);
	ALPHA=clamp(solid+s*.75-COLOR.r*.35+white*.25,0.,.95)*COLOR.a;
	EMISSION=ALBEDO*.12;
	ROUGHNESS=mix(.08,.5,white);
}
