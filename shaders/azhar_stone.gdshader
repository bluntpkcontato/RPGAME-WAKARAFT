shader_type spatial;
render_mode cull_disabled, specular_disabled;
global uniform vec3 occlusion_focus;
#include "res://shaders/threat_fade.gdshaderinc"

varying vec3 stone;

void vertex() {
	stone = OUTPUT_IS_SRGB ? COLOR.rgb : pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4));
}

void fragment() {
	ALBEDO = stone;
	ROUGHNESS = 0.91;
	vec3 focus = (VIEW_MATRIX * vec4(occlusion_focus, 1.0)).xyz;
	float mask = step(0.35, VERTEX.z - focus.z) *
		(1.0 - smoothstep(1.2, 2.35, length(VERTEX.xy - focus.xy)));
	mask = max(mask, threat_mask(VIEW_MATRIX, VERTEX));
	float threshold = fract(dot(floor(FRAGCOORD.xy), vec2(0.75488, 0.56984)));
	if (mask * 0.96 > threshold) {
		discard;
	}
}
