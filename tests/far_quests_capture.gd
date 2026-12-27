extends SceneTree
## Fotos dos moradores e achados no jogo real, com a interface.
## godot --path . --script res://tests/far_quests_capture.gd -- <pasta absoluta> [filtro]
const FarQuests = preload("res://scripts/game/far_quests.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var pick: String = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", out.path_join("teste-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(57000 + OS.get_process_id() % 400)
	hud.start_host()
	for i in 10:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	var q: Node = director.get("quests")
	var journal: Node = get_first_node_in_group("journal")
	var shots: Array = []
	for npc: Node3D in get_nodes_in_group("field_quest_npcs"):
		if FarQuests.QUESTS.has(npc.get("quest_id")):
			shots.append(["npc_" + str(npc.get("quest_id")), npc])
	for find: Node3D in get_nodes_in_group("far_finds"):
		shots.append([str(find.name).to_lower(), find])
	for shot: Array in shots:
		var node: Node3D = shot[1]
		if not pick.is_empty() and not Array(pick.split(",")).any(func(w: String) -> bool: return str(shot[0]).contains(w)):
			continue
		q.call("restore", {})
		var id := str(node.get("quest_id")) if node.get("quest_id") != null else ""
		if str(shot[0]).begins_with("find"):
			q.get("side_quest_stage")[id] = 1
			for i in int(node.get("step")):
				q.get("far_found")["%s:%d" % [id, i]] = true
		player.global_position = node.global_position + Vector3(1.1, 0.35, 1.3)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("health", 99999.0)
		rig.set("_user_zoom", 14.0)
		rig.call("set_target", player, true)
		for i in 40:
			await process_frame
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(str(shot[0]) + ".png"))
		if str(shot[0]).begins_with("npc") or str(shot[0]) in ["lore_abbey_tomb_3", "find_tower_diary_0"]:
			if str(shot[0]).begins_with("npc"):
				call_group("journal", "talk", player, node, {"kind": "side_quest"})
			else:
				node.rpc_id(1, "request_search")
			for i in 70:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("fala_" + str(shot[0]) + ".png"))
			journal.call("close")
		elif str(shot[0]).begins_with("find"):
			node.rpc_id(1, "request_search")
			for i in 25:
				await process_frame
			journal.call("close")
			for i in 25:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("depois_" + str(shot[0]) + ".png"))
	quit()
