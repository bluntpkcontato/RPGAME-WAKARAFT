extends SceneTree
## Brenna, a armeira da Vila Galhada: confere chão e vão livre, fotografa e abre a conversa.
##   godot --path . --resolution 1280x720 --script res://tests/snow_armorer_capture.gd -- <pasta absoluta> [classe]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.autosave = false
	director.character_save_enabled = false
	var class_id: String = args[1] if args.size() > 1 else "guardian"
	root.get_node("NetworkManager").host_game(47100 + OS.get_process_id() % 300, "Teste", {"class": class_id, "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	for i in 10:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	director.phase_time = float(director.phase_length) * 0.4
	director.progress[1]["xp"] = 9000000
	var npc := current_scene.find_child("SnowArmorer", true, false) as Node3D
	var at := npc.global_position
	player.global_position = WorldTerrain.snap(at - npc.global_basis.z * 2.0, 0.3)
	player.reset_physics_interpolation()
	rig.set("_user_zoom", 9.0)
	rig.call("set_target", player, true)
	for i in 40:
		await process_frame
		for enemy in director.get_enemies():
			enemy.queue_free()
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.6
	cap.height = 1.4
	q.shape = cap
	q.collision_mask = 1
	q.transform = Transform3D(Basis(), at + Vector3.UP * 1.05)
	var hits := npc.get_world_3d().direct_space_state.intersect_shape(q, 8).filter(func(h: Dictionary) -> bool: return not npc.is_ancestor_of(h["collider"]) and h["collider"] != player)
	print("ARMEIRA %s y=%.2f chao=%.2f encostado=%s" % ["PASS" if hits.is_empty() else "FAIL", at.y, WorldTerrain.height_at(at.x, at.z), hits.map(func(h: Dictionary) -> String: return str(h["collider"].get_path()))])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("armeira.png"))
	player.call("_open_menu", npc, npc.call("interaction_info", player))
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("armeira_conversa.png"))
	quit(0 if hits.is_empty() else 1)
