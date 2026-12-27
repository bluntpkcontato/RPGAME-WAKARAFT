shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

// Mato rasteiro (capim, samambaias, flores, moitas baixas): vento, lâminas que
// dobram na raiz quando alguém pisa e cor que nasce do chão.
// UV2 = raiz da lâmina na malha (meadow_mesh.gd); sem UV2, a planta dobra inteira.
global uniform vec3 occlusion_focus;
#include "res://shaders/foliage_interaction.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness_value : hint_range(0.0, 1.0) = 0.86;
uniform float wind_strength : hint_range(0.0, 0.25) = 0.065;
uniform float bend_strength : hint_range(0.0, 1.0) = 0.42;

varying float v_tip;
varying float v_patch;

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float patch_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 1.0)).xyz;
	float tip = smoothstep(0.02, 0.42, VERTEX.y);
	v_tip = tip;
	v_patch = patch_noise(root.xz * 0.22);

	// Rajadas largas que atravessam o campo + tremor fino.
	float gust = sin(TIME * 1.45 + root.x * 0.38 + root.z * 0.27);
	float flutter = sin(TIME * 3.10 + root.x * 1.4 - root.z * 1.1);
	vec3 offset = (world_pos - root) * foliage_room(root.xz);
	offset.x += (gust * 0.72 + flutter * 0.28) * wind_strength * tip;
	offset.z += (gust * 0.36 - flutter * 0.22) * wind_strength * tip;

	// bend_strength 0.42 = capim comum; moitas duras cedem menos.
	vec2 push = foliage_push(root, occlusion_focus) * min(1.0, bend_strength / 0.42);
	offset = foliage_bend(offset, push, tip);

	mat3 inv_model = inverse(mat3(MODEL_MATRIX));
	VERTEX += inv_model * (root + offset - world_pos);

	// Normal quase para cima: o mato recebe a mesma luz do chão.
	vec3 up_local = normalize(inv_model * vec3(0.0, 1.0, 0.0));
	NORMAL = normalize(mix(NORMAL, up_local, 0.72));
}

void fragment() {
	// Os dois lados da lâmina com a mesma luz: sem metade preta.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 col = COLOR.rgb * tint.rgb;
	col *= mix(vec3(0.92, 1.0, 0.84), vec3(1.14, 1.02, 0.70), v_patch);
	ALBEDO = col * mix(0.62, 1.04, v_tip);
	ROUGHNESS = roughness_value;
	SPECULAR = 0.12;
	BACKLIGHT = col * vec3(1.10, 1.14, 0.56) * mix(0.06, 0.30, v_tip);
}
