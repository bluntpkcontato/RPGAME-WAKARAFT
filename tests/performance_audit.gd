extends SceneTree
## Reproducible real-render benchmark (no save writes; same quality and resolution).
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
const PerfCounters = preload("res://scripts/core/perf_counters.gd")
const SPOTS := [
	["cidade", Vector3(-196, 0, 9)],
	["floresta", Vector3(12, 0, 30)],
	["estrada", Vector3(-98, 0, 12)],
	["porto", Vector3(-42, 0, 300)],
	["combate", Vector3(12, 0, 30)],
	["companheiro", Vector3(12, 0, 30)],
]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if args.size() > 0 else "run"
	var n := int(args[1]) if args.size() > 1 else 90
	var controlled := args.has("controlled")
	if controlled and label == "live_reference":
		VisualSleep.enabled = false
		WorldTerrain.render_chunks_enabled = false
	PerfCounters.enabled = true
	root.size = Vector2i(1280, 720)
	seed(5527)
	await process_frame
	var rq := root.get_node_or_null("RenderQuality")
	if rq != null:
		rq.call("set_display_mode", "windowed", false)
		rq.call("set_quality", "high", false)
		rq.call("set_vsync", false, false)
		rq.call("set_show_fps", false, false)
	root.size = Vector2i(1280, 720)
	Engine.max_fps = 0
	node_added.connect(_isolate_save)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("character_save_dir", OS.get_environment("TEMP").path_join("ecos-perf-%d" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "PerfilPerformance"
	hud.port_input.text = "57476"
	hud.start_host()
	await frames(15)
	var player := current_scene.get_node_or_null("Players/1") as CharacterBody3D
	if player == null:
		push_error("Benchmark: player missing")
		quit(1)
		return
	if controlled:
		director.set("_wild_timer", 1000000.0)
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("PERF_CONFIG ", JSON.stringify({"run":label,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"size":str(root.size),"scale":root.scaling_3d_scale,"msaa":root.msaa_3d,"cpu":OS.get_processor_name()}))
	for spot: Array in SPOTS:
		player.global_position = WorldTerrain.snap(spot[1], 0.1)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		rig.set("_user_zoom", 18.0)
		rig.call("set_target", player, true)
		director.set("phase_time", float(director.get("phase_length")) * 0.4)
		if spot[0] == "combate":
			for i in 8:
				var p: Vector3 = player.global_position + Vector3(cos(i * TAU / 8), 0, sin(i * TAU / 8)) * 5.0
				director.call("_spawn_creature", "wolf" if i % 2 == 0 else "goblin", WorldTerrain.snap(p, 0.1))
		if spot[0] == "companheiro":
			director.get("spirits").call("summon", player)
		await frames(30)
		PerfCounters.reset()
		var wall: Array[float] = []
		var sum := {}
		var keys := {"cpu_render_ms":0.0,"gpu_render_ms":0.0,"process_ms":0.0,"physics_ms":0.0,"draw_calls":0.0,"primitives":0.0,"rendered_objects":0.0,"shadow_calls":0.0,"shadow_primitives":0.0,"ram_mb":0.0,"vram_mb":0.0}
		for i in n:
			# Continuous movement on the road; keep the other cameras fixed to the player.
			if spot[0] == "estrada":
				player.global_position = WorldTerrain.snap(spot[1] + Vector3(i * 0.04, 0, 0), 0.1)
			var t := Time.get_ticks_usec()
			await process_frame
			wall.append((Time.get_ticks_usec()-t)/1000.0)
			sum = {"cpu_render_ms":RenderingServer.viewport_get_measured_render_time_cpu(vp),"gpu_render_ms":RenderingServer.viewport_get_measured_render_time_gpu(vp),"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,"physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,"draw_calls":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"primitives":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"rendered_objects":root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME),"shadow_calls":root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"shadow_primitives":root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),"ram_mb":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,"vram_mb":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0}
			for k in keys:
				keys[k] += sum[k]
		wall.sort()
		var total := 0.0
		var slow := 0.0
		var tail := maxi(1, ceili(n * 0.01))
		for i in n:
			total += wall[i]
			if i >= n-tail:
				slow += wall[i]
		for k in keys:
			keys[k] /= n
		keys.merge({"scenario":spot[0],"frames":n,"mean_ms":total/n,"fps_avg":1000.0*n/total,"fps_min":1000.0/wall[-1],"fps_1pct_low":1000.0*tail/slow,"p99_ms":wall[mini(n-1,ceili(n*0.99)-1)]})
		keys["visual_script_ms"] = PerfCounters.usec / 1000.0 / n
		keys["visual_script_calls"] = PerfCounters.calls / float(n)
		keys["npcs_logical"] = get_nodes_in_group("npc_bodies").size()
		keys["enemies_logical"] = get_nodes_in_group("enemies").size()
		print("PERF_RESULT ", JSON.stringify(keys))
	quit()

func frames(n: int) -> void:
	for i in n:
		await process_frame


func _isolate_save(node: Node) -> void:
	if node.name == "GameDirector":
		node.set("autosave", false)
		node.set("character_save_enabled", false)
		node.set("save_path", OS.get_environment("TEMP").path_join("ecos-perf-world-%d.save" % OS.get_process_id()))