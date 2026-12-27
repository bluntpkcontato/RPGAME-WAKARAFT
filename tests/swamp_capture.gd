extends SceneTree
## Fotos do Brejo no jogo real (janela, câmera do jogo).
## godot --path . --script res://tests/swamp_capture.gd -- <pasta absoluta> [filtro|all] [noite]
const SHOTS := [
	["centro", Vector3(-108, 0, 214), 30.0],
	["perto", Vector3(-112, 0, 220), 16.0],
	["norte", Vector3(-112, 0, 198), 28.0],
	["sul", Vector3(-116, 0, 230), 28.0],
	["leste", Vector3(-90, 0, 211), 28.0],
	["toca", Vector3(-126, 0, 189), 28.0],
	["longe", Vector3(-108, 0, 212), 48.0],
	["oeste", Vector3(-132, 0, 214), 28.0],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var pick: String = args[1] if args.size() > 1 and args[1] != "all" else ""
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	root.position = Vector2i(40, 60)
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
	director.set("phase_time", float(director.get("phase_length")) * 0.4)
	if args.size() > 2:
		director.call("_enter_phase", "night")
		director.set("phase_time", float(director.get("phase_length")) * 0.4)
	for shot: Array in SHOTS:
		if not pick.is_empty() and not str(shot[0]).begins_with(pick):
			continue
		player.global_position = WorldTerrain.snap(shot[1], 0.3)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("health", 99999.0)
		rig.set("_user_zoom", shot[2])
		rig.call("set_target", player, true)
		for i in 36:
			await process_frame
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var t0 := Time.get_ticks_usec()
		for i in 60:
			Engine.max_fps = 0
			await process_frame
		var ms := float(Time.get_ticks_usec() - t0) / 60000.0
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(str(shot[0]) + ".png"))
		print("SHOT %s y=%.2f ms=%.2f draws=%d" % [shot[0], player.global_position.y, ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()
