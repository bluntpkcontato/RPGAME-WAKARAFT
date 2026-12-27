extends SceneTree
## Dois jogadores no mesmo grupo: a luta do acampamento é dos dois, mas cada um abre as suas jaulas,
## vê o seu aldeão correr e ganha o seu XP. Servidor com --gm=anateste, papéis a e b, como em
## mmo_server_smoke.gd:
##   ... --headless --script res://tests/mmo_rescue_smoke.gd -- --online a 41700
var net: Node
var director: Node
var failed := 0
var events: Array = []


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


func xp() -> int:
	return int(director.call("xp_of", net.multiplayer.get_unique_id()))


func gold() -> int:
	return int(director.get("stash").get("gold", 0))


func say(text: String) -> void:
	director.get("chat").call("send", text)
	await create_timer(0.9).timeout


## Com janela e uma pasta no fim da linha de comando, guarda fotos.
func shot(title: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 3:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[3].path_join(title + ".png"))


func enter(cls: String) -> bool:
	net.call("enter_world", cls)
	return await until(func() -> bool: return me() != null and (director.get("progress") as Dictionary).has(net.multiplayer.get_unique_id()), 25.0)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var a := args[1] == "a"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	net = root.get_node("NetworkManager")
	director.connect("event_raised", func(_k: String, t: String) -> void: events.append(t))
	net.set("server_port", int(args[2]))
	net.call("set_login", "anateste" if a else "beto", "segredo123")
	for i in 8:
		if (await net.call("ask", "register")).get("ok", false):
			break
	await net.call("ask", "create", {"class": "guardian", "name": "ANA" if a else "BETO", "appearance": {}})
	check(await enter("guardian"), "entrou no mundo")
	check(await until(func() -> bool: return (net.get("players") as Dictionary).size() == 2, 40.0), "os dois estão no mundo")
	var party: Node = director.get("party")
	var terr: Node = director.get("territories")
	if a:
		await say("/imortal")
		await say("/imortal BETO")
		await say("/convidar BETO")
	else:
		await until(func() -> bool: return not str(party.get("invited_by")).is_empty())
		party.call("press")
	check(await until(func() -> bool: return (party.get("mates") as Array).size() == 1), "estão no mesmo grupo")
	var cage: Node3D = current_scene.get_node("Territory_goblin_camp/Cage_0")
	var prisoner: Node3D = cage.get("_prisoner")
	var door: Node3D = cage.get("_door")
	me().global_position = cage.global_position + Vector3(2.2, 0.1, 0.0 if a else 1.2)
	check(await until(func() -> bool: return get_nodes_in_group("enemies").size() >= 4, 20.0), "o acampamento acordou")
	check(terr.call("status", "goblin_camp") == "held", "e as jaulas estão trancadas")
	await create_timer(2.0).timeout
	if a:
		# /limpar poupa os guardas: é preciso vencer mesmo.
		await say("/nivel 40")
		var limit := Time.get_ticks_msec() + 30000
		while Time.get_ticks_msec() < limit and terr.call("status", "goblin_camp") == "held":
			var foe: Node3D = null
			for e: Node3D in get_nodes_in_group("enemies"):
				if e.call("is_alive") and (foe == null or e.global_position.distance_to(me().global_position) < foe.global_position.distance_to(me().global_position)):
					foe = e
			if foe != null:
				me().global_position = foe.global_position + Vector3(1.1, 0.1, 0)
				me().rpc_id(1, "_server_attack", 0, me().global_position, (foe.global_position - me().global_position).normalized(), foe.global_position)
			await create_timer(0.25).timeout
	check(await until(func() -> bool: return terr.call("status", "goblin_camp") != "held", 40.0), "a vitória vale para os dois")
	await create_timer(1.0).timeout
	me().global_position = cage.global_position + Vector3(2.2, 0.1, 0.0 if a else 1.2)
	await create_timer(0.8).timeout
	var before := xp()
	if a:
		cage.rpc_id(1, "request_free")
		check(await until(func() -> bool: return bool(terr.call("is_freed", "goblin_camp", 0)), 5.0), "Ana libertou o aldeão dela")
		check(xp() == before + 40 or await until(func() -> bool: return xp() == before + 40, 3.0), "Ana ganhou os 40 de XP")
		await create_timer(1.5).timeout
		check(door.rotation_degrees.y < -90.0 and prisoner.visible and prisoner.position.length() > 1.5, "Ana vê a porta abrir e o aldeão correr")
		await create_timer(8.0).timeout
		check(int(terr.call("rescued_count")) == 1, "o que Beto fez não mudou a contagem de Ana")
	else:
		await create_timer(4.0).timeout
		check(not bool(terr.call("is_freed", "goblin_camp", 0)) and int(terr.call("rescued_count")) == 0, "para Beto ninguém foi libertado ainda")
		check(is_zero_approx(door.rotation_degrees.y) and prisoner.visible and prisoner.position.length() < 0.5, "Beto ainda vê o aldeão preso")
		check(xp() == before, "Beto não ganhou XP pelo resgate de Ana")
		cage.rpc_id(1, "request_free")
		check(await until(func() -> bool: return bool(terr.call("is_freed", "goblin_camp", 0)), 5.0), "Beto liberta o dele")
		await create_timer(1.5).timeout
		check(door.rotation_degrees.y < -90.0 and prisoner.visible and prisoner.position.length() > 1.5, "e vê a própria animação")
		check(events.any(func(t: String) -> bool: return "Aldeão libertado! (1/" in t), "a contagem dele começa em 1")
		check(events.filter(func(t: String) -> bool: return "Aldeão libertado" in t).size() == 1, "e só ouviu o aviso dele")
		await create_timer(3.0).timeout
	print("RESULT %d" % failed)
	net.call("leave_game", "")
	quit(failed)
