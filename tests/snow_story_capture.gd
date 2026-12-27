extends "res://tests/snow_story_smoke.gd"
## Fotos do Capítulo II: Rei Baltar, a conversa, a pedra raspada, a aurora vermelha e a guarda-eco.
##   godot --path . --fixed-fps 30 --script res://tests/snow_story_capture.gd -- <pasta absoluta> [noite]


func _run() -> void:
	await _start()
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	for id: String in ["snow_fire", "snow_hunter", "snow_patrol", "snow_yeti", "snow_crown", "snow_chief"]:
		quests.get("side_quest_stage")[id] = 3
	quests.get("side_quest_stage")["snow_king"] = 1
	if not "noite" in OS.get_cmdline_user_args():      # "noite": só a guarda-eco e a aurora
		var king := _contact(Story.BALTAR)
		await _wait(5)
		player.global_position = WorldTerrain.snap(king.global_position + Vector3(2.2, 0, 1.4), 0.2)
		await _shot("baltar", 7.0)
		journal.call("talk", player, king, king.call("interaction_info", player))
		await _wait(3)
		await _shot("conversa", 7.0)
		journal.get("_scene_at")["snow_king:2"] = 3
		journal.call("_refresh")
		await _shot("escolha", 7.0)
		journal.call("close")
		for f: Node3D in get_nodes_in_group("far_finds"):
			if f.get("lore_id") == "winter_altar_words":
				player.global_position = WorldTerrain.snap(f.global_position + Vector3(1.6, 0, 1.6), 0.2)
		await _shot("pedra", 9.0)
	quests.get("side_quest_stage")["snow_wall"] = 3
	director.call("_enter_phase", "night")
	player.global_position = WorldTerrain.snap(Vector3(-50, 0, -940), 0.2)
	for i in 200:
		await process_frame
		player.set("health", 99999.0)
		if _guards().any(func(g: Node) -> bool: return g.has_meta("echo_left_at")):
			break
	await RenderingServer.frame_post_draw
	for i in 5:
		root.get_texture().get_image().save_png(_out.path_join("golpe_%d.png" % i))
		await _wait(8)
	for e: Node in director.call("get_enemies"):
		e.queue_free()
	player.global_position = WorldTerrain.snap(SnowMap.world(SnowMap.SANCTUARY + Vector2(2, 4)), 0.3)
	await _shot("santuario", 20.0)
	_finished = true
