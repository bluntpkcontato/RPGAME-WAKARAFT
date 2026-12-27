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
	hud.port_input.text = "57483"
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
	player.global_position = WorldTerrain.snap(Vector3(-196, 0, 9), 0.1)
	rig.set("_user_zoom", 18.0)
	rig.call("set_target", player, true)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	var hero: Variant = player.find_children("*", "Node3D", true, false).filter(func(q: Node) -> bool: return q.has_method("apply_appearance"))[0]
	var app: Dictionary = hero.appearance.duplicate()
	for slot: String in ["top", "bottom", "gloves", "feet"]:
		app[slot] = "real"
	hero.apply_appearance(app)
	await frames(60)
	var springs := current_scene.find_children("PanoSolto", "SkeletonModifier3D", true, false)
	var clothes: Array = []
	for v: Node in current_scene.find_children("*", "Node3D", true, false):
		if v.has_meta("uniform"):
			for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
				if m.mesh != null and m.visible and m.mesh.get_surface_count() > 2:
					clothes.append(m)
	var worn: Array = []
	for id: String in hero._worn_outfits:
		worn.append_array(hero._worn_outfits[id])
	print("PANO molas ", springs.size(), " roupas ", clothes.size(), " heroi ", worn.size())
	var res := {}
	var modes := ["tudo", "sem_mola", "sem_roupa_npc", "sem_roupa_heroi", "heroi_lod1"]
	for round in 4:
		for mode: String in modes:
			for x: Node in springs: x.active = mode != "sem_mola"
			for x: Node in clothes: x.visible = mode != "sem_roupa_npc"
			for x: Node in worn:
				x.visible = mode != "sem_roupa_heroi"
				x.lod_bias = 1.0 if mode == "heroi_lod1" else 14.0
			await frames(8)
			var a := {"ms": 0.0, "gpu": 0.0, "prims": 0.0, "sombra": 0.0}
			var t := Time.get_ticks_usec()
			for i in 50:
				await process_frame
				a.gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp) / 50.0
				a.prims += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 50.0
				a.sombra += root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME) / 50.0
			a.ms = (Time.get_ticks_usec() - t) / 50000.0
			if not res.has(mode): res[mode] = []
			res[mode].append(a)
	for mode: String in modes:
		var line := "PANO %s" % mode
		for k: String in ["ms", "gpu", "prims", "sombra"]:
			var vals: Array = res[mode].map(func(x: Dictionary) -> float: return x[k])
			vals.sort()
			line += "  %s %.2f" % [k, (vals[1] + vals[2]) / 2.0]
		print(line)
	quit()

func frames(n: int) -> void:
	for i in n:
		await process_frame


func _isolate_save(node: Node) -> void:
	if node.name == "GameDirector":
		node.set("autosave", false)
		node.set("character_save_enabled", false)
		node.set("save_path", OS.get_environment("TEMP").path_join("ecos-perf-world-%d.save" % OS.get_process_id()))