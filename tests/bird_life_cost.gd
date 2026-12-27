extends SceneTree
## Quanto os pássaros custam na vila: alterna ligado, sem contorno, sem sombra e desligado
## na mesma cena e compara as medianas. Em janela.
## godot --path . --script res://tests/bird_life_cost.gd


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57599"
	hud.start_host()
	for i in 10:
		await process_frame
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	director.set("phase_time", float(director.get("phase_length")) * 0.12)
	player.global_position = WorldTerrain.snap(Vector3(-197, 0, 13), 0.1)
	var life: Node3D = current_scene.find_child("BirdLife", true, false)
	await create_timer(4.0).timeout
	var times := {"tudo": [], "sem_contorno": [], "sem_sombra": [], "nada": []}
	var inks := {}
	for inst: MultiMeshInstance3D in life.find_children("*", "MultiMeshInstance3D", true, false):
		inks[inst] = inst.material_overlay
	var tris := {}
	for turn in 14:
		for mode: String in times:
			life.set_process(mode != "nada")
			life.visible = mode != "nada"
			for inst: MultiMeshInstance3D in inks:
				inst.material_overlay = null if mode == "sem_contorno" else inks[inst]
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mode == "sem_sombra" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			for i in 5:
				await process_frame
			for i in 14:
				var began := Time.get_ticks_usec()
				await process_frame
				times[mode].append((Time.get_ticks_usec() - began) / 1000.0)
			tris[mode] = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	for mode: String in times:
		var list: Array = times[mode]
		list.sort()
		print("CUSTO ", mode, " mediana=%.2f ms  p25=%.2f ms  tris=%d" % [list[list.size() / 2], list[list.size() / 4], tris[mode]])
	quit()
