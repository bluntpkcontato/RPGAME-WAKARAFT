extends SceneTree
func _initialize() -> void:
	var hero := (load("res://assets/characters/hero/SK_Hero_Modular.glb") as PackedScene).instantiate()
	var target := hero.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for path in ["res://assets/characters/hero/outfits/top__ferro.glb", "res://assets/characters/hero/outfits/gloves__ferro.glb", "res://assets/world/incoming_tripo/horse_wagon.glb"]:
		var node := (load(path) as PackedScene).instantiate()
		print("MODEL ", path)
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			print("MESH ",mi.name, " shapes=",mi.mesh.get_blend_shape_count(), " mode=",mi.mesh.get_blend_shape_mode(), " skin=",mi.skin != null)
			if mi.skin:
				var sk := mi.get_node(mi.skeleton) as Skeleton3D
				for i in mi.skin.get_bind_count():
					var bone := mi.skin.get_bind_bone(i)
					var name := mi.skin.get_bind_name(i)
					var ti := target.find_bone(name)
					if ti>=0:
						var mismatch := target.get_bone_global_rest(ti) * mi.skin.get_bind_pose(i)
						if mismatch.origin.length()>0.01 or mismatch.basis.get_euler().length()>0.1:
							print("MISMATCH ",name," ",mismatch.origin," ",mismatch.basis.get_euler())
			if mi.mesh.get_blend_shape_count()>0:
				for j in mi.mesh.get_blend_shape_count():
					var peak := 0.0
					for s in mi.mesh.get_surface_count():
						var a := mi.mesh.surface_get_arrays(s)
						var b := mi.mesh.surface_get_blend_shape_arrays(s)[j]
						for k in a[0].size():
							peak=maxf(peak,((b[0][k] as Vector3) - (a[0][k] as Vector3)).length())
					print("MORPH ",j," ",mi.mesh.get_blend_shape_name(j)," delta=",peak)
		node.free()
	hero.free()
	quit()
