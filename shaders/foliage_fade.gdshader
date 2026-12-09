shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// Vertex-colored foliage that dithers away where it stands between the camera
// and the local player, so a hero walking under a canopy stays readable.
// The camera rig writes the player's position to the global uniform
// "occlusion_focus" every frame (see scripts/camera/isometric_camera.gd).
global uniform vec3 occlusion_focus;

uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness_value = 0.97;
// Size of the see-through hole around the player, in world units.
uniform float fade_radius = 1.9;
// Fragments below this height never fade (trunks, rocks, bushes).
uniform float fade_min_height = 1.05;
uniform float fade_strength : hint_range(0.0, 1.0) = 0.9;

varying vec3 world_pos;

const float BAYER[16] = float[](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

void vertex() {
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
	ivec2 cell = ivec2(FRAGCOORD.xy) % 4;
	float threshold = (BAYER[cell.y * 4 + cell.x] + 0.5) / 16.0;
	if (mask > threshold) {
		discard;
	}
}
