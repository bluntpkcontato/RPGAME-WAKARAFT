extends SceneTree
## Capturas em janela dos marcos de viagem, na câmera do jogo.
##   godot --path . --script res://tests/travel_stone_capture.gd -- <pasta>

const Travel = preload("res://scripts/game/fast_travel.gd")


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", out.path_join("travel-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = "47497"
	hud.start_host()
	for i in 12:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	var shots: Array = []
	for id: String in Travel.POINTS:
		shots.append([id, 24.0, false])
	shots.append(["village", 13.0, false])
	shots.append(["ruins", 16.0, true])
	for s: Array in shots:
		if s[2]:
			director.call("_enter_phase", "night")
			director.set("phase_time", float(director.get("phase_length")) * 0.4)
		var stone := current_scene.get_node("TravelStone_" + str(s[0])) as Node3D
		# Mesmo ponto em que a viagem deixa o herói.
		player.global_position = WorldTerrain.snap(stone.global_position + Vector3(0, 0, 2.6)) + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("health", 99999.0)
		rig.set("_user_zoom", float(s[1]))
		rig.call("set_target", player, true)
		for i in 50:
			await process_frame
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		await RenderingServer.frame_post_draw
		var title := "%s_%d%s" % [s[0], int(s[1]), "_noite" if s[2] else ""]
		root.get_texture().get_image().save_png(out.path_join(title + ".png"))
		print("SHOT ", title, " camera=", root.get_camera_3d().global_position - player.global_position, " herói=", player.global_position - stone.global_position)
	root.get_node("NetworkManager").call("leave_game")
	quit()
