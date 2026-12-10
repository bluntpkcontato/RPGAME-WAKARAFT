shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Ground foliage (grass tufts, ferns, wildflowers, low shrubs) with layered
// wind sway and interactive bending when the player walks through it.
global uniform vec3 occlusion_focus;
#include "res://shaders/foliage_interaction.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness_value : hint_range(0.0, 1.0) = 0.96;
uniform float wind_strength : hint_range(0.0, 0.25) = 0.065;
uniform float bend_radius : hint_range(0.2, 3.0) = 1.45;
uniform float bend_strength : hint_range(0.0, 1.0) = 0.42;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float tip = smoothstep(0.02, 0.42, VERTEX.y);

	// Layered wind wave sweeping across the clearing.
	float gust = sin(TIME * 1.45 + world_pos.x * 0.38 + world_pos.z * 0.27);
	float flutter = sin(TIME * 3.10 + world_pos.x * 1.4 - world_pos.z * 1.1);
	vec3 world_offset = vec3(
		(gust * 0.72 + flutter * 0.28) * wind_strength * tip,
		0.0,
		(gust * 0.36 - flutter * 0.22) * wind_strength * tip
	);

	// Player brush interaction: bend foliage outward with elastic rustle.
	vec2 delta = world_pos.xz - occlusion_focus.xz;
	float dist = length(delta);
	float vert_near = 1.0 - smoothstep(0.8, 2.0, abs(world_pos.y - occlusion_focus.y));
	float influence = (1.0 - smoothstep(0.18, bend_radius, dist)) * vert_near * tip;
	if (influence > 0.001) {
		vec2 push_dir = delta / max(dist, 0.05);
		float rustle = 1.0 + sin(TIME * 9.5 + dist * 7.0) * 0.14;
		float push = influence * bend_strength * rustle;
		world_offset.xz += push_dir * push;
		world_offset.y -= push * 0.36;
	}

	// Transform world displacement back into local instance space.
	world_offset += foliage_tracks(world_pos) * tip * bend_strength * 0.65;
	mat3 inv_model = inverse(mat3(MODEL_MATRIX));
	VERTEX += inv_model * world_offset;
}

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	ROUGHNESS = roughness_value;
}
