extends SceneTree
## Baú do Ivo no mundo online: cada um vê só o seu, e o que foi guardado continua lá ao voltar.
## Servidor com --gm=anateste, papel a; depois dele, b e volta (juntos), como em mmo_server_smoke.gd.
var net: Node
var director: Node
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 15.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func check(ok: bool, text: String) -> void:
	failed += int(not ok)
	print("PASS " if ok else "FAIL ", text)


func me() -> Node3D:
	return director.call("player_for_peer", net.multiplayer.get_unique_id()) if net.call("is_session_active") else null


func kept(res: String) -> int:
	var box: Dictionary = director.get("progress").get(net.multiplayer.get_unique_id(), {}).get("chest", {})
	return int(box.get("mats", {}).get(res, 0))


func bag(res: String) -> int:
	return int(director.get("stash").get(res, 0))


func enter() -> bool:
	net.call("enter_world", "guardian")
	return await until(func() -> bool: return me() != null and (director.get("progress") as Dictionary).has(net.multiplayer.get_unique_id()), 25.0)


func to_keeper() -> void:
	var ivo: Node3D = current_scene.get_node("Frontier/Village/Npc_keeper")
	me().global_position = ivo.global_position + Vector3(0, 0.1, 1.9)
	await create_timer(1.2).timeout


func run() -> void:
	create_timer(85.0).timeout.connect(func() -> void: quit(9))
	var args := OS.get_cmdline_user_args()
	var a := args[1] == "a"
	var ana := args[1] != "b"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	net = root.get_node("NetworkManager")
	net.set("server_port", int(args[2]))
	net.call("set_login", "anateste" if ana else "beto", "segredo123")
	for i in 20:
		if (await net.call("ask", "login" if args[1] == "volta" else "register")).get("ok", false):
			break
		await create_timer(0.5).timeout
	if args[1] != "volta":
		await net.call("ask", "create", {"class": "guardian", "name": "ANA" if ana else "BETO", "appearance": {}})
	check(await enter(), "entrou no mundo")
	var chest: Node = director.get("chest")
	var wood := bag("wood")
	if a:
		director.get("chat").call("send", "/item wood 30")
		await until(func() -> bool: return bag("wood") > wood, 6.0)
		wood = bag("wood")
		check(wood > 0, "Ana tem madeira para guardar (%d)" % wood)
		chest.rpc_id(1, "request_move", "wood", 5, true)
		await create_timer(1.0).timeout
		check(kept("wood") == 0, "longe do Ivo não guarda")
		await to_keeper()
		chest.rpc_id(1, "request_move", "wood", 5, true)
		check(await until(func() -> bool: return kept("wood") == 5 and bag("wood") == wood - 5, 6.0), "guardou 5 e saíram da mochila (baú %d, mochila %d)" % [kept("wood"), bag("wood")])
		chest.rpc_id(1, "request_move", "wood", 2, false)
		check(await until(func() -> bool: return kept("wood") == 3 and bag("wood") == wood - 3, 6.0), "tirou 2")
		await create_timer(2.5).timeout
	elif args[1] == "volta":
		check(await until(func() -> bool: return kept("wood") == 3, 6.0), "o baú continua com 3 depois de sair e voltar (%d)" % kept("wood"))
	else:
		await to_keeper()
		check(kept("wood") == 0, "Beto não vê nada da Ana no baú dele")
		chest.rpc_id(1, "request_move", "wood", 3, false)
		await create_timer(1.0).timeout
		check(bag("wood") == wood, "e não consegue tirar o que é dela")
	print("RESULT %d" % failed)
	net.call("leave_game", "")
	quit(failed)
