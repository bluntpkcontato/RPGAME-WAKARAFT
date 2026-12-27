extends SceneTree
## Capturas em janela da Passagem Gélida (aproximação, selada, aberta e noite).
##   godot --path . --script res://tests/north_pass_capture.gd -- <pasta>

const FarPlaces = preload("res://scripts/world/far_places.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else OS.get_environment("TEMP").path_join("north_pass_shots")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", out.path_join("pass-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = "47496"
	hud.start_host()
	for i in 12:
		await process_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var rig := current_scene.get_node("CameraRig")
	rig.set_process_unhandled_input(false)
	rig.set_process_input(false)
	rig.set("_window_focused", false)
	for layer in current_scene.get_node("Interface").get_children():
		layer.set("visible", false)
	director.set("phase_time", float(director.get("phase_length")) * 0.4)

	var c := FarPlaces.PASS
	var shots := [
		["01_approach_wide", Vector3(c.x, 0.0, c.y + 15.0), 36.0, false, false],
		["02_sealed_day", Vector3(c.x, FarPlaces.PASS_H + 0.1, c.y + 1.0), 28.0, false, false],
		["03_open_day", Vector3(c.x, FarPlaces.PASS_H + 0.1, c.y + 1.0), 28.0, true, false],
		["04_open_night", Vector3(c.x, FarPlaces.PASS_H + 0.1, c.y + 1.0), 30.0, true, true],
		["05_gate_close_night", Vector3(c.x, FarPlaces.PASS_H + 0.1, c.y - 2.2), 26.0, true, true],
	]
	for s: Array in shots:
		if bool(s[3]):
			director.get("quests").get("kills")["red_dragon"] = 1
		if bool(s[4]):
			director.call("_enter_phase", "night")
			director.set("phase_time", float(director.get("phase_length")) * 0.4)
		var at: Vector3 = s[1]
		player.global_position = WorldTerrain.snap(at, 0.4) if at.y < 1.0 else at
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("health", 99999.0)
		rig.set("_user_zoom", float(s[2]))
		rig.call("set_target", player, true)
		for i in 45:
			await process_frame
			for enemy in director.call("get_enemies"):
				enemy.queue_free()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(str(s[0]) + ".png"))
		print("SHOT ", s[0], " fps=", Engine.get_frames_per_second(), " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	root.get_node("NetworkManager").call("leave_game")
	quit()
