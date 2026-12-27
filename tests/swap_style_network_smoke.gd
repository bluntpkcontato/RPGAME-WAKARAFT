extends SceneTree
## Tecla H pela rede: o cliente Druida vai de tigre a gorila sem passar por humano. Dois processos:
##   ... --script res://tests/swap_style_network_smoke.gd -- host 57974
##   ... --script res://tests/swap_style_network_smoke.gd -- client 57974


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 20.0) -> bool:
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
	profile["class"] = "arcanist" if host else "druid"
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
		director.call("learn_style", id, "primal")
		director.set("_dirty", true)
	else:
		check(await until(func() -> bool: return director.call("swap_target", id) == "primal"), "o cliente sabe que pode alternar")
		await create_timer(2.0).timeout
		hero.set("mana", 60.0)
		hero.call("_try_power", 0)
	check(await until(func() -> bool: return hero.get("form") == "tiger", 40.0), "vira tigre nas duas telas")
	if not host:
		await create_timer(1.0).timeout
		director.rpc_id(1, "request_swap_style")
	check(await until(func() -> bool: return hero.get("form") == "gorilla"), "H: tigre vira gorila nas duas telas")
	if not host:
		var bar: Array = director.call("equipped_powers", id, "druid")
		check(bar[0] == "seismic_punch" and hero.get("style") == "gorilla", "barra do gorila no cliente")
		await create_timer(1.0).timeout
		hero.call("_try_power", bar.find("form_human"))
	check(await until(func() -> bool: return hero.get("form") == "" and director.call("human_style_of", id) == "primal" and hero.get("style") == "primal"), "volta a humano nas Feras Primais, nas duas telas")
	if not host:
		await create_timer(1.0).timeout
		director.rpc_id(1, "request_swap_style")
	check(await until(func() -> bool: return hero.get("style") == "grove"), "H de pé: Bosque nas duas telas")
	if not host:
		check(float(hero.get("power_cooldowns")[0]) > 3.0, "o tigre ainda descansa no cliente (%.1f s)" % float(hero.get("power_cooldowns")[0]))
	await create_timer(1.5).timeout
	print("FIM ", args[0])
	quit()
