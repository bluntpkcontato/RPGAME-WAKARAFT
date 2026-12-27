extends SceneTree
## Real import/material, harvesting/regrowth and grass-wake integration checks.
## godot --headless --path . --script res://tests/vegetation_smoke.gd

const Nature = preload("res://scripts/world/stylized_nature.gd")
var failures := 0

func _initialize() -> void:
	await _run()
	print("VEGETATION ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func check(ok: bool, label: String) -> void:
	print("  ", "ok  " if ok else "FAIL  ", label)
	if not ok:
		failures += 1

func _run() -> void:
	for file: String in ["CommonTree_1", "Pine_2", "Bush_Common", "Fern_1"]:
		var mesh := Nature.mesh(file, 3.0, file in ["CommonTree_1", "Pine_2"])
		check(mesh != null and is_equal_approx(mesh.get_aabb().size.y, 3.0), file + " imported and normalized to metres")
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface) as ShaderMaterial
			check(material != null and material.get_shader_parameter("albedo_texture") != null, file + " preserves surface texture")
		check(mesh == Nature.mesh(file, 3.0, file in ["CommonTree_1", "Pine_2"]), file + " shares cached geometry")
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Vegetação"
	hud.port_input.text = "57469"
	hud.start_host()
	await frames(10)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var tree := current_scene.get_node("StarterClearing/Woodland/Harvest_Tree_00") as Node3D
	var mesh_node := tree.get_node("Visual").get_child(0) as MeshInstance3D
	check(mesh_node.mesh.get_surface_count() > 1 and mesh_node.material_override == null, "Harvestable tree retains bark and interactive canopy materials")
	player.global_position = tree.global_position + Vector3(0.0, 0.1, 0.65)
	player.reset_physics_interpolation()
	await frames(3)
	var wood_before: int = director.get("stash")["wood"]
	for hit in int(tree.get("max_hits")):
		tree.rpc_id(1, "request_harvest")
	await frames(3)
	check(tree.get("depleted") and not tree.get_node("Visual").visible and tree.get_node("Remains").visible, "Chopping removes canopy and leaves the stump")
	check(int(director.get("stash")["wood"]) > wood_before, "Chopping awards wood through the host")
	tree.call("regrow")
	await frames(3)
	check(not tree.get("depleted") and tree.get_node("Visual").visible, "Dawn restores the textured tree")
	var wilds := current_scene.get_node("Frontier/Wilds")
	var chunks: Dictionary = wilds.get("_chunk_instances")
	var chosen: MultiMeshInstance3D
	for batches: Array in chunks.values():
		for batch: MultiMeshInstance3D in batches:
			if str(batch.name).begins_with("grass_"):
				chosen = batch
				break
		if chosen != null:
			break
	check(chosen != null, "Ground cover exists in spatial batches")
	if chosen != null and DisplayServer.get_name() != "headless":
		var at := chosen.multimesh.get_instance_transform(0).origin
		wilds.call("clear_area", at, 1.2)
		await frames(3)
		var cleared := chosen.multimesh.get_instance_transform(0)
		check(cleared.origin.y < -90.0 and not is_zero_approx(cleared.basis.get_scale().x), "Building clearance hides plants without singular shader transforms")
	# Exercise the actual wake controller with a cosmetic target, without
	# collision/camera input affecting the displacement assertions.
	var rig := current_scene.get_node("CameraRig")
	var wake := rig.get_node("FoliageInteraction")
	wake.set_process(false)
	var walker := Node3D.new()
	root.add_child(walker)
	rig.set("_target", walker)
	wake.call("reset")
	wake.call("_process", 0.016)
	walker.position.x = 0.6
	walker.reset_physics_interpolation()
	wake.call("_process", 0.016)
	var trodden: Vector3 = walker.position
	check(not pressed(wake, trodden, 0.5), "Half a stride does not press the grass yet")
	for i in 3:
		walker.position.x += 0.1
		walker.reset_physics_interpolation()
		wake.call("_process", 0.05)
	trodden = walker.position
	wake.call("_process", 0.15)
	check(pressed(wake, trodden, 0.5), "Walking presses the grass under each step")
	check(not pressed(wake, trodden + Vector3(0, 0, 1.2), 0.3), "Grass beside the walker stays up (no bubble)")
	wake.call("_process", 4.0)
	check(not pressed(wake, trodden, 0.5), "Grass recovers after the character passes")
	walker.position.x = 80.0
	walker.reset_physics_interpolation()
	wake.call("_process", 0.016)
	check(not pressed(wake, walker.position, 1.0), "Teleports do not flatten a trail across the map")
	rig.call("set_target", player, true)
	walker.queue_free()
	hud.leave_button.pressed.emit()
	await frames(3)

func pressed(wake: Node, at: Vector3, radius: float) -> bool:
	for x in range(-8, 9):
		for z in range(-8, 9):
			var spot := Vector3(x, 0, z) * radius / 8.0
			if spot.length() <= radius and float(wake.call("pressure_at", at + spot)) > 0.35:
				return true
	return false


func frames(count: int) -> void:
	for i in count:
		await process_frame
