// Light ink outline around a sprite's silhouette, drawn in the transparent
// pixels just outside it. The width is in screen pixels (fwidth), so the line
// keeps the same weight near the shoulder camera and far in the overview, and
// never less than one art texel. Sampling stays inside the current atlas cell.

uniform vec4 outline_color : source_color = vec4(0.075, 0.055, 0.045, 1.0);
uniform float outline_px : hint_range(0.0, 4.0) = 1.6;
// Render pixels per screen pixel (see scripts/render_quality.gd).
global uniform float render_scale;

// Reach of the silhouette at this transparent fragment: the strongest alpha
// among 8 neighbours at the outline distance and 8 more at half of it (so thin
// parts like staffs and bow strings still get a closed line).
float sprite_outline_reach(sampler2D tex, vec2 uv, vec2 cell_min, vec2 cell_max) {
	if (outline_px <= 0.0) {
		return 0.0;
	}
	vec2 texel = 1.0 / vec2(textureSize(tex, 0));
	vec2 reach = max(fwidth(uv) * outline_px * max(render_scale, 1.0), texel);
	vec2 lo = cell_min + texel * 0.5;
	vec2 hi = cell_max - texel * 0.5;
	float a = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.7853982;
		vec2 dir = vec2(cos(angle), sin(angle));
		a = max(a, texture(tex, clamp(uv + dir * reach, lo, hi)).a);
		a = max(a, texture(tex, clamp(uv + dir * reach * 0.5, lo, hi)).a);
	}
	return a;
}
