extends RefCounted
class_name NatureAssets
## Loads curated CC0 Kenney Nature & Food GLB meshes, scales them to match
## Ecos do Ermo's 1.80m heroic proportions, and binds our interactive wind /
## player-bending / canopy-fade shaders while preserving each surface's palette.

const BASE := "res://assets/third_party/kenney-nature/"
## Trees stand about 4-5 heroes tall (8-10 m), so the woods read as real
## woods from the isometric view instead of shrubs around the hero.
const TREE_SCALE := 1.85
const GROUND_FOLIAGE = preload("res://shaders/ground_foliage.gdshader")
const FOLIAGE_FADE = preload("res://shaders/foliage_fade.gdshader")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const MeadowMesh = preload("res://scripts/world/meadow_mesh.gd")

var _mesh_cache: Dictionary = {}


static func has_pack() -> bool:
	return ResourceLoader.exists(BASE + "tree_oak.glb")


## Returns a pre-scaled ArrayMesh extracted from a Kenney GLB with our custom
## foliage shader bound per surface (keeping each surface's original albedo!).
func get_mesh(file_name: String, scale_factor := 1.0, mode := "ground", wind := 0.065, bend := 0.42) -> ArrayMesh:
	var cache_key := "%s|%.2f|%s|%.3f|%.2f" % [file_name, scale_factor, mode, wind, bend]
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	if file_name == "grass_large.glb":
		var grass := MeadowMesh.build(Color("#2f4420"), Color("#6f8638"), 0.34 * scale_factor)
		grass.surface_set_material(0, _convert_material(null, "ground", wind, bend))
		(grass.surface_get_material(0) as ShaderMaterial).set_shader_parameter("tint", Color.WHITE)
		_mesh_cache[cache_key] = grass
		return grass
	if file_name.begins_with("flower_"):
		var tone: String = {"flower_yellowA.glb": "#f3d262", "flower_purpleA.glb": "#b78be0", "flower_redA.glb": "#e2574c"}.get(file_name, "#f4f1e6")
		var bed: ArrayMesh = preload("res://scripts/world/flower_mesh.gd").clump(Color(tone), 0.21 * scale_factor, 3, 0.083 * scale_factor)
		bed.surface_set_material(0, _convert_material(null, "ground", wind, bend))
		(bed.surface_get_material(0) as ShaderMaterial).set_shader_parameter("tint", Color.WHITE)
		_mesh_cache[cache_key] = bed
		return bed
	if Stylized.available():
		var selected := {
			"tree_oak.glb": ["CommonTree_1", 1.48],
			"tree_detailed.glb": ["CommonTree_2", 1.48],
			"tree_pineTallA_detailed.glb": ["Pine_1", 1.75],
			"tree_pineRoundA.glb": ["Pine_2", 1.35],
			"plant_bushDetailed.glb": ["Bush_Common", 0.43],
			"grass_leafsLarge.glb": ["Fern_1", 0.30],
			"flower_yellowA.glb": ["Flower_3_Group", 0.28],
			"flower_purpleA.glb": ["Flower_4_Group", 0.28],
			"flower_redA.glb": ["Flower_4_Group", 0.28],
		}
		if selected.has(file_name):
			var choice: Array = selected[file_name]
			var replacement := Stylized.mesh(choice[0], float(choice[1]) * scale_factor, mode == "tree")
			_mesh_cache[cache_key] = replacement
			return replacement
	var path := BASE + file_name
	if not ResourceLoader.exists(path):
		return null
	var packed := ResourceLoader.load(path) as PackedScene
	if packed == null:
		return null
	var root := packed.instantiate()
	var mi := _find_mesh_instance(root)
	if mi == null or mi.mesh == null:
		root.queue_free()
		return null

	var src := mi.mesh
	var out := ArrayMesh.new()
	var xform := Transform3D(Basis.from_scale(Vector3.ONE * scale_factor), Vector3.ZERO)
	for s in src.get_surface_count():
		var st := SurfaceTool.new()
		st.create_from(src, s)
		var arrays := st.commit_to_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			verts[i] = xform * verts[i]
		arrays[Mesh.ARRAY_VERTEX] = verts
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var src_mat := src.surface_get_material(s)
		out.surface_set_material(out.get_surface_count() - 1, _convert_material(src_mat, mode, wind, bend))
	root.queue_free()
	_mesh_cache[cache_key] = out
	return out


static func _convert_material(src_mat: Material, mode: String, wind: float, bend: float) -> Material:
	if mode == "raw":
		return src_mat
	var albedo := Color("#547d38")
	var has_tex := false
	var mat_name := ""
	if src_mat is BaseMaterial3D:
		var bm := src_mat as BaseMaterial3D
		albedo = bm.albedo_color
		has_tex = bm.albedo_texture != null
		mat_name = bm.resource_name.to_lower()
	if has_tex:
		return src_mat
	# Harmonize Kenney's cool mint greens with Ecos do Ermo's warm woodland palette.
	if "grass" in mat_name or "leaf" in mat_name or (albedo.g > albedo.r * 1.1 and albedo.b > 0.35):
		var target := Color("#3d6636") if "dark" in mat_name else Color("#56823a")
		albedo = albedo.lerp(target, 0.72)
	var mat := ShaderMaterial.new()
	if mode == "tree":
		mat.shader = FOLIAGE_FADE
		mat.set_shader_parameter("tint", albedo)
		mat.set_shader_parameter("canopy_wind", wind)
		mat.set_shader_parameter("bend_strength", bend)
		return mat
	mat.shader = GROUND_FOLIAGE
	mat.set_shader_parameter("tint", albedo)
	mat.set_shader_parameter("wind_strength", wind)
	mat.set_shader_parameter("bend_strength", bend)
	return mat


static func _find_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh_instance(child)
		if found != null:
			return found
	return null
