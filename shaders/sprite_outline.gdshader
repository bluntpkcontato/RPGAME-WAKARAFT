shader_type spatial;
// Creature and villager sprites: the frame as Sprite3D would draw it (unshaded,
// hard alpha, tinted) plus the shared light ink outline.
render_mode unshaded, cull_disabled, depth_draw_opaque;

#include "res://shaders/sprite_outline.gdshaderinc"
#include "res://shaders/sprite_sharp.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 cell_uv_min = vec2(0.0, 0.0);
uniform vec2 cell_uv_max = vec2(1.0, 1.0);

void fragment() {
	vec4 tex = sprite_sharp(albedo_tex, UV, cell_uv_min, cell_uv_max);
	if (tex.a >= 0.5) {
		ALBEDO = tex.rgb * tint.rgb;
	} else {
		if (sprite_outline_reach(albedo_tex, UV, cell_uv_min, cell_uv_max) < 0.5) {
			discard;
		}
		ALBEDO = outline_color.rgb * tint.rgb;
	}
}
