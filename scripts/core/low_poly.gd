extends RefCounted
## Shared helpers for the procedural low-poly meshes (creatures, structures, FX).
## Each loft section stores (height, half-width, half-depth, Z offset), the same
## convention used by the character avatar.


static var _surface_cache: Dictionary = {}


static func _surface_textures(kind: String) -> Dictionary:
	if _surface_cache.has(kind):
		return _surface_cache[kind]
	var noise := FastNoiseLite.new()
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	var bump_strength := 2.4
	var low_val := 0.90
	match kind:
		"wood":
			noise.seed = 4109
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 0.030
			noise.fractal_octaves = 2
			noise.fractal_gain = 0.40
			noise.domain_warp_enabled = true
			noise.domain_warp_amplitude = 6.0
			noise.domain_warp_frequency = 0.03
			bump_strength = 2.2
			low_val = 0.84
		"stone":
			noise.seed = 8231
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.065
			noise.fractal_octaves = 3
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			bump_strength = 3.0
			low_val = 0.84
		_:
			noise.seed = 1973
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 0.045
			noise.fractal_octaves = 3
			bump_strength = 1.2
			low_val = 0.93

	var raw := noise.get_seamless_image(128, 128, false, false)
	var albedo_img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var bump_img := Image.create(128, 128, false, Image.FORMAT_RF)
	for y in 128:
		for x in 128:
			var v := raw.get_pixel(x, y).r
			if kind == "wood":
				# Subtle wood grain rings & fibrous streaks.
				v = clampf(0.5 + 0.5 * sin(v * TAU * 3.5 + float(x) * 0.22), 0.0, 1.0)
				v = lerpf(v, raw.get_pixel(x, y).r, 0.45)
			var tone := lerpf(low_val, 1.0, v)
			albedo_img.set_pixel(x, y, Color(tone, tone, tone, 1.0))
			bump_img.set_pixel(x, y, Color(v, v, v, 1.0))
	albedo_img.generate_mipmaps()
	bump_img.bump_map_to_normal_map(bump_strength)
	bump_img.generate_mipmaps()

	var entry := {
		"albedo": ImageTexture.create_from_image(albedo_img),
		"normal": ImageTexture.create_from_image(bump_img),
	}
	_surface_cache[kind] = entry
	return entry


static func _apply_surface_grain(mat: StandardMaterial3D, kind: String, scale: Vector3, normal_scale: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tex := _surface_textures(kind)
	mat.albedo_texture = tex["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = tex["normal"]
	mat.normal_scale = normal_scale
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_scale = scale
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


static func material(hex: Variant, metallic := 0.0, emission := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = hex if hex is Color else Color(str(hex))
	mat.roughness = 0.84 if metallic == 0.0 else 0.50
	mat.metallic = metallic
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = emission
	else:
		_apply_surface_grain(mat, "paint", Vector3(0.45, 0.45, 0.45), 0.10 if metallic == 0.0 else 0.08)
	return mat


static func wood_material(hex: Variant) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = hex if hex is Color else Color(str(hex))
	mat.roughness = 0.86
	mat.metallic = 0.0
	_apply_surface_grain(mat, "wood", Vector3(0.16, 0.55, 0.55), 0.20)
	return mat


static func stone_material(hex: Variant) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = hex if hex is Color else Color(str(hex))
	mat.roughness = 0.82
	mat.metallic = 0.0
	_apply_surface_grain(mat, "stone", Vector3(0.45, 0.45, 0.45), 0.34)
	return mat


static func unshaded(color: Color, transparent := true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


static func group(node_name: String, parent: Node3D, center := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	node.position = center
	parent.add_child(node)
	return node


static func box(parent: Node3D, mat: Material, size: Vector3, center: Vector3, euler_deg := Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = center
	part.rotation_degrees = euler_deg
	parent.add_child(part)
	return part


static func loft(
	parent: Node3D,
	mat: Material,
	sections: Array[Vector4],
	sides := 8,
	phase := 0.0
) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	for section: Vector4 in sections:
		for side in sides:
			var angle := TAU * side / sides + phase
			vertices.append(Vector3(sin(angle) * section.y, section.x, section.w - cos(angle) * section.z))

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for row in range(sections.size() - 1):
		for side in sides:
			var a := row * sides + side
			var b := row * sides + (side + 1) % sides
			_tri(surface, vertices[a], vertices[b], vertices[a + sides])
			_tri(surface, vertices[b], vertices[b + sides], vertices[a + sides])
	var top := (sections.size() - 1) * sides
	var first := sections[0]
	var last := sections[-1]
	for side in sides:
		var next := (side + 1) % sides
		_tri(surface, Vector3(0, first.x, first.w), vertices[next], vertices[side])
		_tri(surface, Vector3(0, last.x, last.w), vertices[top + side], vertices[top + next])
	surface.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = surface.commit()
	part.material_override = mat
	parent.add_child(part)
	return part


## A tapered cylinder between two points, handy for limbs, logs and spikes.
static func limb(parent: Node3D, mat: Material, from: Vector3, to: Vector3, r0: float, r1: float, sides := 6) -> MeshInstance3D:
	var dir := to - from
	var length := dir.length()
	var holder := Node3D.new()
	holder.position = from
	parent.add_child(holder)
	if length > 0.0001:
		var up := dir / length
		var axis := Vector3.UP.cross(up)
		if axis.length() > 0.0001:
			holder.basis = Basis(axis.normalized(), Vector3.UP.angle_to(up))
		elif up.y < 0.0:
			holder.basis = Basis(Vector3.RIGHT, PI)
	return loft(holder, mat, [Vector4(0, r0, r0, 0), Vector4(length, r1, r1, 0)], sides)


## Billboard health bar. Returns its ShaderMaterial; set "ratio" and
## "visible_alpha" on it.
static func health_bar(parent: Node3D, height: float, color: Color, width := 0.9) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/health_bar.gdshader")
	mat.set_shader_parameter("fill_color", color)
	mat.render_priority = 10
	var quad := QuadMesh.new()
	quad.size = Vector2(width, width * 0.13)
	var bar := MeshInstance3D.new()
	bar.name = "HealthBar"
	bar.mesh = quad
	bar.material_override = mat
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.position = Vector3(0, height, 0)
	bar.extra_cull_margin = 2.0
	parent.add_child(bar)
	return mat


static func _tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
