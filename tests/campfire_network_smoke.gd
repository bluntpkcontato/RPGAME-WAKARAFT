extends SceneTree
## Fogueira pela rede: o cliente acende, o anfitrião paga e os dois veem; ela some quando ele sai.
##   ... --script res://tests/campfire_network_smoke.gd -- host 57961
##   ... --script res://tests/campfire_network_smoke.gd -- client 57961

func _initialize() -> void:
	run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func until(test: Callable, seconds := 40.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)


func lit() -> Array:
	return get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return str(n.name).begins_with("Fire_campfire") and not n.is_queued_for_deletion())


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := args[0] == "host"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = args[0]
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if host:
		hud.start_host()
	else:
		await create_timer(3.0).timeout
		hud.start_join()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count() == 2):
		check(false, "os dois jogadores entram")
		quit(1)
		return
	await frames(60)
	var stash := func() -> int: return int((director.get("stash") as Dictionary).get("wood", 0))
	if host:
		director.get("stash")["wood"] = 20
		director.set("_dirty", true)
		check(await until(func() -> bool: return lit().size() == 1), "o anfitrião vê a fogueira do cliente")
		check(stash.call() == 15, "o anfitrião cobrou 5 madeiras (%d)" % stash.call())
		check(await until(func() -> bool: return players.get_child_count() == 1), "o cliente sai")
		check(await until(func() -> bool: return lit().is_empty(), 5.0), "a fogueira dele some junto")
	else:
		check(await until(func() -> bool: return stash.call() == 20), "o estoque chega ao cliente")
		var me: Variant
		for p: Node3D in players.get_children():
			if p.is_multiplayer_authority():
				me = p
		me.global_position = Vector3(84, 0.1, -8)
		me.reset_physics_interpolation()
		await create_timer(1.0).timeout
		check(str(me.light_campfire()).is_empty(), "o cliente acende com B")
		check(await until(func() -> bool: return lit().size() == 1), "o cliente vê a própria fogueira")
		me.health = 30.0
		await create_timer(2.5).timeout
		check(me.health > 33.0, "o cliente descansa no fogo (%.0f)" % me.health)
		await create_timer(1.0).timeout
	print("FIM ", args[0])
	quit()
