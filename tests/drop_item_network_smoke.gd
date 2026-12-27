extends SceneTree
## Largar pela rede: o cliente larga, os dois veem a sacolinha e o anfitrião pega.
##   ... --script res://tests/drop_item_network_smoke.gd -- host 57963
##   ... --script res://tests/drop_item_network_smoke.gd -- client 57963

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
	var loot: Node = director.get("loot")
	var bags := func() -> Dictionary: return loot.get("bags")
	var hides := func() -> int: return int((director.get("stash") as Dictionary).get("hide", 0))
	var me: Variant
	for p: Node3D in players.get_children():
		if p.is_multiplayer_authority():
			me = p
	var other := 0
	for p: Node3D in players.get_children():
		if p != me:
			other = int(str(p.name))
	var bandages := func(peer: int) -> int: return int(director.get("survival").call("status", peer).get("bandage", 0))
	if host:
		director.get("stash")["hide"] = 7
		director.get("survival").call("status", other)["bandage"] = 2
		director.get("survival").set("_dirty", true)
		director.set("_dirty", true)
		check(await until(func() -> bool: return bags.call().size() == 1 and hides.call() == 3 and bags.call().values()[0]["items"].get("bandage", 0) == 2), "o anfitrião vê o que o cliente largou")
		await create_timer(1.0).timeout
		var had: int = bandages.call(me.peer_id())
		me.global_position = (bags.call().values()[0]["pos"] as Vector3) + Vector3(0.5, 0.1, 0)
		me.reset_physics_interpolation()
		await create_timer(0.5).timeout
		loot.call("take", bags.call().keys()[0])
		check(await until(func() -> bool: return bags.call().is_empty(), 5.0), "o anfitrião esvazia a sacolinha")
		check(hides.call() == 7 and bandages.call(me.peer_id()) == had + 2 and bandages.call(other) == 0, "os curativos trocam de dono")
		await create_timer(3.0).timeout
	else:
		check(await until(func() -> bool: return hides.call() == 7 and bandages.call(me.peer_id()) == 2), "o estoque chega ao cliente")
		loot.call("drop", "hide", 4)
		loot.call("drop", "bandage", 9)
		check(await until(func() -> bool: return bags.call().size() == 1 and hides.call() == 3 and bandages.call(me.peer_id()) == 0), "o cliente larga e vê a sacolinha")
		check(await until(func() -> bool: return bags.call().is_empty() and hides.call() == 7), "some para o cliente quando o outro pega")
	print("FIM ", args[0])
	quit()
