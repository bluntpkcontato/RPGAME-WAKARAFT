shader_type spatial;
render_mode diffuse_burley, specular_disabled;
varying vec3 world;
float hash(vec2 p){
	vec3 p3=fract(vec3(p.xyx)*0.1031);
	p3+=dot(p3,p3.yzx+33.33);
	return fract((p3.x+p3.y)*p3.z);
}
float noise2(vec2 p){
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	vec2 a=floor(p);
	return mix(mix(hash(a),hash(a+vec2(1.,0.)),f.x),mix(hash(a+vec2(0.,1.)),hash(a+1.),f.x),f.y);
}
void vertex(){ world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
	vec2 p=world.xz;
	float cloud=noise2(p*.17);
	float grain=noise2(p*6.);
	float w=dot(p,vec2(6.1,3.9))+cloud*16.+noise2(p*.45)*3.;
	float ripple=pow(0.5+0.5*sin(w),4.);
	vec3 sand=mix(vec3(.65,.245,.084),vec3(1.,.65,.286),clamp(.36+world.y*.072+cloud*.22,0.,1.));
	sand*=1.+(grain-.5)*.14+(ripple-.35)*.159+(.5-noise2(p*.65))*.07;
	vec2 gust=p*vec2(.28,1.85)-vec2(TIME*.92,TIME*.26);
	float drift=smoothstep(.58,.91,noise2(gust+cloud))*smoothstep(.46,.82,noise2(gust*.31));
	sand+=vec3(.144,.104,.077)*drift;
	float trail=smoothstep(.21,.88,COLOR.r+grain*.24);
	sand=mix(sand,vec3(.73,.359,.153)*(.9+.22*grain+.07*cloud),trail*.84);
	sand=mix(sand,mix(vec3(.196,.33,.09),vec3(.52,.605,.14),grain),smoothstep(.42,.86,COLOR.g+cloud*.28+grain*.19));
	sand=mix(sand,vec3(.45,.29,.128),COLOR.b);
	ALBEDO=sand;
	ROUGHNESS=.94;
}
