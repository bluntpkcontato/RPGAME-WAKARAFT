shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://shaders/sprite_outline.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float art_texel_scale = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 rim_color : source_color = vec4(0.42, 0.83, 0.75, 1.0);
uniform vec4 edge_color : source_color = vec4(0.20, 0.45, 0.42, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.0;
uniform float bevel_strength : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed : hint_range(0.0, 6.0) = 0.0;
uniform float metallic_contrast : hint_range(0.0, 0.5) = 0.0;
uniform vec2 cell_uv_min = vec2(0.0, 0.0);
uniform vec2 cell_uv_max = vec2(1.0, 1.0);
// When enabled (1.0), writes fragment depth from the hero's vertical upright
// plane above the feet pivot so camera-facing painted sprites keep their exact
// proportions without tilting backward through bridge railings, walls or trees.
uniform float upright_depth = 0.0;

varying vec3 v_upright_world;

void vertex() {
	v_upright_world = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * VERTEX.x + vec3(0.0, max(VERTEX.y, 0.0), 0.0);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	// Transparent pixels next to the silhouette draw the light ink outline.
	bool ink = false;
	if (tex.a < 0.5) {
		if (sprite_outline_reach(albedo_tex, UV, cell_uv_min, cell_uv_max) < 0.5) {
			discard;
		}
		ink = true;
	}
	if (upright_depth > 0.5) {
		vec4 uclip = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(v_upright_world, 1.0));
		#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		DEPTH = clamp((uclip.z / max(uclip.w, 0.0001)) * 0.5 + 0.5, 0.0, 1.0);
		#else
		DEPTH = clamp(uclip.z / max(uclip.w, 0.0001), 0.0, 1.0);
		#endif
	}
	vec3 col = tex.rgb;
	vec2 px = art_texel_scale / vec2(textureSize(albedo_tex, 0));

	// 1px and 2px neighbor alpha checks clamped inside the current atlas cell.
	float a_up1 = texture(albedo_tex, clamp(UV + vec2(0.0, -px.y), cell_uv_min, cell_uv_max)).a;
	float a_dn1 = texture(albedo_tex, clamp(UV + vec2(0.0, px.y), cell_uv_min, cell_uv_max)).a;
	float a_lt1 = texture(albedo_tex, clamp(UV + vec2(-px.x, 0.0), cell_uv_min, cell_uv_max)).a;
	float a_rt1 = texture(albedo_tex, clamp(UV + vec2(px.x, 0.0), cell_uv_min, cell_uv_max)).a;
	float outer1 = 1.0 - step(0.5, min(min(a_up1, a_dn1), min(a_lt1, a_rt1)));

	float a_up2 = texture(albedo_tex, clamp(UV + vec2(0.0, -2.0 * px.y), cell_uv_min, cell_uv_max)).a;
	float a_lt2 = texture(albedo_tex, clamp(UV + vec2(-2.0 * px.x, 0.0), cell_uv_min, cell_uv_max)).a;
	float a_rt2 = texture(albedo_tex, clamp(UV + vec2(2.0 * px.x, 0.0), cell_uv_min, cell_uv_max)).a;
	float inner_top_side = (1.0 - outer1) * (1.0 - step(0.5, min(a_up2, min(a_lt2, a_rt2))));

	// Normalized vertical position inside the cell (0 = top, 1 = bottom).
	float y_norm = clamp((UV.y - cell_uv_min.y) / max(cell_uv_max.y - cell_uv_min.y, 0.0001), 0.0, 1.0);
	// Focus stronger armor sheen on shoulders/torso/legs, lighter on head top.
	float body_band = smoothstep(0.28, 0.42, y_norm) * (1.0 - smoothstep(0.84, 0.94, y_norm));
	float pulse = pulse_speed > 0.01 ? (0.82 + 0.18 * sin(TIME * pulse_speed)) : 1.0;

	// Subtle armor contrast/tint on body pixels (preserves dark ink outlines).
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	if (metallic_contrast > 0.001 && lum > 0.18) {
		vec3 metal_tint = mix(col, vec3(lum) * rim_color.rgb * 1.35, metallic_contrast * body_band);
		col = mix(col, metal_tint, 0.55 * body_band);
	}

	// Crisp outer outline tint (stays dark/readable so silhouette doesn't wash out).
	if (outer1 > 0.5 && rim_strength > 0.001) {
		col = mix(col, edge_color.rgb, clamp(rim_strength * 0.72 * pulse, 0.0, 0.85));
	}

	// Bright top/side inner bevel highlight so leather/iron/runic armor reads at 1x scale.
	if (inner_top_side > 0.5 && bevel_strength > 0.001) {
		float top_weight = mix(0.6, 1.0, 1.0 - step(0.5, a_up2));
		float band_boost = mix(0.55, 1.0, body_band);
		col = mix(col, rim_color.rgb, clamp(bevel_strength * top_weight * band_boost * pulse, 0.0, 0.88));
	}

	ALBEDO = ink ? outline_color.rgb * tint.rgb : col * tint.rgb;
}
