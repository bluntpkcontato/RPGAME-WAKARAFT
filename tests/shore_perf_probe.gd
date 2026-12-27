extends SceneTree
## Média de quadro (ms) no litoral, na cachoeira e com o golem; rode em janela.
## godot --path . --script res://tests/shore_perf_probe.gd

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Medida"
	hud.port_input.text = "57475"
	hud.start_host()
	await frames(10)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	# Liga e desliga as plantas novas no MESMO processo, alternando, para outros
	# programas abertos pesarem igual nos dois lados.
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var shore: Array[MultiMeshInstance3D] = []
	var chunks: Dictionary = get_first_node_in_group("wilds").get("_chunk_instances")
	for chunk: Vector2i in chunks:
		if chunk.y >= 9 or chunk.y <= -6:
			for inst: MultiMeshInstance3D in chunks[chunk]:
				shore.append(inst)
	var only := OS.get_cmdline_user_args()
	for spot: Array in [["praia_oeste", Vector3(-120, 0, 296)], ["porto_oeste", Vector3(-42, 0, 300)], ["praia_leste", Vector3(90, 0, 300)],
			["cachoeira", Vector3(-30, 0, -176)], ["bosque_que_ja_existia", Vector3(12, 0, 30)]]:
		if not only.is_empty() and not only.has(spot[0]):
			continue
		player.global_position = WorldTerrain.snap(spot[1], 0.1)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		rig.set("_user_zoom", 18.0)
		rig.call("set_target", player, true)
		await frames(50)
		var gpu := {true: [], false: []}
		var wall := {true: [], false: []}
		for round_i in 8:
			var on := round_i % 2 == 0
			for inst in shore:
				inst.visible = on
			await frames(6)
			for i in 25:
				var t0 := Time.get_ticks_usec()
				await process_frame
				wall[on].append((Time.get_ticks_usec() - t0) / 1000.0)
				gpu[on].append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		print("PERF %s gpu sem=%.2f com=%.2f | quadro sem=%.2f com=%.2f ms" % [spot[0], median(gpu[false]), median(gpu[true]), median(wall[false]), median(wall[true])])
	hud.leave_button.pressed.emit()
	await frames(3)
	quit()

func frames(count: int) -> void:
	for i in count:
		await process_frame


func median(values: Array) -> float:
	values.sort()
	return values[values.size() / 2]
