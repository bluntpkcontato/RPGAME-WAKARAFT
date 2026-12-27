shader_type spatial;
// Tempestade na tela inteira: lê a profundidade, acha o ponto do mundo e faz a areia correr rente a ele.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float force = 0.;
uniform float run = 0.;       // metros que o vento já andou
uniform vec3 hero = vec3(0.);
const vec2 WIND = vec2(.9404,.3401);
float h(vec2 p){ vec3 q=fract(vec3(p.xyx)*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float n(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y); }
void vertex(){ POSITION=vec4(VERTEX.xy*2.,1.,1.); }
void fragment(){
	vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,texture(depth_tex,SCREEN_UV).r,1.);
	v.xyz/=v.w;
	vec3 at=(INV_VIEW_MATRIX*vec4(v.xyz,1.)).xyz;
	vec3 ray=normalize((INV_VIEW_MATRIX*vec4(normalize(v.xyz),0.)).xyz);
	float down=max(-ray.y,.25);
	// parede não segura cobra de areia
	float flat_=smoothstep(.35,.8,abs(normalize(cross(dFdx(at),dFdy(at))).y));
	float a=0.; float bright=0.;
	// cobras de areia no chão, depois duas folhas de poeira no ar, cada uma no seu passo
	for(int k=0;k<3;k++){
		float up=float(k)*1.1;
		vec2 p=(at-ray*up/down).xz;
		vec2 w=vec2(dot(p,WIND)-run*(1.+.35*float(k)),dot(p,vec2(-WIND.y,WIND.x)));
		w.y+=sin(w.x*.21+float(k)*2.)*1.1+(n(w*.17+float(k)*9.)-.5)*5.;
		if(k==0){
			float s=n(w*vec2(.16,1.15))*.62+n(w*vec2(.42,3.1))*.38;
			float gust=smoothstep(.34,.66,n(w*.075+4.));
			float snake=smoothstep(.50,.80,s)*gust*flat_;
			a+=snake*.62; bright+=snake;
		}else{
			float s=n(w*vec2(.10,.24)+float(k)*7.)*.6+n(w*vec2(.27,.62))*.28+n(w*vec2(.8,1.7))*.12;
			a+=smoothstep(.44,.82,s)*(k==1?.42:.34);
		}
	}
	float away=smoothstep(3.,26.,length(at.xz-hero.xz));
	a=a*mix(.62,1.,away)+.10+.24*away;
	vec2 uv=SCREEN_UV-.5;
	a+=dot(uv,uv)*.35;
	ALBEDO=mix(vec3(.80,.47,.21),vec3(1.,.80,.50),clamp(bright*.9+.35,0.,1.));
	ALPHA=clamp(a,0.,.80)*smoothstep(0.,1.,force);
}
