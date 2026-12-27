extends SceneTree
## Pedras pela rede: o cliente recebe, troca na fogueira e usa a recarga nova. Dois processos:
##   ... --script res://tests/stones_network_smoke.gd -- host 57963
##   ... --script res://tests/stones_network_smoke.gd -- client 57963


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
		director.call("give_stone", id, "tormenta")
		director.call("give_stone", id, "colosso")
		check(await until(func() -> bool: return director.call("stone_of", id) == "colosso", 20.0), "o anfitrião troca a pedra do cliente")
		check(director.call("stone_of", 1) == "" and is_equal_approx(director.call("stone_factor", 1, "damage"), 1.0), "a do anfitrião não muda")
		await create_timer(5.0).timeout
	else:
		check(await until(func() -> bool: return director.call("stones_of", id).size() == 2), "o cliente recebe as duas pedras")
		check(director.call("stone_of", id) == "tormenta", "a primeira já está em uso")
		hero.global_position = Vector3(-2.85, WorldTerrain.height_at(-1.0, 1.0), -0.65) + Vector3(1.6, 0, 1.6)
		await create_timer(0.8).timeout
		var window: Variant = get_first_node_in_group("talent_window")
		window.open_for(hero, director)
		check(window.wear_stone("colosso"), "o cliente vê a fogueira e pede a troca")
		window.close_window()
		check(await until(func() -> bool: return director.call("stone_of", id) == "colosso"), "o cliente vê a troca")
		await create_timer(0.7).timeout
		var before: float = hero.mana
		director.get_node("Powers").rpc_id(1, "request", 0, Vector3.FORWARD, hero.global_position + Vector3.FORWARD * 3.0)
		check(await until(func() -> bool: return hero.power_cooldowns[0] > 16.0, 4.0), "o Salto do cliente leva 17,6 s para voltar (%.1f)" % hero.power_cooldowns[0])
		check(before - hero.mana > 25.0, "e custa 30 de mana (%.0f)" % (before - hero.mana))
		await create_timer(0.5).timeout
	quit()
