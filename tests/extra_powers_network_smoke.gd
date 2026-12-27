extends SceneTree
## Poderes à escolha pela rede: o cliente põe os cinco na barra, usa cada um, o anfitrião fere e o
## cliente vê o efeito e a vida cair. Dois processos:
##   ... --script res://tests/extra_powers_network_smoke.gd -- host 57954 ranger
##   ... --script res://tests/extra_powers_network_smoke.gd -- client 57954 ranger

const ExtraPowers = preload("res://scripts/game/extra_powers.gd")
const ExtraFx = preload("res://scripts/combat/extra_fx.gd")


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
	profile["class"] = "guardian" if host else args[2]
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
	var ids: Array = (ExtraPowers.LIST[args[2]] as Array).map(func(p: Dictionary) -> String: return p["id"])
	var wolves := func() -> Array: return director.call("get_enemies").filter(func(e: Node) -> bool: return e.get("kind") == "wolf")
	if host:
		await until(func() -> bool: return director.progress.has(id))
		director.progress[id]["xp"] = 200000
		check(await until(func() -> bool: return director.call("equipped_powers", id, args[2]) == ids), "o anfitrião recebe a barra nova")
		director.call("_queue_spawn", "wolf", 0.0, 0)
		await until(func() -> bool: return not wolves.call().is_empty(), 8.0)
		var foe: Node3D = wolves.call()[0]
		foe.set_physics_process(false)
		foe.set("max_health", 90000.0)
		foe.set("health", 90000.0)
		var hurt := {}
		var stop := Time.get_ticks_msec() + 60000
		var last := 90000.0
		while Time.get_ticks_msec() < stop and is_instance_valid(hero) and hero.is_inside_tree():
			foe.global_position = hero.global_position + Vector3.FORWARD * 2.2
			if float(foe.get("health")) < last:
				last = float(foe.get("health"))
				hurt[int((90000.0 - last) / 5.0)] = true
			hero.set("mana", 500.0)
			await physics_frame
		check(hurt.size() >= 5, "os poderes do cliente ferem no anfitrião (%.0f em %d vezes)" % [90000.0 - last, hurt.size()])
	else:
		check(await until(func() -> bool: return int(director.call("level_of", id)) >= 16), "o cliente recebe o nível")
		for i in 5:
			director.rpc_id(1, "request_equip_power", i, ids[i])
		check(await until(func() -> bool: return director.call("equipped_powers", id, args[2]) == ids), "a barra do cliente traz os cinco escolhidos")
		check(await until(func() -> bool: return not wolves.call().is_empty()), "o cliente vê o lobo")
		await create_timer(1.0).timeout
		var foe: Node3D = wolves.call()[0]
		var root_fx: Node = director.get("_fx_root")
		for i in 5:
			var before := float(foe.get("health"))
			var quiet := root_fx.get_child_count()
			var most := 0
			hero.set("mana", 500.0)
			director.get_node("Powers").rpc_id(1, "request", i, Vector3.FORWARD, foe.global_position)
			var limit := Time.get_ticks_msec() + 4500
			while Time.get_ticks_msec() < limit:
				most = maxi(most, root_fx.get_child_count() - quiet)
				await process_frame
			check(most > 0, "%s: o cliente vê o efeito (%d peças)" % [ids[i], most])
			check(float(foe.get("health")) < before, "%s: a vida do lobo cai no cliente (%.0f)" % [ids[i], before - float(foe.get("health"))])
	print("FIM ", args[0])
	quit()
