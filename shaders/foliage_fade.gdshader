shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Vertex-colored foliage that dithers away where it stands between the camera
// and the local player, sways in layered wind, and bends low leaves/shrubs
// when the player brushes past them.
global uniform vec3 occlusion_focus;
// Build mode: the piece being placed (xyz) and the size of the see-through
// hole around it (w); w = 0 outside the build mode.
global uniform vec4 build_focus;
#include "res://shaders/threat_fade.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness_value = 0.97;
// Size of the see-through hole around the player, in world units.
uniform float fade_radius = 1.9;
// Fragments below this height never fade (trunks, rocks, bushes).
uniform float fade_min_height = 1.05;
uniform float fade_strength : hint_range(0.0, 1.0) = 0.9;
uniform float canopy_wind : hint_range(0.0, 0.14) = 0.065;
uniform float bend_radius : hint_range(0.2, 3.0) = 0.8;
uniform float bend_strength : hint_range(0.0, 0.8) = 0.28;

varying vec3 world_pos;

const float BAYER[16] = float[](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 world_seed = NODE_POSITION_WORLD.xz;
	vec3 col = COLOR.rgb * tint.rgb;
	float is_leaf = step(col.r * 1.05, col.g);
	float canopy = is_leaf * smoothstep(0.95, 3.4, VERTEX.y);
	float gust = sin(TIME * 1.18 + dot(world_seed, vec2(0.16, 0.12)));
	float flutter = sin(TIME * 2.15 + VERTEX.y * 1.7 + world_seed.y * 0.32);
	VERTEX.xz += vec2(gust * 0.74 + flutter * 0.26, gust * 0.34 - flutter * 0.16) * canopy * canopy_wind;

	// Low shrubs and lower branches rustle and part when the player walks past.
	float low_leaf = is_leaf * smoothstep(0.08, 0.45, VERTEX.y) * (1.0 - smoothstep(1.3, 2.4, wp.y));
	vec2 delta = wp.xz - occlusion_focus.xz;
	float dist = length(delta);
	float push_mask = (1.0 - smoothstep(0.25, bend_radius, dist)) * low_leaf;
	if (push_mask > 0.001) {
		vec2 push_dir = delta / max(dist, 0.05);
		float rustle = 1.0 + sin(TIME * 8.5 + dist * 6.0) * 0.16;
		vec3 world_push = vec3(push_dir.x, -0.22, push_dir.y) * (push_mask * bend_strength * rustle);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * world_push;
	}

	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	ROUGHNESS = roughness_value;

	vec3 focus_view = (VIEW_MATRIX * vec4(occlusion_focus, 1.0)).xyz;
	float in_front = step(0.35, VERTEX.z - focus_view.z);
	float near = 1.0 - smoothstep(fade_radius * 0.55, fade_radius, length(VERTEX.xy - focus_view.xy));
	float high = step(fade_min_height, world_pos.y);
	float mask = in_front * near * high * fade_strength;
	// Inimigos em combate: a copa também abre sobre eles.
	mask = max(mask, threat_mask(VIEW_MATRIX, VERTEX) * high * fade_strength);
	if (build_focus.w > 0.0) {
		vec3 build_view = (VIEW_MATRIX * vec4(build_focus.xyz, 1.0)).xyz;
		float build_near = 1.0 - smoothstep(build_focus.w * 0.6, build_focus.w, length(VERTEX.xy - build_view.xy));
		mask = max(mask, step(0.35, VERTEX.z - build_view.z) * build_near * high * fade_strength);
	}
	ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
	float threshold = (BAYER[cell.y * 4 + cell.x] + 0.5) / 16.0;
	if (mask > threshold) {
		discard;
	}
}
