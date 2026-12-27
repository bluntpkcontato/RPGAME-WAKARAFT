extends SceneTree
## Lista objetos sólidos de lugares diferentes que se atravessam (encosto leve não conta).
##   godot --headless --path . --script res://tests/overlap_audit.gd

const SKIP := ["Ground", "WildsColliders", "Bounds"]


func _site(n: Node) -> Node:
	# O objeto é o ancestral mais alto que não seja só um agrupador do mapa.
	var chain: Array[Node] = []
	while n != null and n != current_scene:
		chain.push_front(n)
		n = n.get_parent()
	for item in chain:
		if not str(item.name) in ["Frontier", "World", "Wilds", "CoastalRegion", "SnowLands", "Harbor", "Village", "FarPlaces"]:
			return item
	return chain.back()


func _initialize() -> void:
	create_timer(110).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	current_scene.get_node("GameDirector").set("autosave", false)
	for i in 12:
		await physics_frame
	var space := root.world_3d.direct_space_state
	var seen := {}
	for body: StaticBody3D in current_scene.find_children("*", "StaticBody3D", true, false):
		var site := _site(body)
		if str(site.name) in SKIP:
			continue
		for col: Node in body.get_children():
			if not col is CollisionShape3D or (col as CollisionShape3D).disabled:
				continue
			var shape: Shape3D = (col as CollisionShape3D).shape
			var small: Shape3D = null
			if shape is BoxShape3D:
				small = BoxShape3D.new()
				small.size = ((shape as BoxShape3D).size - Vector3.ONE * 0.5).max(Vector3.ONE * 0.05)
			elif shape is CylinderShape3D:
				small = CylinderShape3D.new()
				small.radius = maxf((shape as CylinderShape3D).radius - 0.25, 0.03)
				small.height = maxf((shape as CylinderShape3D).height - 0.5, 0.05)
			if small == null:
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = small
			q.transform = (col as CollisionShape3D).global_transform
			q.exclude = [body.get_rid()]
			for hit: Dictionary in space.intersect_shape(q, 12):
				var other: Node = hit["collider"]
				if not other is StaticBody3D:
					continue
				var there := _site(other)
				if there == site or str(there.name) in SKIP:
					continue
				var pair := [str(current_scene.get_path_to(site)), str(current_scene.get_path_to(there))]
				pair.sort()
				var key := "%s | %s" % pair
				if not seen.has(key):
					seen[key] = (col as Node3D).global_position.snapped(Vector3.ONE * 0.1)
	for key: String in seen:
		print("CHOQUE ", key, " @ ", seen[key])
	print("OVERLAPS ", seen.size())
	for spec in OS.get_cmdline_user_args():      # x,z: que malhas cobrem este ponto
		var p := spec.split(",")
		for mi: MeshInstance3D in current_scene.find_children("*", "MeshInstance3D", true, false):
			var box := mi.global_transform * mi.get_aabb()
			if box.size.x < 14.0 and box.size.z < 14.0 and Rect2(box.position.x, box.position.z, box.size.x, box.size.z).has_point(Vector2(float(p[0]), float(p[1]))):
				print("MALHA ", spec, " ", current_scene.get_path_to(mi), " ", box.get_center().snapped(Vector3.ONE * 0.1), " ", box.size.snapped(Vector3.ONE * 0.1))
	quit()
