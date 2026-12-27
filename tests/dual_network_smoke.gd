extends SceneTree
## Duas espadas pela rede: anfitrião mago, cliente Guardião nível 18. Dois processos:
##   ... --script res://tests/dual_network_smoke.gd -- host 57963
##   ... --script res://tests/dual_network_smoke.gd -- client 57963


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
		director.progress[id]["xp"] = 9000000
		director.call("learn_style", id, "dual")
		director.gear[id] = ["tempered_weapon", "frost_blade"]
	else:
		check(await until(func() -> bool: return "frost_blade" in director.gear.get(id, []) and int(director.call("level_of", id)) >= 18), "o cliente recebe as espadas")
		director.rpc_id(1, "request_equip", "shield", "frost_blade")
	check(await until(func() -> bool: return hero.get("style") == "dual"), args[0] + " vê o estilo trocar")
	check(await until(func() -> bool: return hero.avatar.get("_created")._gear_items.has("sword2")), args[0] + " vê a segunda espada na mão esquerda")
	if host:
		var foe: Node3D = director.call("_spawn_creature", "troll", hero.global_position + Vector3(0, 0.1, -2.6))
		foe.set_physics_process(false)
		foe.set("max_health", 9000.0)
		foe.set("health", 9000.0)
		check(await until(func() -> bool: return int(foe.get("marks")) >= 2), "o Corte Cruzado do cliente marca no anfitrião")
		await until(func() -> bool: return int(foe.get("marks")) == 0)
		check(int(foe.get("marks")) == 0 and foe.health < 8900.0, "a Dança do cliente estoura as marcas")
		# o golpe do anfitrião encontra a guarda aberta do cliente
		await create_timer(1.5).timeout
		foe.global_position = hero.global_position + Vector3(0, 0, -2.0)
		var before: float = foe.health
		var limit := Time.get_ticks_msec() + 12000
		while director.call("rhythm_of", id) < 5 and Time.get_ticks_msec() < limit:
			foe.global_position = hero.global_position + Vector3(0, 0, -2.0)     # cada golpe empurra o herói
			hero.call("deal_damage_from_server", 1.0, foe.global_position, 0.0, foe)
			await create_timer(0.1).timeout
		print("contra-corte: ritmo %d, vida %.0f -> %.0f, distância %.1f" % [director.call("rhythm_of", id), before, foe.health, foe.global_position.distance_to(hero.global_position)])
		check(director.call("rhythm_of", id) == 5 and foe.health < before - 20.0, "o Contra-corte do cliente devolve o golpe")
		check(hero.rhythm == 5, "o anfitrião vê o Ritmo do cliente")
		await create_timer(2.5).timeout
	else:
		check(await until(func() -> bool: return director.call("equipped_powers", id, "guardian")[4] == "bladedance"), "a barra do cliente traz os cinco poderes")
		var enemy: Array = [null]
		await until(func() -> bool:
			for e: Node in director.call("get_enemies"):
				if e.get("kind") == "troll" and (e as Node3D).global_position.distance_to(hero.global_position) < 6.0:
					enemy[0] = e
			return enemy[0] != null)
		var aim: Vector3 = (enemy[0] as Node3D).global_position - hero.global_position
		aim.y = 0.0
		director.get_node("Powers").rpc_id(1, "request", 0, aim.normalized(), enemy[0].global_position)
		check(await until(func() -> bool: return int(enemy[0].get("marks")) >= 2), "o cliente vê as duas marcas")
		check(hero.rhythm == 1, "e um ponto de Ritmo")
		await create_timer(0.6).timeout
		var start := hero.global_position
		director.get_node("Powers").rpc_id(1, "request", 4, aim.normalized(), enemy[0].global_position)
		check(await until(func() -> bool: return hero.global_position.distance_to(start) > 2.0, 4.0), "a Dança move o herói do cliente")
		await create_timer(1.0).timeout
		check(await until(func() -> bool:
			if hero.parry_cooldown <= 0.0:
				hero.call("_try_parry")
			return hero.rhythm == 5, 14.0), "o Contra-corte enche o Ritmo no cliente")
		await create_timer(1.0).timeout
	quit()
