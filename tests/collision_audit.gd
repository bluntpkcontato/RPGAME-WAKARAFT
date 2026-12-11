extends SceneTree
## Audit: every solid-looking prop in the world (trees, rocks, ruins, houses,
## fences...) must have a physics body on the scenery layer, and the physical
## ground must match the drawn ground. Prints what is missing.
##   godot --headless --path . --script res://tests/collision_audit.gd

const WorldTerrain = preload("res://scripts/world/world_terrain.gd")

var _space: PhysicsDirectSpaceState3D
var _misses := {}
var _checked := 0
var _ground_rid: RID


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Auditoria"
	hud.port_input.text = "57521"
	hud.start_host()
	for i in 20:
		await physics_frame
	_space = current_scene.get_world_3d().direct_space_state
	_ground_rid = (current_scene.get_node("Ground") as StaticBody3D).get_rid()
	_walk(current_scene)
	var total := 0
	var keys := _misses.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(_misses[a]["count"]) > int(_misses[b]["count"]))
	for key: String in keys:
		total += int(_misses[key]["count"])
		print("MISSING %4d  %s  e.g. %s" % [_misses[key]["count"], key, _misses[key]["at"]])
	print("PROPS CHECKED %d, WITHOUT COLLISION %d" % [_checked, total])
	var sunk := _ground()
	quit(0 if total == 0 and sunk == 0 else 1)


func _walk(node: Node) -> void:
	for child in node.get_children():
		_walk(child)
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null and (node as MeshInstance3D).is_visible_in_tree():
		_probe(node, (node as MeshInstance3D).global_transform * (node as MeshInstance3D).mesh.get_aabb())
	# MultiMesh instance transforms read back as identity without a renderer,
	# so batched decoration (Wilds trees, forest stones) is not audited here.


func _probe(node: Node, box: AABB) -> void:
	var path := str(node.get_path())
	for skip: String in ["Players", "Enemies", "Fx", "Interface", "CameraRig", "Ground", "BuildGhost", "Ambient", "Sky", "Water", "Rift", "Drops", "Trail"]:
		if path.contains("/" + skip):
			return
	# Solid-looking: at least 1 m tall, a prop-sized footprint, standing on the ground.
	if box.size.y < 1.0 or box.size.x > 14.0 or box.size.z > 14.0 or maxf(box.size.x, box.size.z) < 0.35:
		return
	var center := box.get_center()
	var ground := WorldTerrain.height_at(center.x, center.z)
	if box.position.y > ground + 1.0:
		return # canopy pieces, floating decor, lamps on posts
	_checked += 1
	var half := maxf(box.size.x, box.size.z) * 0.5 + 2.5
	for lift: float in [0.5, 0.95]:
		var y := maxf(box.position.y, ground) + minf(lift + 0.05, box.size.y * lift)
		for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(1, 0, 1).normalized(), Vector3(1, 0, -1).normalized()]:
			for sign: float in [1.0, -1.0]:
				var from := Vector3(center.x, y, center.z) - axis * half * sign
				var query := PhysicsRayQueryParameters3D.create(from, from + axis * half * 2.0 * sign, 1)
				query.exclude = [_ground_rid]
				var hit := _space.intersect_ray(query)
				if not hit.is_empty() and box.grow(0.5).has_point(hit["position"]):
					return
	# Half-buried pieces (rocks sunk into a cliff): try straight down too.
	var down := PhysicsRayQueryParameters3D.create(Vector3(center.x, box.end.y + 1.0, center.z), Vector3(center.x, box.position.y - 0.5, center.z), 1)
	down.exclude = [_ground_rid]
	var top := _space.intersect_ray(down)
	if not top.is_empty() and box.grow(0.5).has_point(top["position"]):
		return
	var key := _label(node)
	if not _misses.has(key):
		_misses[key] = {"count": 0, "at": ""}
	_misses[key]["count"] = int(_misses[key]["count"]) + 1
	if OS.get_cmdline_user_args().has("--list"):
		print("  miss %s at %s size %s" % [key, Vector3i(center), box.size])


func _label(node: Node) -> String:
	var parts := str(node.get_path()).split("/")
	var short: Array[String] = []
	for part: String in parts.slice(3, mini(parts.size(), 6)):
		var clean := part.rstrip("0123456789_")
		short.append(clean)
	var mesh_name := ""
	if node is MeshInstance3D:
		mesh_name = (node as MeshInstance3D).mesh.resource_name
	return "/".join(short) + (" [%s]" % mesh_name if not mesh_name.is_empty() else "")


func _ground() -> int:
	var bad := 0
	var worst := 0.0
	var worst_at := Vector3.ZERO
	var holes := 0
	var x := float(WorldTerrain.MIN_X) + 2.0
	while x < float(WorldTerrain.MAX_X) - 2.0:
		var z := float(WorldTerrain.MIN_Z) + 2.0
		while z < float(WorldTerrain.MAX_Z) - 2.0:
			var drawn := WorldTerrain.height_at(x, z)
			var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, drawn + 40.0, z), Vector3(x, drawn - 40.0, z), 1))
			if hit.is_empty():
				holes += 1
			else:
				var diff: float = drawn - float(hit["position"].y)
				if diff > 0.15:
					# The physical floor lies below the drawn ground: feet sink.
					bad += 1
					if diff > worst:
						worst = diff
						worst_at = Vector3(x, drawn, z)
			z += 1.5
		x += 1.5
	print("GROUND below drawn ground (>0.15 m): %d points, worst %.2f m at %s; holes: %d" % [bad, worst, worst_at, holes])
	return bad + holes
