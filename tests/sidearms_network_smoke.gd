extends SceneTree
## Armas duplas pela rede: anfitrião mago, cliente Patrulheiro nível 18. Dois processos:
##   ... --script res://tests/sidearms_network_smoke.gd -- host 57963
##   ... --script res://tests/sidearms_network_smoke.gd -- client 57963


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
	profile["class"] = "arcanist" if host else "ranger"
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
	var guns := director.get_node("Sidearms")
	if host:
		await until(func() -> bool: return director.progress.has(id))
		director.progress[id]["xp"] = 9000000
		director.call("learn_style", id, "guns")
		director.gear[id] = ["gilded_pistol"]
	else:
		check(await until(func() -> bool: return "gilded_pistol" in director.gear.get(id, []) and int(director.call("level_of", id)) >= 18), "o cliente recebe as garruchas")
		director.rpc_id(1, "request_equip", "weapon", "gilded_pistol")
	check(await until(func() -> bool: return hero.get("style") == "guns" and hero.get("gun") == "pistol"), args[0] + " vê o estilo trocar")
	check(await until(func() -> bool: return hero.avatar.get("_created")._gear_items.has("gun2")), args[0] + " vê uma arma em cada mão")
	if host:
		var foe: Node3D = director.call("_spawn_creature", "troll", hero.global_position + Vector3(0, 0.1, -4.0))
		foe.set_physics_process(false)
		foe.set("max_health", 9000.0)
		foe.set("health", 9000.0)
		check(await until(func() -> bool: return foe.health < 8950.0), "os tiros do cliente acertam no anfitrião")
		check(await until(func() -> bool: return guns.call("is_reloading", id)), "a arma vazia recarrega no anfitrião")
		check(await until(func() -> bool: return int(guns._state[id]["hot"]) == 6), "a recarga no tempo do cliente vale no anfitrião")
		var before: float = foe.health
		check(await until(func() -> bool: return foe.health < before - 60.0), "a Rajada do cliente acerta no anfitrião")
		await create_timer(2.5).timeout
	else:
		check(await until(func() -> bool: return hero.ammo == 8), "o cliente começa com 8 tiros")
		var enemy: Array = [null]
		await until(func() -> bool:
			for e: Node in director.call("get_enemies"):
				if e.get("kind") == "troll" and (e as Node3D).global_position.distance_to(hero.global_position) < 7.0:
					enemy[0] = e
			return enemy[0] != null)
		hero.set("locked_target", enemy[0])
		var shots := [0]
		await until(func() -> bool:
			if hero.reload_left <= 0.0 and hero.attack_cooldown <= 0.0 and hero.ammo > 0:
				hero.call("_try_attack")
				shots[0] += 1
			return hero.reload_left > 0.0, 12.0)
		check(shots[0] == 8, "atira 8 vezes e recarrega (%d)" % shots[0])
		await until(func() -> bool: return hero.reload_left <= 0.5, 3.0)
		hero.call("_press_reload")
		check(await until(func() -> bool: return hero.hot_shots == 6 and hero.ammo == 8, 1.0), "acerta a faixa: cheio e carregado")
		await create_timer(0.6).timeout
		var aim: Vector3 = (enemy[0] as Node3D).global_position - hero.global_position
		aim.y = 0.0
		director.get_node("Powers").rpc_id(1, "request", 0, aim.normalized(), enemy[0].global_position)
		check(await until(func() -> bool: return hero.power_cooldowns[0] > 0.0, 3.0), "a Rajada sai no cliente")
		await create_timer(1.5).timeout
	quit()
