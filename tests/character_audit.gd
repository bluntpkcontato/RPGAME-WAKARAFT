extends SceneTree
## Technical audit of the character base and of the external asset catalog.
## Prints mesh/triangle/material/blend-shape stats for the base model in use
## and lists every catalog piece whose GLB is still missing.
##   godot --headless --path . --script res://tests/character_audit.gd

const Assets = preload("res://scripts/player/character_assets.gd")


func _initialize() -> void:
	var path := Assets.FALLBACK_BASE_GLB
	var ext := str(Assets.BASES["human_male"]["glb"])
	for glb: String in [path, ext]:
		if ResourceLoader.exists(glb):
			_audit(glb)
	print("\n== CATALOG ==")
	var report := Assets.catalog_report()
	for line: String in report:
		print(line)
	quit(0)


func _audit(glb: String) -> void:
	print("\n== BASE ", glb, " ==")
	var root := (load(glb) as PackedScene).instantiate()
	var meshes: Array[MeshInstance3D] = []
	_collect(root, meshes)
	var total := 0
	var shapes := {}
	var mats := {}
	for mi in meshes:
		var tris := 0
		var smooth_hint := ""
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			tris += (idx.size() if idx.size() > 0 else verts.size()) / 3
			var mat := mi.mesh.surface_get_material(s)
			if mat != null:
				mats[mat.resource_name] = int(mats.get(mat.resource_name, 0)) + 1
				if mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					if bm.albedo_color.get_luminance() > 0.82:
						smooth_hint += " [albedo %.2f near-white: %s]" % [bm.albedo_color.get_luminance(), mat.resource_name]
		total += tris
		for i in mi.get_blend_shape_count():
			shapes[str(mi.mesh.get_blend_shape_name(i))] = true
		print("  %-26s tris=%5d surfaces=%d skinned=%s%s" % [mi.name, tris, mi.mesh.get_surface_count(), str(not mi.skin == null), smooth_hint])
	print("  TOTAL tris=", total, " meshes=", meshes.size())
	print("  materials: ", mats.keys())
	print("  blend shapes: ", shapes.keys() if not shapes.is_empty() else "NONE")
	var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		var bones := PackedStringArray()
		for b in skel.get_bone_count():
			bones.append(skel.get_bone_name(b))
		print("  bones(", bones.size(), "): ", ", ".join(bones))
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		print("  clips: ", ap.get_animation_list().size())
	root.free()


func _collect(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append(node)
	for c in node.get_children():
		_collect(c, out)
