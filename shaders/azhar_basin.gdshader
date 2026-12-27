shader_type spatial;
// Espelho d'água da fonte: azulejo no fundo, anéis onde cada jato bate, espuma e brilho.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float jets = 8.;
uniform float ring = 1.55;
uniform float rim = 2.0;
varying vec2 p;
void vertex(){ p=VERTEX.xz; }
float drops(vec2 q,float t){
	float h=0.;
	for(int i=0;i<int(jets);i++){
		float a=TAU*(float(i)+.5)/jets;
		float d=length(q-vec2(cos(a),sin(a))*ring);
		h+=sin(d*30.-t*9.+float(i))*exp(-d*3.6);
	}
	return h;
}
void fragment(){
	float t=TIME;
	float h=drops(p,t);
	float hx=drops(p+vec2(.03,0.),t)-h;
	float hy=drops(p+vec2(0.,.03),t)-h;
	vec2 bend=vec2(hx,hy)*.09;
	vec2 q=p+bend;
	float r=length(q); float a=atan(q.y,q.x);
	// azulejo do fundo, torcido pela onda
	float star=step(.5,fract(a/TAU*16.+floor(r*3.2)*.5));
	vec3 tile=mix(vec3(.02,.30,.42),vec3(.05,.52,.55),star);
	tile=mix(tile,vec3(.95,.62,.20),smoothstep(.06,.0,abs(fract(r*1.6)-.5))*.5);
	vec3 c=mix(tile,vec3(.03,.42,.50),.42);
	float foam=0.;
	for(int i=0;i<int(jets);i++){
		float b=TAU*(float(i)+.5)/jets;
		float d=length(p-vec2(cos(b),sin(b))*ring);
		foam=max(foam,smoothstep(.24,.05,d+.045*sin(atan(p.y-sin(b)*ring,p.x-cos(b)*ring)*5.+t*6.)));
	}
	foam=max(foam,smoothstep(.10,.0,rim-length(p)+.03*sin(a*22.+t*2.4))*.65);
	c+=vec3(.55,.80,.80)*smoothstep(.55,1.1,h)*.55;
	c=mix(c,vec3(.90,.98,1.),clamp(foam,0.,1.)*.88);
	ALBEDO=c;
	EMISSION=c*.10;
	ROUGHNESS=mix(.10,.6,foam);
	SPECULAR=.6;
	NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(-hx*1.6,0.,-hy*1.6,0.)).xyz);
}
