extends SceneTree
## O mesmo mato em cada qualidade: foto e tempo da placa, para comparar o visual e o peso.
##   godot --path . --script res://tests/quality_compare.gd -- <pasta> [antigo]
## "antigo": mede também o Baixo e o Médio como eram até 26/12/2026 (borrados, Baixo sem sombra nem brilho).
const Terrain := preload("res://scripts/world/world_terrain.gd")
const SPOTS := {"mirante": Vector3(88, 0, -72), "pomar": Vector3(-90, 0, 14)}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1920, 1080)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "druid", "race": "human"})
	hud.name_input.text = "Foto"
	hud.port_input.text = "57893"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count() == 0:
		await create_timer(0.05).timeout
	var player: Node3D = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.call("_enter_phase", "day")
	var rq := root.get_node("RenderQuality")
	rq.call("set_vsync", false, false)
	player.set("max_health", 1e6)
	player.set("health", 1e6)
	var sun := current_scene.get_node("Sun") as DirectionalLight3D
	var modes := ["high", "medium", "low"]
	if args.size() > 1:
		modes += ["medium+antigo", "low+antigo"]
	for spot: String in SPOTS:
		player.global_position = Terrain.snap(SPOTS[spot]) + Vector3(0, 0.3, 0)
		current_scene.get_node("CameraRig").call("set_target", player, true)
		await create_timer(4.0).timeout
		for mob: Node in get_nodes_in_group("enemies"):
			mob.queue_free()
		for mode: String in modes:
			rq.call("set_quality", mode.get_slice("+", 0), false)
			var env := (current_scene.find_child("WorldEnvironment", true, false) as WorldEnvironment).environment
			if mode.contains("antigo"):
				root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				if mode.begins_with("low"):
					sun.shadow_enabled = false
					env.glow_enabled = false
			Engine.max_fps = 0
			await create_timer(1.5).timeout
			var view := root.get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(view, true)
			var gpu: Array[float] = []
			var start := Time.get_ticks_usec()
			while Time.get_ticks_usec() - start < 2500000:
				await process_frame
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			var ms := (Time.get_ticks_usec() - start) / 1000.0 / gpu.size()
			gpu.sort()
			print("%s %-24s quadro %.2f ms (%.0f FPS)  placa %.2f ms  chamadas %d" % [spot, mode, ms, 1000.0 / ms, gpu[gpu.size() / 2],
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [spot, mode]))
	quit()
