extends SceneTree
## Compara o tempo de quadro (CPU e placa) do Altar do Inverno com a Cripta e a vila, na mesma execução.

const Maps = preload("res://scripts/world/cave_maps.gd")


func _initialize() -> void:
	create_timer(110.0).timeout.connect(func() -> void: quit(2))
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	root.get_node("NetworkManager").call("host_game", 47100 + randi() % 300, "Gelo", {"class": "guardian"})
	await create_timer(1.0).timeout
	Engine.max_fps = 0
	var player := current_scene.get_node("Players/1") as Node3D
	var caves: Node3D = director.get("caves")
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	# Rodadas curtas e alternadas; fica a melhor de cada lugar, a menos suja por outros programas.
	var best := {}
	for round_i in 5:
		for spot: Array in [["vila", WorldTerrain.snap(Vector3(18, 0, 6), 0.1)], ["cripta", Maps.to_world("cripta", 11, 18)],
				["gelo ponte", Maps.to_world("altar", 11, 22)], ["gelo altar", Maps.to_world("altar", 11, 7)]]:
			caves.call("place", player, (spot[1] as Vector3) + Vector3(0, 0.1, 0))
			player.set("_invulnerable", 999.0)
			for i in 15:
				await process_frame
			var gpu: Array[float] = []
			for i in 25:
				await process_frame
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			gpu.sort()
			best[spot[0]] = minf(best.get(spot[0], INF), gpu[12])
		print("BENCH rodada %d, melhor até aqui (ms de placa): %s" % [round_i + 1, best])
	quit()
