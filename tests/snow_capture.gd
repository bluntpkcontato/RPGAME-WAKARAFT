extends SceneTree
## Fotos das Terras Nevadas no jogo real (janela, câmera do jogo).
## godot --path . --script res://tests/snow_capture.gd -- <pasta absoluta> [filtro] [noite]

const SHOTS := [
	["chegada", Vector3(8, 0, -734), 26.0],
	["vila", Vector3(-70, 0, -834), 30.0],
	["vila2", Vector3(-78, 0, -846), 22.0],
	["cervo", Vector3(-100.4, 0, -860.4), 30.0],
	["estacas", Vector3(-103, 0, -834), 34.0],
	["lago", Vector3(0, 0, -824), 34.0],
	["rio", Vector3(-2, 0, -912), 30.0],
	["forte", Vector3(-48, 0, -752), 32.0],
	["enseada", Vector3(84, 0, -786), 42.0],
	["cais", Vector3(77.5, 1.15, -795.5), 32.0],
	["acampamento", Vector3(39.5, 0, -759.5), 30.0],
	["santuario", Vector3(-56, 0, -961), 36.0],
	["portao", Vector3(8, 0, -724), 26.0],
	["arco", Vector3(78, 0, -878), 34.0],
	["cabana", Vector3(97, 0, -842), 26.0],
	["torre", Vector3(60, 0, -946), 32.0],
	["picos", Vector3(0, 0, -971), 38.0],
	["mata", Vector3(-40, 0, -800), 24.0],
	["rastro", Vector3(-22, 0, -762), 15.0],
	["arvores", Vector3(-100, 0, -790), 18.0],
	["perto", Vector3(-60, 0, -828), 12.0],
	["queda", Vector3(-2, 0, -924), 34.0],
]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var pick: String = args[1] if args.size() > 1 and args[1] != "all" else ""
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
	hud.port_input.text = str(47100 + OS.get_process_id() % 300)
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
	hud.visible = false
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	if args.size() > 2:
		director.call("_enter_phase", "night")
		director.set("phase_time", float(director.get("phase_length")) * 0.4)
	for shot: Array in SHOTS:
		if not pick.is_empty() and not str(shot[0]).begins_with(pick):
			continue
		var at: Vector3 = shot[1]
		if str(shot[0]) == "rastro":
			# O ponto de neve mais funda perto dali, longe de árvore.
			var map := preload("res://scripts/world/snow_map.gd")
			var best := 0.0
			for gx in range(-110, 110, 3):
				for gz in range(-60, 130, 3):
					var d: float = map.depth_at(gx, gz - 860)
					if d > best and map.trail_at(gx, gz - 860) > 9.0:
						best = d
						at = Vector3(gx, 0, gz - 860)
			print("FUNDURA ", best, " em ", at)
		player.global_position = WorldTerrain.snap(at, 0.4) if at.y < 1.0 else at
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("health", 99999.0)
		rig.set("_user_zoom", shot[2])
		rig.call("set_target", player, true)
		for i in 40:
			await process_frame
			if str(shot[0]) == "rastro":
				var t := i / 39.0
				player.global_position = WorldTerrain.snap(at + Vector3(-7.0 + t * 9.0, 0, 5.0 - sin(t * 4.0) * 3.0 - t * 4.0), 0.02)
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(str(shot[0]) + ".png"))
		print("SHOT ", shot[0], " y=%.2f" % player.global_position.y, " fps=", Engine.get_frames_per_second(), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()
