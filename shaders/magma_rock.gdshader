shader_type spatial;

// Rocha facetada do Meteoro: a frente da queda (de baixo) em brasa, as costas já escuras.
uniform vec4 rock : source_color = vec4(0.2, 0.14, 0.11, 1.0);
varying vec3 world_at;

float hash(vec3 p) {
	return fract(sin(dot(floor(p * 9.0 + 0.5), vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

uniform bool power_ink = false;

void fragment() {
	vec3 ink_normal = normalize(NORMAL);
	vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	vec3 w = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float front = clamp(dot(w, normalize(vec3(0.3, -0.9, 0.3))) * 0.65 + 0.4, 0.0, 1.0);
	float heat = smoothstep(0.25, 0.95, front + (hash(w) - 0.5) * 0.55);
	NORMAL = n;
	ALBEDO = mix(rock.rgb, vec3(0.5, 0.2, 0.05), heat);
	ROUGHNESS = 0.95;
	EMISSION = mix(vec3(0.7, 0.13, 0.01), vec3(2.6, 1.1, 0.18), heat) * heat * (0.85 + 0.15 * sin(TIME * 22.0));
	if (power_ink) {
		float facing = dot(ink_normal, VIEW);
		float d = facing * facing;
		float px = clamp(fwidth(d), 0.0001, 0.055);
		float ink = 0.83 * (1.0 - smoothstep(0.7 * px, 2.0 * px, d));
		vec3 radial = VERTEX - NODE_POSITION_VIEW;
		float depth = dot(radial, VIEW);
		ink *= 1.0 - smoothstep(0.065, 0.28, depth * depth / max(dot(radial, radial), 0.0001));
		ALBEDO = mix(ALBEDO, vec3(0.005, 0.014, 0.04), ink);
		EMISSION *= 1.0 - ink;
	}
}
