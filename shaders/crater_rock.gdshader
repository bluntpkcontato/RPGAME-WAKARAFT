shader_type spatial;
render_mode cull_back, shadows_disabled;
// Chão que um poder arrebentou: placas de terra ou gelo com a luz da cena, brasa só nas
// frestas, forte no meio e esfriando com o tempo. No fim se esfarela em vez de encolher.

uniform vec4 rock : source_color = vec4(0.36, 0.3, 0.24, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.6, 0.15, 1.0);
uniform float heat : hint_range(0.0, 1.0) = 1.0;
uniform float crumble : hint_range(0.0, 1.0) = 0.0;
varying vec3 at;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() { at = VERTEX; }

void fragment() {
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = n;
	float grain = noise(at.xz * 9.0 + at.y * 5.0);
	if (crumble > 0.001 && grain * 0.7 + noise(at.xz * 23.0) * 0.3 < crumble * 1.05) { discard; }
	float up = clamp(dot((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz, vec3(0.0, 1.0, 0.0)), 0.0, 1.0);
	ALBEDO = rock.rgb * mix(0.55, 1.12, up) * (0.82 + grain * 0.32);
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	float seam = 1.0 - smoothstep(0.0, 0.085, abs(noise(at.xz * 4.2 + 7.0) - 0.5));
	float core = 1.0 - smoothstep(0.15, 1.0, length(at.xz));
	EMISSION = hot.rgb * (seam * (0.25 + core) * 2.1 + core * core * 0.35) * heat * heat;
}
