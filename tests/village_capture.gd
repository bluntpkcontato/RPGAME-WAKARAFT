extends SceneTree
## Fotos da vila e do castelo numa abertura só: na câmera do jogo e do alto.
##   godot --disable-vsync --path . --script res://tests/village_capture.gd -- <pasta> [ponto ...]
##   jogo:nome:x:z:zoom   (herói em x,z locais da vila)
##   ar:nome:x:y:z:tx:ty:tz[:fov]   (câmera e alvo locais da vila)
const GameData = preload("res://scripts/game/game_data.gd")


func _initialize() -> void:
	create_timer(100).timeout.connect(func(): quit(2))
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	var t0 := Time.get_ticks_msec()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	print("MUNDO ", Time.get_ticks_msec() - t0, " ms")
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", out.path_join("cap-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(47100 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 6:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	var center := GameData.VILLAGE_CENTER
	var free := Camera3D.new()
	free.far = 600.0
	current_scene.add_child(free)
	print("PARTIDA ", Time.get_ticks_msec() - t0, " ms")
	for spec: String in args.slice(1):
		var p := spec.split(":")
		if p[0] == "noite" or p[0] == "dia":
			director.set("phase", "night" if p[0] == "noite" else "day")
			director.set("phase_time", float(director.get("phase_length")) * 0.4)
			continue
		var air := p[0] == "ar"
		var spot := Vector3(float(p[2]), 0, float(p[4] if air else p[3]))
		director.set("phase_time", float(director.get("phase_length")) * 0.4)
		player.visible = not air
		player.global_position = WorldTerrain.snap(center + (Vector3(0, 0, -20) if air else spot)) + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("health", 99999.0)
		if air:
			free.global_position = center + Vector3(float(p[2]), float(p[3]), float(p[4]))
			free.look_at(center + Vector3(float(p[5]), float(p[6]), float(p[7])))
			free.fov = float(p[8]) if p.size() > 8 else 40.0
			free.make_current()
		else:
			(rig.get_node("Camera3D") as Camera3D).make_current()
			rig.set("_user_zoom", float(p[4]))
			rig.set("_topdown_dist", float(p[4]))
			rig.call("set_target", player, true)
		for i in 14:
			await process_frame
			for layer in current_scene.get_node("Interface").get_children():
				layer.set("visible", false)
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(p[1] + ".png"))
		print("FOTO ", p[1], " ", Time.get_ticks_msec() - t0, " ms, chamadas ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				", tri ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), ", fps ", Performance.get_monitor(Performance.TIME_FPS))
	root.get_node("NetworkManager").call("leave_game")
	quit()
