extends SceneTree
## Mago de fogo ou de raio pela rede: anfitrião Guardião, cliente Arcanista. Dois processos:
##   ... --script res://tests/fire_network_smoke.gd -- host 57961
##   ... --script res://tests/fire_network_smoke.gd -- client 57961
## Terceiro argumento "thunder" testa o raio (os dois processos com o mesmo).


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
	var element: String = args[2] if args.size() > 2 else "fire"
	var kind := 2 if element == "thunder" else 1
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var profile: Dictionary = hud.character_creator.get_profile()
	profile["class"] = "guardian" if host else "arcanist"
	hud.character_creator.set_profile(profile)
	hud._new_style = "" if host else element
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
	var mage: Node3D = null
	for p: Node3D in players.get_children():
		if p.get_multiplayer_authority() != 1:
			mage = p
	check(await until(func() -> bool: return mage.get("style") == element), args[0] + " vê o elemento do cliente")
	if host:
		var wolf: Node3D = director.call("_spawn_creature", "troll", mage.global_position + Vector3(0, 0.1, -3))
		wolf.set_physics_process(false)
		check(await until(func() -> bool: return int(wolf.get("marks")) > 0 and int(wolf.get("mark_kind")) == kind), "o poder do cliente põe a marca no anfitrião")
		director.call("learn_style", mage.call("peer_id"), "ice")
		director.stash["essence"] = 20
		mage.call("buff_from_server", "guard", 0.1)
		check(await until(func() -> bool: return director.call("style_of", mage.call("peer_id")) == "ice"), "o anfitrião troca o elemento pedido")
		check(int(director.stash["essence"]) == 14, "e cobra 6 de essência")
		await create_timer(3.0).timeout
	else:
		var me: int = mage.call("peer_id")
		check(await until(func() -> bool: return director.call("equipped_powers", me, "arcanist")[0] == ("thunderclap" if kind == 2 else "meteor")), "a barra do cliente traz o primeiro poder")
		var enemy: Array = [null]
		await until(func() -> bool:
			for e: Node in director.call("get_enemies"):
				if e.get("kind") == "troll" and (e as Node3D).global_position.distance_to(mage.global_position) < 6.0:
					enemy[0] = e
			return enemy[0] != null)
		var aim := ((enemy[0] as Node3D).global_position - mage.global_position)
		aim.y = 0.0
		director.get_node("Powers").rpc_id(1, "request", 0, aim.normalized(), (enemy[0] as Node3D).global_position)
		check(await until(func() -> bool: return is_instance_valid(enemy[0]) and int(enemy[0].get("mark_kind")) == kind and int(enemy[0].get("marks")) > 0), "o cliente vê a marca no inimigo")
		mage.global_position = preload("res://scripts/game/game_data.gd").HEARTH_POS + Vector3(2, 0.2, 0)
		await create_timer(1.5).timeout
		director.rpc_id(1, "request_style", "ice")
		check(await until(func() -> bool: return mage.get("style") == "ice" and mage.get("kit")["special"]["id"] == "frost_nova"), "o cliente volta ao gelo na fogueira")
	quit()
