extends SceneTree
## Janela real: herói com o gibão no criador e no jogo, parado e andando.
##   godot --path . --resolution 1280x720 --script res://tests/gibao_capture.gd -- <pasta>


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-gibao-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = "57547"
	hud.call("_on_continue_pressed")
	await create_timer(1.0).timeout
	var sel: Control = hud.hero_select
	sel.name_input.text = "Torvin"
	sel.name_input.text_changed.emit("Torvin")
	for cls: String in ["guardian"]:
		sel.call("select_hero", cls)
		await create_timer(0.6).timeout
		await _save(out, "criador_" + cls)
	print("NOME ", hud.name_input.text, " CLASSE ", hud.character_creator.get_profile().get("class"), " RACA ", hud.call("_profile").get("race"))
	hud.start_host()
	for i in 40:
		await physics_frame
	var player: Node3D = current_scene.get_node("Players/1")
	print("JOGADOR ", player.get("display_name") if player.get("display_name") != null else "?")
	var cam_rig: Node = current_scene.get_node("CameraRig")
	cam_rig.set("_user_zoom", 6.0)
	await create_timer(2.0).timeout
	await _save(out, "jogo_parado")
	for action: String in ["move_down", "move_right"]:
		if not InputMap.has_action(action):
			print("SEM ACAO ", action)
			continue
		Input.action_press(action)
		for i in 3:
			await create_timer(0.23).timeout
			await _save(out, "jogo_%s_%d" % [action, i])
		Input.action_release(action)
		await create_timer(0.3).timeout
	quit(0)


func _save(out: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))
	print("SHOT ", label)
