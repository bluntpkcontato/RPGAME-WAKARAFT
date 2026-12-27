extends RefCounted
## Light ink outline for camera-facing Sprite3D creatures and villagers (the
## heroes get the same line inside their armour shader). Give the sprite its
## material once, then sync it after setting the frame and tint each frame.

const SHADER = preload("res://shaders/sprite_outline.gdshader")
## Same line for painted art drawn with linear filtering and mipmaps.
const SMOOTH_SHADER = preload("res://shaders/sprite_outline_smooth.gdshader")


static func apply(sprite: Sprite3D, smooth := false) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SMOOTH_SHADER if smooth else SHADER
	sprite.material_override = mat


## Texture, tint and the UV box of the frame shown, so the outline samples
## never bleed in from the neighbouring cells of the atlas.
static func sync(sprite: Sprite3D, tint: Color) -> void:
	var mat := sprite.material_override as ShaderMaterial
	if mat == null or sprite.texture == null:
		return
	var columns := maxi(1, sprite.hframes)
	var rows := maxi(1, sprite.vframes)
	var column := sprite.frame % columns
	var row := clampi(sprite.frame / columns, 0, rows - 1)
	mat.set_shader_parameter("albedo_tex", sprite.texture)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("cell_uv_min", Vector2(float(column) / columns, float(row) / rows))
	mat.set_shader_parameter("cell_uv_max", Vector2(float(column + 1) / columns, float(row + 1) / rows))
