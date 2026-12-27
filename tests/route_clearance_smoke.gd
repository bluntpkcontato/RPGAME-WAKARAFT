extends SceneTree
## The rocks got real collision: no trail may be blocked by one. Sweeps the
## hero's capsule along every map route and checks the spots a player has to
## reach (camp, village square, waystone, cave entrance and gallery).
##   godot --headless --path . --script res://tests/route_clearance_smoke.gd

const WorldTerrain = preload("res://scripts/world/world_terrain.gd")

var _failed := false


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 10:
		await physics_frame
	var space: PhysicsDirectSpaceState3D = current_scene.get_world_3d().direct_space_state
	var ground := (current_scene.get_node("Ground") as StaticBody3D).get_rid()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	query.exclude = [ground]
	var blocked := {}
	var samples := 0
	var routes: Array = current_scene.get_node("Frontier").map_routes()
	for route: PackedVector3Array in routes:
		for i in route.size() - 1:
			var a := route[i]
			var b := route[i + 1]
			var steps := maxi(1, int(Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) / 0.6))
			var side := Vector3(b.z - a.z, 0, a.x - b.x).normalized()
			for s in steps + 1:
				var p := a.lerp(b, float(s) / float(steps))
				samples += 1
				# A trail is blocked only if the hero can't get past by stepping
				# up to 1.2 m aside; grazing a rock at the edge is fine.
				var rock := ""
				var passable := false
				for offset: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
					var at := p + side * offset
					# Lift the capsule a bit off the floor so slopes don't count.
					query.transform = Transform3D(Basis(), Vector3(at.x, WorldTerrain.height_at(at.x, at.z) + 0.95 + 0.25, at.z))
					var hits: Array = space.intersect_shape(query, 4).filter(func(h: Dictionary) -> bool: return h["collider"] is Node and (h["collider"] as Node).has_meta("rock"))
					if hits.is_empty():
						passable = true
						break
					rock = str((hits[0]["collider"] as Node).global_position)
				if not passable:
					blocked[Vector3i(p)] = rock
	print("Route samples: %d" % samples)
	# Sanity: the probe does see rocks (any frontier rock).
	var rock_count := current_scene.get_node("Frontier").get_children().filter(func(n: Node) -> bool: return n.has_meta("rock")).size()
	_check(rock_count > 300, "Rocks carry bodies (%d)" % rock_count)
	var probe_rock: Node3D = current_scene.get_node("Frontier").get_children().filter(func(n: Node) -> bool: return n.has_meta("rock"))[0]
	query.transform = Transform3D(Basis(), probe_rock.global_position + Vector3(0, 0.6, 0))
	_check(space.intersect_shape(query, 8).any(func(h: Dictionary) -> bool: return h["collider"] == probe_rock), "The capsule probe detects a rock it overlaps")
	_check(blocked.is_empty(), "No rock blocks a trail (%d blocked spots: %s)" % [blocked.size(), blocked.keys().slice(0, 8)])
	# Places a hero must be able to stand on.
	for spot: Array in [
		["Camp hearth", Vector3(0, 0, 3)],
		["Village square", Vector3(-196, 0, 4)],
		["Waystone courtyard", Vector3(28, 0, 113)],
		["Old quarry", Vector3(39, 0, -26.5)],
		["Iron Cave mouth", Vector3(93.25, 0, -34.75)],
		["Marsh Den mouth", Vector3(-130.75, 0, 185.25)],
		["Crypt mouth", Vector3(5.25, 0, 137.25)],
	]:
		var at: Vector3 = spot[1]
		query.transform = Transform3D(Basis(), Vector3(at.x, WorldTerrain.height_at(at.x, at.z) + 1.2, at.z))
		var rock_hits: Array = space.intersect_shape(query, 4).filter(func(h: Dictionary) -> bool: return (h["collider"] as Node).has_meta("rock"))
		_check(rock_hits.is_empty(), "%s is free of rocks" % spot[0])
	quit(1 if _failed else 0)


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		_failed = true
