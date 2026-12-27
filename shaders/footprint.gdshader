shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert, specular_disabled;

// Pegada: marca funda no chão com a borda erguida de um lado, que some com o tempo.
// INSTANCE_CUSTOM: x = hora em que nasceu, y = duração, z = força, w = tipo (0 bota, 1 pata, 2 garra).
// COLOR (instância) = cor da terra remexida; o lado do pé vem espelhado na matriz.
global uniform float foliage_clock;
varying flat vec4 info;
varying flat vec4 soil;

void vertex() {
	info = INSTANCE_CUSTOM;
	soil = COLOR;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz *= 1.0 - 0.13 / max(length(view.xyz), 1.0);
	POSITION = PROJECTION_MATRIX * view;
}

float ellipse(vec2 p, vec2 at, vec2 size) {
	return (length((p - at) / size) - 1.0) * min(size.x, size.y);
}

// Distância até a marca, em meias-larguras do quadro; negativa = dentro. Frente = -y.
float mark(vec2 p, float kind) {
	if (kind > 4.5) {
		p.x += 0.31 * p.y;
		return min(ellipse(p,vec2(-0.18,-0.4),vec2(.122,.31)),min(ellipse(p,vec2(.08,0),vec2(.16,.34)),ellipse(p,vec2(-.15,.5),vec2(.135,.28))));
	}
	if (kind > 3.5) {
		float groove=abs(p.x) - .61 + .054*sin(8.*p.y);
		return max(abs(p.y)-.88, min(max(groove,-.078+.05*cos(20.*p.x)),abs(groove-.13)-.052));
	}
	if (kind > 2.5) {
		p.x=abs(p.x);
		return min(ellipse(p,vec2(.24,-.27),vec2(.216,.52)),ellipse(p,vec2(.0,.32),vec2(.44,.423)));
	}
	if (kind < 0.5) {      // bota: sola, arco e salto
		float sole = ellipse(p, vec2(0.04, -0.34), vec2(0.42, 0.50));
		float heel = ellipse(p, vec2(-0.02, 0.56), vec2(0.32, 0.32));
		return min(sole, heel);
	}
	if (kind < 1.5) {      // pata: almofada e quatro dedos
		float pad = ellipse(p, vec2(0.0, 0.28), vec2(0.42, 0.36));
		float toes = min(ellipse(p, vec2(-0.52, -0.16), vec2(0.17, 0.25)), ellipse(p, vec2(0.52, -0.16), vec2(0.17, 0.25)));
		toes = min(toes, min(ellipse(p, vec2(-0.20, -0.50), vec2(0.17, 0.27)), ellipse(p, vec2(0.20, -0.50), vec2(0.17, 0.27))));
		return min(pad, toes);
	}
	float base = ellipse(p, vec2(0.0, 0.34), vec2(0.40, 0.42));
	float claws = ellipse(p, vec2(0.0, -0.42), vec2(0.15, 0.46));
	claws = min(claws, ellipse(p + vec2(0.44, 0.0) + vec2(p.y * -0.35, 0.0), vec2(0.0, -0.26), vec2(0.14, 0.42)));
	claws = min(claws, ellipse(p - vec2(0.44, 0.0) + vec2(p.y * 0.35, 0.0), vec2(0.0, -0.26), vec2(0.14, 0.42)));
	return min(base, claws);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float age = foliage_clock - info.x;
	float life = smoothstep(0.0, 0.14, age) * (1.0 - smoothstep(info.y * 0.45, info.y, age));
	float d = mark(p, info.w);
	float soft = max(fwidth(d), 0.09);
	float inside = 1.0 - smoothstep(-soft, soft * 0.6, d);
	// Terra empurrada para fora: um filete claro no lado que pega o sol.
	float rim = smoothstep(-soft * 0.3, soft * 0.6, d) * (1.0 - smoothstep(soft * 0.6, soft * 2.4, d)) * smoothstep(-0.2, 0.7, dot(normalize(p + 0.0001), vec2(0.6, 0.8)));
	ALBEDO = mix(soil.rgb * 1.25, soil.rgb * 0.34, inside);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);   // a marca espelhada viraria a luz
	ROUGHNESS = 1.0;
	ALPHA = clamp(inside + rim * 0.26, 0.0, 1.0) * info.z * life;
	if (info.w > 3.5 && info.w < 4.5) {
		// Verme sob a areia: sulco macio com as bordas empurradas, emendado de uma marca na outra.
		float x = p.x + 0.05 * sin(p.y * 3.0);
		float trough = 1.0 - smoothstep(0.10, 0.62, abs(x));
		float ridge = exp(-pow((abs(x) - 0.70) / 0.13, 2.0));
		float ends = 1.0 - smoothstep(0.25, 1.0, abs(p.y));
		ALBEDO = mix(soil.rgb * 0.66, soil.rgb * 1.45, ridge / max(ridge + trough, 0.001));
		ALPHA = clamp(trough * 0.30 + ridge * 0.34, 0.0, 1.0) * ends * info.z * life;
	}
}
