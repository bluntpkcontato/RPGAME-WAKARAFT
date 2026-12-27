extends SceneTree
## Druida pela rede: anfitrião mago, cliente Druida. Dois processos:
##   ... --script res://tests/druid_network_smoke.gd -- host 57964
##   ... --script res://tests/druid_network_smoke.gd -- client 57964
##   terceiro argumento "primal": as mesmas checagens com Gorila e Elefante, no caminho das Feras Primais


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
	var primal := args.size() > 2 and args[2] == "primal"
	var pair: Array = ["gorilla", "elephant"] if primal else ["tiger", "bear"]
	var first: String = "seismic_punch" if primal else "rend"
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
	if host and primal:
		await until(func() -> bool: return director.progress.has(id))
		director.call("learn_style", id, "primal")
		director.call("set_style", id, "primal")
	if not host:
		await until(func() -> bool: return "form_" + pair[0] in director.call("equipped_powers", id, "druid"))
		await create_timer(2.0).timeout
		hero.set("mana", 60.0)
		hero.call("_try_power", 0)
	check(await until(func() -> bool: return hero.get("form") == pair[0] and hero.get("beast") != null), "vira %s nas duas telas" % pair[0])
	if not host:
		var bar: Array = director.call("equipped_powers", id, "druid")
		check(bar[0] == first and bar[4] == "form_human", "a barra passa a ser a da forma %s" % str(bar))
		var mana := float(hero.get("mana"))
		await create_timer(1.6).timeout
		check(float(hero.get("mana")) < mana - 2.0, "a forma gasta mana (%.1f -> %.1f)" % [mana, float(hero.get("mana"))])
		hero.call("_try_power", 4)
	check(await until(func() -> bool: return hero.get("form") == ""), "volta a humano nas duas telas")
	if not host:
		await create_timer(0.3).timeout
		check(float(hero.get("power_cooldowns")[0]) > 10.0, "recarga da forma no cliente")
		hero.set("mana", 60.0)
		hero.call("_try_power", 1)
	check(await until(func() -> bool: return hero.get("form") == pair[1]), "vira %s nas duas telas" % pair[1])
	await create_timer(1.5).timeout
	print("FIM ", args[0])
	quit()
