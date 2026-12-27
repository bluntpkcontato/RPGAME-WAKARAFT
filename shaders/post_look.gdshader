shader_type canvas_item;
// Crisp cinematic screen finish under the HUD: very subtle edge tilt-shift
// (keeping 75%+ of the frame tack-sharp), warm-highlight / cool-shadow split
// toning, gentle micro-contrast and soft corner vignette.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_strength = 0.45;
uniform float blur_start = 0.37;
uniform float vignette = 0.24;
// Nitidez do detalhe miúdo, relevo (a claridade em volta empurra o contraste) e cor viva.
uniform float sharpen = 0.55;
uniform float relief = 0.55;
uniform float vivid = 0.32;
uniform float open_shadows = 0.14;

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

void fragment() {
	float amount = smoothstep(blur_start, 0.5, abs(SCREEN_UV.y - 0.5));
	float lod = amount * blur_strength;
	vec3 color = textureLod(screen_tex, SCREEN_UV, lod).rgb;
	if (amount > 0.001) {
		vec2 d = SCREEN_PIXEL_SIZE * (lod * 1.45 + 0.6);
		color += textureLod(screen_tex, SCREEN_UV + vec2(d.x, d.y), lod).rgb;
		color += textureLod(screen_tex, SCREEN_UV + vec2(-d.x, d.y), lod).rgb;
		color += textureLod(screen_tex, SCREEN_UV + vec2(d.x, -d.y), lod).rgb;
		color += textureLod(screen_tex, SCREEN_UV + vec2(-d.x, -d.y), lod).rgb;
		color *= 0.2;
	}
	if (sharpen > 0.0) {
		vec2 px = SCREEN_PIXEL_SIZE;
		vec3 near = textureLod(screen_tex, SCREEN_UV + vec2(px.x, 0.0), 0.0).rgb;
		near += textureLod(screen_tex, SCREEN_UV - vec2(px.x, 0.0), 0.0).rgb;
		near += textureLod(screen_tex, SCREEN_UV + vec2(0.0, px.y), 0.0).rgb;
		near += textureLod(screen_tex, SCREEN_UV - vec2(0.0, px.y), 0.0).rgb;
		// só a luz é afiada, e pouco por vez: sem halo claro em volta do contorno
		float detail = dot(color - near * 0.25, LUMA);
		color += clamp(detail * sharpen, -0.045, 0.045) * (1.0 - amount);
	}
	float here = dot(color, LUMA);
	float around = dot(textureLod(screen_tex, SCREEN_UV, 5.0).rgb, LUMA);
	color *= 1.0 + clamp((here - around) * relief, -0.13, 0.17);
	// Abre o verde-escuro do mato sem lavar a noite: age no meio-escuro, não no preto.
	color *= 1.0 + open_shadows * smoothstep(0.02, 0.12, here) * (1.0 - smoothstep(0.22, 0.5, here));
	float top = max(color.r, max(color.g, color.b));
	float low = min(color.r, min(color.g, color.b));
	color = max(mix(vec3(dot(color, LUMA)), color, 1.0 + vivid * (1.0 - clamp((top - low) * 1.6, 0.0, 1.0))), 0.0);
	// Subtle dark-fantasy split toning: cool indigo-teal shadows, warm golden highlights.
	float luma = dot(color, LUMA);
	vec3 shadow_tint = vec3(0.94, 0.985, 1.06);
	vec3 high_tint = vec3(1.055, 1.01, 0.93);
	color *= mix(shadow_tint, high_tint, smoothstep(0.14, 0.78, luma));
	// Soft vignette framing the hero without muddying HUD corners.
	vec2 from_center = (SCREEN_UV - 0.5) * vec2(1.06, 1.0);
	color *= 1.0 - vignette * smoothstep(0.38, 0.80, length(from_center));
	COLOR = vec4(color, 1.0);
}
