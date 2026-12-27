extends SceneTree
## FPS do Patrulheiro parado e atirando sem parar, com arco e com cada tipo de arma (precisa de janela).
##   godot --path . --script res://tests/sidearms_fps.gd


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.hero_select.select_class("ranger")
	hud._on_hero_changed("ranger")
	hud.name_input.text = "Garrucha"
	hud.port_input.text = "57851"
	hud.start_host()
	while current_scene.get_node("Players").get_child_count() == 0:
		await process_frame
	var player: Node3D = current_scene.get_node("Players").get_child(0)
	director.progress[1]["xp"] = 200000
	director.call("learn_style", 1, "guns")
	director.gear[1] = ["thorn_bow", "gilded_pistol", "briar_handbow"]
	player.global_position = WorldTerrain.snap(Vector3(0, 0, 9)) + Vector3.UP * 0.1
	await create_timer(2.0).timeout
	for weapon: String in ["thorn_bow", "gilded_pistol", "briar_handbow"]:
		director._last_fight.clear()
		director.rpc_id(1, "request_equip", "weapon", weapon)
		await create_timer(1.0).timeout
		var still := await _fps(2.0, Callable())
		var firing := await _fps(2.5, func() -> void: player.call("_try_attack"))
		print("%s na mão: parado %.0f FPS, atirando %.0f FPS" % [director.call("equipped_item", 1, "weapon"), still, firing])
	quit()


func _fps(seconds: float, each: Callable) -> float:
	var start := Time.get_ticks_usec()
	var frames := 0
	while Time.get_ticks_usec() - start < seconds * 1.0e6:
		if each.is_valid():
			each.call()
		await process_frame
		frames += 1
	return frames * 1.0e6 / (Time.get_ticks_usec() - start)
