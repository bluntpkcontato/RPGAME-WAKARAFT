extends RefCounted
## Curated Quaternius Standard (CC0). All surfaces and hierarchy transforms
## survive conversion; one shared mesh/material set per size and palette.

const BASE := "res://assets/third_party/quaternius-nature/"
const SHADER = preload("res://shaders/stylized_nature.gdshader")
static var _cache: Dictionary = {}

static func available() -> bool:
	return ResourceLoader.exists(BASE + "CommonTree_1.gltf")

static func mesh(file: String, height: float, tree := true, tint := Color.WHITE) -> ArrayMesh:
	var key := "%s|%.3f|%s|%s" % [file, height, tree, tint.to_html()]
	if _cache.has(key):
		return _cache[key]
	var packed := load(BASE + file + ".gltf") as PackedScene
	if packed == null:
		return null
	var root := packed.instantiate()
	var parts: Array[Dictionary] = []
	_collect(root, Transform3D.IDENTITY, parts)
	var bounds := AABB()
	var first := true
	for part in parts:
		var box: AABB = part.frame * (part.mesh as Mesh).get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	var factor := height / maxf(bounds.size.y, 0.01)
	var importer := ImporterMesh.new()
	for part in parts:
		var source: Mesh = part.mesh
		var frame: Transform3D = part.frame
		for surface in source.get_surface_count():
			var arrays := source.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var normal_basis := frame.basis.inverse().transposed()
			# a peça inteira de uma vez, na conta nativa do motor
			vertices = Transform3D(Basis.from_scale(Vector3.ONE * factor), Vector3(0, -bounds.position.y * factor, 0)) * frame * vertices
			normals = Transform3D(normal_basis, Vector3.ZERO) * normals
			if not is_equal_approx(normal_basis.x.length_squared(), 1.0) or not normal_basis.is_conformal():
				for i in normals.size():
					normals[i] = normals[i].normalized()
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			# Tangents aren't needed by this diffuse foliage shader.
			arrays[Mesh.ARRAY_TANGENT] = null
			importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, _material(source.surface_get_material(surface), height, tree, tint))
	root.free()
	importer.generate_lods(60.0, 0.0, [])
	var out := importer.get_mesh()
	_cache[key] = out
	return out

static func _collect(node: Node, parent_frame: Transform3D, parts: Array[Dictionary]) -> void:
	var frame := parent_frame
	if node is Node3D:
		frame = parent_frame * node.transform
	if node is MeshInstance3D and node.mesh != null:
		parts.append({"mesh": node.mesh, "frame": frame})
	for child in node.get_children():
		_collect(child, frame, parts)

static func _material(source: Material, height: float, tree: bool, tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var bark := source != null and "bark" in source.resource_name.to_lower()
	mat.set_shader_parameter("foliage", not bark)
	mat.set_shader_parameter("canopy", tree)
	mat.set_shader_parameter("plant_height", height)
	mat.set_shader_parameter("wind_strength", 0.16 if tree else 0.065)
	if source is BaseMaterial3D:
		mat.set_shader_parameter("albedo_texture", source.albedo_texture)
		# Recolor the colored *_C leaf atlases from intensity, retaining alpha
		# and applying the project's shared woodland palette.
		var palette: bool = source.albedo_texture != null and "_C.png" in source.albedo_texture.resource_path
		mat.set_shader_parameter("palette_atlas", palette)
		var leaf_tint := Color("#71965a") if "pine" in source.resource_name.to_lower() else Color("#87a65b")
		mat.set_shader_parameter("tint", source.albedo_color * (leaf_tint if palette else Color.WHITE) * (Color.WHITE if bark else tint))
		mat.set_shader_parameter("cutout", source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
	return mat


## Quaternius Rock_Medium_<variant> (1..3) stretched to fill `size`
## (width, height, depth) with its base on y = 0 and centered on x/z. The
## mossy rock texture is kept; no wind. `fade` dithers the part above the hero
## away between camera and player (cave walls). `tint` darkens or warms it.
static func rock(variant: int, size: Vector3, fade := false, tint := Color.WHITE) -> ArrayMesh:
	var file := "Rock_Medium_%d" % (posmod(variant, 3) + 1)
	var key := "rock|%s|%s|%s|%s" % [file, size, fade, tint.to_html()]
	if _cache.has(key):
		return _cache[key]
	var packed := load(BASE + file + ".gltf") as PackedScene
	if packed == null:
		return null
	var root := packed.instantiate()
	var parts: Array[Dictionary] = []
	_collect(root, Transform3D.IDENTITY, parts)
	var bounds := AABB()
	var first := true
	for part in parts:
		var box: AABB = part.frame * (part.mesh as Mesh).get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	var factor := size / bounds.size.max(Vector3.ONE * 0.01)
	var pivot := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	var importer := ImporterMesh.new()
	for part in parts:
		var source: Mesh = part.mesh
		var frame: Transform3D = part.frame
		for surface in source.get_surface_count():
			var arrays := source.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var normal_basis := frame.basis.inverse().transposed()
			vertices = Transform3D(Basis.from_scale(factor), -pivot * factor) * frame * vertices
			# Non-uniform stretch: scale normals by the inverse factor.
			normals = Transform3D(Basis.from_scale(Vector3.ONE / factor) * normal_basis, Vector3.ZERO) * normals
			for i in normals.size():
				normals[i] = normals[i].normalized()
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TANGENT] = null
			var mat := _material(source.surface_get_material(surface), size.y, fade, tint)
			mat.set_shader_parameter("foliage", false)
			importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat)
	root.free()
	importer.generate_lods(60.0, 0.0, [])
	var out := importer.get_mesh()
	_cache[key] = out
	return out
