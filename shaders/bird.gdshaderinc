// Pose dos pássaros de ambiente (malhas de tools/blender/birds.py), sem esqueleto.
// UV.x diz a peça (0 corpo, 1 asa, 2 cabeça, 3 perna) e UV.y o peso; as juntas vêm de birds.json.
// INSTANCE_CUSTOM voando:  x ângulo da asa, y dobra do punho, z asa recolhida, w pernas para fora.
// INSTANCE_CUSTOM pousado: x giro da cabeça, y passada, z bicada (0..1), w sono (0..1).
uniform bool flying = false;
uniform vec2 shoulder = vec2(0.08, 0.04);   // (lado, altura)
uniform float wrist = 0.4;
uniform vec2 neck = vec2(0.0);              // (para a frente, altura)
uniform vec2 hip = vec2(0.0);

vec2 spin(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Gira no plano (frente, altura); positivo levanta o bico.
void nod(inout vec3 v, inout vec3 n, vec2 pivot, float a) {
	vec2 p = spin(vec2(-v.z - pivot.x, v.y - pivot.y), a) + pivot;
	v = vec3(v.x, p.y, -p.x);
	vec2 q = spin(vec2(-n.z, n.y), a);
	n = vec3(n.x, q.y, -q.x);
}

void bird_pose(inout vec3 v, inout vec3 n, vec2 uv, vec4 c) {
	int part = int(uv.x * 4.0);
	float w = uv.y;
	if (flying) {
		if (part == 1) {
			float side = v.x < 0.0 ? -1.0 : 1.0;
			v.x *= side;
			n.x *= side;
			float outer = smoothstep(wrist * 0.86, wrist * 1.16, v.x);
			// Recolhida: a mão da asa fecha para trás, como na subida da batida.
			vec2 h = spin(vec2(v.x - wrist, v.z), c.z * outer);
			v.xz = vec2(wrist + h.x, h.y);
			vec2 o = spin(vec2(v.x - wrist, v.y - shoulder.y), c.y * outer);
			vec2 i = spin(vec2(wrist - shoulder.x + o.x, o.y), c.x);
			v.xy = shoulder + i;
			n.xy = spin(n.xy, c.x + c.y * outer);
			v.x *= side;
			n.x *= side;
		} else if (part == 3) {
			nod(v, n, hip, -1.45 * (1.0 - c.w));
			// Recolhidas: encolhem para dentro das penas da barriga.
			v.zy = mix(v.zy, vec2(-hip.x + 0.02, hip.y + 0.03), 0.5 * (1.0 - c.w));
		}
		return;
	}
	if (part == 3) {
		float side = v.x < 0.0 ? -1.0 : 1.0;
		nod(v, n, hip, c.y * side * smoothstep(hip.y, hip.y * 0.5, v.y));
		v.y *= 1.0 - 0.62 * c.w;
		return;
	}
	if (part == 2) {
		float a = c.x * w;
		v.xz = spin(vec2(v.x, v.z + neck.x), a) - vec2(0.0, neck.x);
		n.xz = spin(n.xz, a);
		nod(v, n, neck, (-1.05 * c.z - 0.25 * c.w) * w);
		v.y -= hip.y * 0.34 * c.w * w;
		v.z += hip.y * 0.22 * c.w * w;
	}
	nod(v, n, hip, -0.62 * c.z + 0.10 * c.w);
	v.xz *= 1.0 + 0.09 * c.w;
	v.y -= hip.y * 0.62 * c.w;
}
