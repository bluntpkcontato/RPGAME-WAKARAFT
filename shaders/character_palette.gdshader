shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// Stylized flat-shaded character material for Ecos do Ermo's modular heroes.
// Supports runtime color swaps (skin, iris, hair, cloth, leather, metal) and
// zero-allocation hit/heal flashes.
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness_value : hint_range(0.0, 1.0) = 0.92;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rim_color : source_color = vec4(0.82, 0.92, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.04;
uniform vec4 emission_tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_strength : hint_range(0.0, 5.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.25, 0.2, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 base = albedo_tint.rgb;
	ALBEDO = mix(base, flash_color.rgb, flash_amount * 0.75);
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
	SPECULAR = 0.22 + metallic_value * 0.34;

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, 3.8) * rim_strength;
	EMISSION = emission_tint.rgb * emission_strength + rim_color.rgb * rim + flash_color.rgb * (flash_amount * 1.15);
}
