shader_type spatial;
render_mode diffuse_toon, specular_disabled;
#include "res://shaders/bird.gdshaderinc"

void vertex() {
	bird_pose(VERTEX, NORMAL, UV, INSTANCE_CUSTOM);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	BACKLIGHT = COLOR.rgb * 0.18;
}
