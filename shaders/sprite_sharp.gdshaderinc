// Pixel art magnified without stair steps and without blur: each texel stays a
// flat block and only the seam between two blocks is blended, over one screen
// pixel. The sampler must use linear filtering.
vec4 sprite_sharp(sampler2D tex, vec2 uv, vec2 cell_min, vec2 cell_max) {
	vec2 size = vec2(textureSize(tex, 0));
	vec2 at = uv * size;
	vec2 seam = floor(at + 0.5);
	at = seam + clamp((at - seam) / max(fwidth(at), vec2(0.0001)), -0.5, 0.5);
	return texture(tex, clamp(at, cell_min * size + 0.5, cell_max * size - 0.5) / size);
}
