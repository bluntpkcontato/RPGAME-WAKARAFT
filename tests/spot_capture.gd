extends SceneTree
## Fotos de pontos quaisquer do mapa, na câmera do jogo e sem interface.
##   godot --path . --script res://tests/spot_capture.gd -- <pasta> nome,x,z,zoom ...


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", out.path_join("spot-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47100 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 10:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	for spec: String in args.slice(1):
		var part := spec.split(",")
		player.global_position = WorldTerrain.snap(Vector3(float(part[1]), 0, float(part[2]))) + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("health", 99999.0)
		rig.set("_user_zoom", float(part[3]))
		rig.call("set_target", player, true)
		for i in 18:
			await process_frame
			for layer in current_scene.get_node("Interface").get_children():
				layer.set("visible", false)
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(part[0] + ".png"))
		print("SHOT ", part[0], " ", player.global_position)
	root.get_node("NetworkManager").call("leave_game")
	quit()
