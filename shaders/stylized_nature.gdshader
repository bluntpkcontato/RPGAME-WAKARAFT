shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

global uniform vec3 occlusion_focus;
// Build mode: piece being placed (xyz), see-through radius (w; 0 = off).
global uniform vec4 build_focus;
#include "res://shaders/threat_fade.gdshaderinc"
#include "res://shaders/foliage_interaction.gdshaderinc"
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha_cutoff = 0.42;
uniform bool cutout = false;
uniform bool palette_atlas = false;
uniform bool foliage = true;
uniform bool canopy = true;
uniform float wind_strength = 0.13;
uniform float plant_height = 4.0;
varying vec3 world_pos;
varying float local_height;
varying float instance_var;

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	instance_var = hash12(floor(origin.xz * 0.5));
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_height = VERTEX.y;
	float rooted = smoothstep(0.02, max(0.15, plant_height * 0.65), VERTEX.y);
	float gust = sin(TIME * 1.15 + dot(wp.xz, vec2(0.18, 0.12)));
	float flutter = sin(TIME * 2.7 + wp.x * 1.7 - wp.z * 0.8);
	vec3 offset = vec3(gust * 0.8 + flutter * 0.2, 0.0, gust * 0.38) * wind_strength * rooted;
	if (foliage && !canopy) {
		// Cada folha cede só onde o pé ou a canela encosta.
		vec2 push = foliage_push(vec3(wp.x, origin.y, wp.z), occlusion_focus);
		offset += vec3(push.x, -0.7 * length(push), push.y) * rooted * min(0.30, max(wp.y - origin.y, 0.0));
	}
	if (foliage) {
		VERTEX += inverse(mat3(MODEL_MATRIX)) * offset;
	}
	if (foliage && !canopy && plant_height < 1.2) {
		VERTEX *= foliage_room(origin.xz);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	if (cutout && tex.a < alpha_cutoff) { discard; }
	if (palette_atlas) { tex.rgb = vec3(pow(max(tex.r, max(tex.g, tex.b)), 0.45)); }
	vec3 color = tex.rgb * tint.rgb * COLOR.rgb;
	// Subtle organic hue/value variation per tree/bush so woods feel lush and natural.
	if (foliage) {
		vec3 warm_shift = vec3(1.08, 1.02, 0.88);
		vec3 cool_shift = vec3(0.90, 1.02, 1.06);
		color *= mix(cool_shift, warm_shift, instance_var);
	}
	// Grounded base-to-crown gradient + backlit subsurface sun glow on leaves.
	float height_shade = smoothstep(0.0, plant_height * 0.85, local_height);
	ALBEDO = color * (foliage ? mix(0.58, 1.06, height_shade) : mix(0.84, 1.02, height_shade));
	ROUGHNESS = foliage ? 0.80 : 0.90;
	SPECULAR = foliage ? 0.20 : 0.14;
	if (foliage) {
		BACKLIGHT = color * vec3(1.18, 1.26, 0.56) * mix(0.16, 0.52, height_shade);
	}
	if (canopy) {
		vec3 focus = (VIEW_MATRIX * vec4(occlusion_focus, 1.0)).xyz;
		float mask = step(0.3, VERTEX.z - focus.z) * (1.0 - smoothstep(0.85, 1.85, length(VERTEX.xy - focus.xy)));
		mask *= step(1.15, world_pos.y) * 0.96;
		// Inimigos em combate: a copa também abre sobre eles.
		mask = max(mask, threat_mask(VIEW_MATRIX, VERTEX) * step(1.15, world_pos.y) * 0.96);
		if (build_focus.w > 0.0) {
			vec3 site = (VIEW_MATRIX * vec4(build_focus.xyz, 1.0)).xyz;
			float site_mask = step(0.3, VERTEX.z - site.z) * (1.0 - smoothstep(build_focus.w * 0.6, build_focus.w, length(VERTEX.xy - site.xy)));
			mask = max(mask, site_mask * step(1.15, world_pos.y) * 0.96);
		}
		float dither = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (mask > dither) { discard; }
	}
}
