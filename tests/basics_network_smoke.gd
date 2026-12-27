extends SceneTree
## Golpes básicos pela rede: o cliente troca na fogueira e acerta com o botão direito. Dois processos:
##   ... --script res://tests/basics_network_smoke.gd -- host 57964
##   ... --script res://tests/basics_network_smoke.gd -- client 57964


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 30.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := args[0] == "host"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var profile: Dictionary = hud.character_creator.get_profile()
	profile["class"] = "arcanist" if host else "guardian"
	hud.character_creator.set_profile(profile)
	hud.name_input.text = args[0]
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if host:
		hud.start_host()
	else:
		hud.start_join()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count() == 2, 60.0):
		check(false, "os dois jogadores entram")
		quit(1)
		return
	var hero: Node3D = null
	for p: Node3D in players.get_children():
		if p.get_multiplayer_authority() != 1:
			hero = p
	var id: int = hero.call("peer_id")
	if host:
		await until(func() -> bool: return director.progress.has(id))
		director.progress[id]["xp"] = 200000
		await create_timer(6.0).timeout
		print("servidor vê: ", hero.global_position, " ", director.call("basics_of", id), " ", director.call("basic_problem", id, 1, "groundbreaker", hero.global_position), " ", hero.call("is_alive"))
		check(await until(func() -> bool: return director.call("basics_of", id) == ["", "groundbreaker"], 25.0), "o anfitrião troca o golpe do cliente")
		check(await until(func() -> bool: return hero.basics == ["", "groundbreaker"], 5.0), "e o herói dele usa o golpe novo aqui")
		check(director.call("basics_of", 1) == ["", "shards"], "os do anfitrião não mudam")
		var foe: Node3D = null
		director.call("_queue_spawn", "wolf", 0.0, 0)
		await until(func() -> bool: return not director.call("get_enemies").filter(func(e: Node) -> bool: return e.get("kind") == "wolf").is_empty(), 5.0)
		for e: Node3D in director.call("get_enemies"):
			if e.get("kind") == "wolf":
				foe = e
		foe.set_physics_process(false)
		foe.set("max_health", 9000.0)
		foe.set("health", 9000.0)
		var follow := func() -> bool:
			foe.global_position = hero.global_position + Vector3.FORWARD * 1.5
			return float(foe.get("health")) < 9000.0
		check(await until(follow, 15.0), "o golpe direito do cliente fere no anfitrião (%.0f)" % (9000.0 - float(foe.get("health"))))
		await create_timer(1.0).timeout
	else:
		check(await until(func() -> bool: return int(director.call("level_of", id)) > 5), "o cliente recebe o nível")
		hero.global_position = Vector3(-2.85, WorldTerrain.height_at(-1.0, 1.0), -0.65) + Vector3(1.6, 0, 1.6)
		await create_timer(0.8).timeout
		var window: Variant = get_first_node_in_group("talent_window")
		window.open_for(hero, director)
		window.show_page(4)
		check(window.pick_basic(1, "groundbreaker"), "o cliente pede a troca na fogueira")
		window.close_window()
		check(await until(func() -> bool: return hero.basics == ["", "groundbreaker"]), "o cliente recebe o golpe no botão direito")
		for i in 9:
			if not is_instance_valid(hero):
				break      # o anfitrião já saiu
			hero.attack_cooldown = 0.0
			hero.call("_face", Vector3.FORWARD, 0.0, true)
			hero.call("_try_attack", 1)
			await create_timer(1.0).timeout
	quit()
