extends SceneTree
## Quadros por segundo em quatro pontos do mapa (precisa de janela):
##   godot --disable-vsync --path . --script res://tests/fps_spots.gd


func _initialize() -> void:
	create_timer(70).timeout.connect(func(): quit(2))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d := current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = "47555"
	hud.start_host()
	for i in 10:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	for spot: Array in [["clareira", 0.0, 0.0], ["vila", -196.0, -8.0], ["castelo", -196.0, -36.0], ["mata", 11.0, 29.0]]:
		player.global_position = WorldTerrain.snap(Vector3(spot[1], 0, spot[2])) + Vector3.UP * 0.1
		player.set("health", 99999.0)
		rig.call("set_target", player, true)
		await create_timer(1.5).timeout
		var times := []
		for i in 240:
			var t := Time.get_ticks_usec()
			await process_frame
			times.append(Time.get_ticks_usec() - t)
		times.sort()
		print("FPS %s mediana %.0f pior5%% %.0f chamadas %d" % [spot[0], 1e6 / times[120], 1e6 / times[228], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()
