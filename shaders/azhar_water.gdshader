shader_type spatial;
render_mode cull_disabled, diffuse_burley;
varying vec2 p;
void vertex(){ p=VERTEX.xz; }
void fragment(){
	float dist=length(p/vec2(12.,8.));
	float t=TIME*1.3;
	float waves=sin(p.y*11.+sin(p.x*2.1+t)*1.5+t)+sin(p.x*3.6+t*1.2+p.y*4.)+.6*cos(p.y*18.-t);
	vec3 c=mix(vec3(.008,.145,.228),vec3(.034,.68,.58),smoothstep(.14,.96,dist+.014*waves));
	c+=vec3(.42,.72,.66)*smoothstep(2.04,2.48,waves);
	c+=vec3(.24,.56,.5)*smoothstep(.84,.93,dist+.023*waves);
	ALBEDO=c;
	ROUGHNESS=.36;
	EMISSION=c*.14;
}
