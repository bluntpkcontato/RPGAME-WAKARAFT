extends SceneTree
## Regression: exact terrain patches, live offscreen routines, cart and companion.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	node_added.connect(func(node: Node) -> void:
		if node.name == "GameDirector":
			node.set("autosave", false)
			node.set("character_save_enabled", false)
			node.set("save_path", OS.get_environment("TEMP").path_join("ecos-perf-test-%d.save" % OS.get_process_id())))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	var ground := current_scene.get_node("Ground") as StaticBody3D
	var tris := 0
	var patch_count := 0
	var seams := {}
	var exact := true
	for child in ground.get_children():
		if not child.has_meta("terrain_render_chunk"):
			continue
		patch_count += 1
		var arrays: Array = child.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		for i in v.size():
			var key := Vector2(v[i].x, v[i].z)
			if seams.has(key):
				var old: Array = seams[key]
				exact = exact and old[0] == v[i] and old[1] == n[i] and old[2] == uv[i]
			else:
				seams[key] = [v[i], n[i], uv[i]]
	check(patch_count > 100, "terrain divided into independent render patches")
	check(tris == (WorldTerrain.GRID_W-1)*(WorldTerrain.GRID_D-1)*2, "exact original triangle count: %d" % tris)
	check(exact and seams.size() == WorldTerrain.GRID_W*WorldTerrain.GRID_D, "identical shared position, normal and UV at seams")
	check(ground.get_node("CollisionShape3D").shape is ConcavePolygonShape3D, "original exact terrain collider")
	root.get_node("NetworkManager").host_game(47593, "PerformanceQA", {"class":"druid"})
	await physics_frame
	await physics_frame
	var player := current_scene.get_node("Players/1") as Node3D
	player.global_position = WorldTerrain.snap(Vector3(-42, 0, 300), 0.1)
	player.reset_physics_interpolation()
	director.phase = "day"
	director.running = true
	director.phase_time = director.phase_length * 0.4
	var residents := {}
	for body: Node in get_nodes_in_group("npc_bodies"):
		var npc := body.get_parent() as Node3D
		if npc != null and npc.global_position.distance_to(player.global_position) > 100:
			residents[npc] = npc.global_position
	var wagon: Variant = current_scene.get_node("OrchardWagon")
	wagon._pause = 0.0
	director.spirits.summon(player)
	var start: float = wagon._distance
	for i in 300:
		await physics_frame
	var moving := 0
	var active := true
	for npc: Node3D in residents:
		if is_instance_valid(npc):
			active = active and npc.process_mode != Node.PROCESS_MODE_DISABLED
			if npc.global_position.distance_to(residents[npc]) > 0.15:
				moving += 1
	check(active and not residents.is_empty(), "remote NPC logical parents remain active")
	check(moving > 0, "%d remote NPCs changed position" % moving)
	check(wagon._distance > start, "remote cart continues along route")
	check(director.spirits.has_spirit(1), "companion simulation remains alive")
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-196, 45, 4), Vector3(-196, -10, 4), 1)
	var space := ground.get_world_3d().direct_space_state
	var hit := space.intersect_ray(ray)
	var excluded: Array[RID] = []
	# Buildings/fountain above a terrain point are valid hits but irrelevant to
	# this ground-only test. Exclude those colliders and test the actual floor.
	for i in 20:
		if hit.is_empty() or hit.collider == ground:
			break
		excluded.append(hit.rid)
		ray.exclude = excluded
		hit = space.intersect_ray(ray)
	check(not hit.is_empty() and hit.collider == ground and absf(hit.position.y - WorldTerrain.height_at(-196, 4)) < 0.2, "terrain collision matches world height")
	print("PERFORMANCE WORLD ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(failures)

func check(ok: bool, detail: String) -> void:
	print("PASS " if ok else "FAIL ", detail)
	if not ok:
		failures += 1
