extends SceneTree
## Passivas pela rede: o cliente acende e gasta, e os dois lados veem. Dois processos:
##   ... --script res://tests/passives_network_smoke.gd -- host 57976 guardian|arcanist|necromancer
##   ... --script res://tests/passives_network_smoke.gd -- client 57976 guardian|arcanist|necromancer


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
	var most := 5 if args[2] in ["guardian", "necromancer"] else 3
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var profile: Dictionary = hud.character_creator.get_profile()
	profile["class"] = "ranger" if host else args[2]
	hud.character_creator.set_profile(profile)
	hud.name_input.text = args[0]
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if host:
		hud.start_host()
	else:
		hud.start_join()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count() == 2, 80.0):
		check(false, "os dois jogadores entram")
		quit(1)
		return
	var hero: Node3D = null
	for p: Node3D in players.get_children():
		if p.get_multiplayer_authority() != 1:
			hero = p
	if host:
		var foe: Array = [null]
		director.call("_queue_spawn", "wolf", 0.0, 0)
		await until(func() -> bool:
			for e: Node3D in director.call("get_enemies"):
				if e.get("kind") == "wolf":
					foe[0] = e
			return foe[0] != null, 25.0)
		foe[0].set_physics_process(false)
		foe[0].set("max_health", 9000.0)
		foe[0].set("health", 9000.0)
		var follow := func() -> void:
			if is_instance_valid(foe[0]) and is_instance_valid(hero):
				foe[0].global_position = hero.global_position + Vector3.FORWARD * 1.5
		physics_frame.connect(follow)
		check(await until(func() -> bool: return hero.passive_points == most, 40.0), "o anfitrião vê a passiva do cliente cheia")
		# a maldição do próprio poder do Necromante já pode acender o primeiro ponto da próxima carga
		check(await until(func() -> bool: return hero.passive_points <= (1 if args[2] == "necromancer" else 0), 25.0), "e vê quando ele gasta (%d)" % hero.passive_points)
		await create_timer(2.0).timeout
		physics_frame.disconnect(follow)
	else:
		await create_timer(1.5).timeout
		if args[2] == "guardian":
			for i in 5:
				hero._rpc_feedback.rpc("hurt", 5.0)
				await create_timer(0.6).timeout
			check(await until(func() -> bool: return hero.passive_points == 5, 5.0), "o cliente vê os 5 pontos")
			hero.health = 60.0
			for i in 6:
				hero.attack_cooldown = 0.0
				hero.call("_face", Vector3.FORWARD, 0.0, true)
				hero.call("_try_attack", 0)
				await create_timer(0.55).timeout
			check(await until(func() -> bool: return hero.passive_points == 0, 5.0) and hero.health > 65.0, "o golpe final gasta e cura (%.0f)" % hero.health)
		else:
			for i in 12:      # a Essência enche com a Peste e a Decomposição; a do Arcanista, com três poderes
				if hero.passive_points >= most:
					break
				if args[2] == "necromancer":
					hero.attack_cooldown = 0.0
					hero.call("_face", Vector3.FORWARD, 0.0, true)
					hero.call("_try_attack", 0)
				else:
					hero.mana = hero.max_mana
					hero.special_cooldown = 0.0
					hero.call("_try_special")
				await create_timer(0.8).timeout
			check(await until(func() -> bool: return hero.passive_points == most, 8.0), "o cliente vê os %d pontos" % most)
			hero.special_cooldown = 0.0
			hero.mana = 0.0
			await physics_frame
			check(hero.call("_try_special"), "sem mana nenhuma, o poder do Eco ainda sai")
			check(await until(func() -> bool: return hero.passive_points <= (1 if args[2] == "necromancer" else 0), 5.0), "e apaga os pontos (%d)" % hero.passive_points)
		await create_timer(1.0).timeout
	quit()
