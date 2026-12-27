shader_type spatial;
// Aura constante da transformação: labaredas de espírito subindo em volta da silhueta.
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

uniform vec4 spirit : source_color = vec4(0.22, 0.95, 0.55, 1.0);
uniform float strength = 0.55;
uniform float reach = 0.10;      // metros no mundo

varying vec3 world;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_way = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float lick = noise(at * 4.5 - vec3(0.0, TIME * 2.6, 0.0));
	at += out_way * reach * (0.35 + lick) + vec3(0.0, reach * lick * lick * 2.2 * max(out_way.y + 0.35, 0.0), 0.0);
	world = at;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
}

void fragment() {
	float edge = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.7);
	float lick = noise(world * 5.5 - vec3(0.0, TIME * 3.1, 0.0));
	float shade = smoothstep(0.38, 0.72, edge * 0.75 + lick * 0.45);
	shade = floor(shade * 3.0 + 0.4) / 3.0;      // degraus, como o resto dos efeitos
	ALBEDO = mix(spirit.rgb, vec3(0.85, 1.0, 0.92), shade * lick * 0.5);
	ALPHA = shade * strength;
}
