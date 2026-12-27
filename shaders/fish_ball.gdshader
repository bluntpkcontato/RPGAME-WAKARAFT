shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Cardume de mar aberto girando em bola. Tudo é calculado aqui: o script só move o nó do cardume,
// então 70 peixes custam o mesmo que um. INSTANCE_CUSTOM = (fase, raio, altura, tamanho), 0..1.
uniform sampler2D skin : source_color, filter_linear_mipmap;
instance uniform vec4 threat = vec4(0.0);     // xyz = predador (no espaço do nó), w = susto 0..1

vec3 place(float phase, float ring, float tall, float t) {
	float r = mix(0.7, 3.4, sqrt(ring)) * (1.0 + 0.16 * sin(t * 0.55 + phase * 19.0));
	float a = phase * TAU + t * 2.3 / (r + 0.8);
	return vec3(cos(a) * r, (tall - 0.5) * 2.3 + sin(t * 0.8 + phase * 31.0) * 0.22, sin(a) * r * 0.72);
}

vec3 scatter(vec3 at) {
	vec3 away = at - threat.xyz;
	float push = threat.w * exp(-dot(away, away) / 9.0);
	return at + normalize(away + vec3(0.001, 0.0, 0.0)) * vec3(1.0, 0.45, 1.0) * push * 3.0;
}

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	vec3 at = scatter(place(c.x, c.y, c.z, TIME));
	vec3 then = scatter(place(c.x, c.y, c.z, TIME + 0.12));
	vec3 f = normalize(then - at + vec3(0.0001, 0.0, 0.0));
	vec3 right = normalize(cross(f, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(right, f);
	vec3 v = VERTEX * mix(0.45, 0.72, c.w);
	v.x += sin(TIME * (11.0 + threat.w * 12.0) + c.x * 40.0 - VERTEX.z * 6.0) * 0.08 * smoothstep(-0.1, 0.55, VERTEX.z);
	VERTEX = at + right * v.x + up * v.y - f * v.z;
	NORMAL = normalize(right * NORMAL.x + up * NORMAL.y - f * NORMAL.z);
}

void fragment() {
	vec3 tone = texture(skin, UV).rgb;
	ALBEDO = tone;
	ROUGHNESS = 0.8;
	BACKLIGHT = tone * 0.25;
}
