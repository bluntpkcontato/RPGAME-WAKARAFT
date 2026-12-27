extends SceneTree
## Fotos dos lugares novos no jogo real (janela, câmera do jogo).
## godot --path . --script res://tests/far_places_capture.gd -- <pasta absoluta> [filtro] [noite]

const SHOTS := [
	["mist_1", Vector3(-150, 0, -164), 26.0], ["mist_2", Vector3(-165, 5, -171), 24.0], ["mist_3", Vector3(-180, 0, -194), 26.0], ["mist_4", Vector3(-164, 0, -174), 38.0],
	["tower_1", Vector3(112, 0, -158), 30.0], ["tower_2", Vector3(112, 0, -176), 24.0], ["tower_3", Vector3(112, 0, -183), 16.0], ["tower_4", Vector3(113, 0, -181), 44.0], ["mist_5", Vector3(-166, 5, -194), 24.0],
	["abbey_1", Vector3(-190, 0, 120), 26.0], ["abbey_2", Vector3(-190, 0, 105), 20.0], ["abbey_3", Vector3(-186, 0, 112), 40.0], ["abbey_4", Vector3(-188, 0, 102), 44.0],
	["mill_1", Vector3(-188, 0, 210), 28.0], ["mill_2", Vector3(-176, 0, 211), 22.0], ["mill_3", Vector3(-188, 0, 208), 40.0], ["mill_4", Vector3(-194.5, 0, 197), 46.0],
	["hills_1", Vector3(118, 0, 206), 44.0], ["hills_2", Vector3(107, 0, 226), 24.0], ["hills_3", Vector3(114, 0, 213), 28.0], ["hills_4", Vector3(104, 0, 194), 28.0],
	["island_1", Vector3(78, 0, 396), 40.0], ["island_2", Vector3(76, 0, 406), 24.0], ["island_3", Vector3(72, 0, 391), 22.0], ["island_4", Vector3(84, 0, 388), 24.0],
]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var pick: String = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var t0 := Time.get_ticks_msec()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	print("LOAD ms=", Time.get_ticks_msec() - t0)
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", out.path_join("teste-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(57500 + OS.get_process_id() % 400)
	hud.start_host()
	for i in 10:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	if args.size() > 2:
		director.call("_enter_phase", "night")
		director.set("phase_time", float(director.get("phase_length")) * 0.4)
	for shot: Array in SHOTS:
		if not pick.is_empty() and not str(shot[0]).begins_with(pick):
			continue
		var at: Vector3 = shot[1]
		player.global_position = WorldTerrain.snap(at, 0.4) if at.y < 1.0 else at
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("health", 99999.0)
		rig.set("_user_zoom", shot[2])
		rig.call("set_target", player, true)
		for i in 45:
			await process_frame
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(str(shot[0]) + ".png"))
		print("SHOT ", shot[0], " y=%.2f" % player.global_position.y, " fps=", Engine.get_frames_per_second(), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()
