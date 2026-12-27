extends SceneTree
## Mundo online de ponta a ponta: contas, entrada, separação por personagem e volta.
## Servidor (sem --script) e dois jogadores, juntos, cada um com seu APPDATA:
##   ... --headless -- --servidor --porta=41700 --gm=anateste
##   ... --headless --script res://tests/mmo_server_smoke.gd -- --online a 41700
##   ... --headless --script res://tests/mmo_server_smoke.gd -- --online b 41700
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
	var user := "anateste" if a else "beto"
	net.call("set_login", user, "segredo123")
	var res: Dictionary = {}
	for i in 5:
		res = await net.call("ask", "register")
		if res.get("ok", false):
			break
		await create_timer(2.0).timeout
	check(res.get("ok", false), "cria a conta no servidor %s" % res.get("error", ""))
	net.call("set_login", user, "errada")
	check(not (await net.call("ask", "login")).get("ok", true), "senha errada não entra")
	net.call("set_login", user, "segredo123")
	var look := {"hair": "topete"}
	res = await net.call("ask", "create", {"class": "guardian", "name": "Ana" if a else "Beto", "appearance": look, "level": 40, "progress": {"xp": 999999}})
	check(res.get("ok", false) and int(res["characters"]["guardian"]["progress"]["xp"]) == 0, "cria o personagem do zero, sem aceitar nível vindo do jogo")
	if not a:
		res = await net.call("ask", "create", {"class": "ranger", "name": "BETO", "appearance": look})
		check(not res.get("ok", true), "nome repetido é recusado")
	check(await enter("guardian"), "entra no mundo")
	if me() == null:
		print("RESULT ", failed)
		quit(1)
		return
	check(not net.multiplayer.is_server() and not (net.get("players") as Dictionary).has(1), "o servidor não é um jogador")
	check(await until(func() -> bool: return (net.get("players") as Dictionary).size() == 2 and get_nodes_in_group("players").size() == 2, 90.0), "os dois se veem")
	await create_timer(1.0).timeout
	var quests: Node = director.get("quests")
	if a:
		await say("/ouro 500")
		check(gold() == 500, "o ouro da Ana entra (%d)" % gold())
		await say("/missoes")
		check(int(quests.get("captain")) == 2 and int(director.get("campaign").get("step")) > 5, "as missões da Ana avançam")
		await say("/trazer todos")
		await say("/convidar beto")
		check(await until(func() -> bool: return (director.get("party").get("mates") as Array).size() == 1), "Beto aceita o convite e o grupo aparece")
		await shot("grupo")
		await say("/criar lobo 1 1")
		await until(func() -> bool: return get_nodes_in_group("enemies").size() > 0)
		var big := {"hp": 0.0, "base": 0.0}
		var before := xp()
		var hero := me()
		var limit := Time.get_ticks_msec() + 14000
		while Time.get_ticks_msec() < limit and xp() == before:
			var foe: Node3D
			for e: Node3D in get_nodes_in_group("enemies"):
				if e.call("is_alive") and (foe == null or e.global_position.distance_to(hero.global_position) < foe.global_position.distance_to(hero.global_position)):
					foe = e
			if foe != null:
				if foe.has_meta("base_hp"):
					big["hp"] = maxf(big["hp"], foe.get("max_health"))
					big["base"] = foe.get_meta("base_hp")
				else:
					foe.set_meta("base_hp", foe.get("max_health"))
				hero.global_position = foe.global_position + Vector3(1.1, 0.1, 0)
				var aim := (foe.global_position - hero.global_position).normalized()
				hero.rpc_id(1, "_server_attack", 0, hero.global_position, aim, foe.global_position)
			await create_timer(0.25).timeout
			if big["hp"] > 0.0 and not has_meta("luta"):
				set_meta("luta", true)
				await shot("luta")
		check(xp() > before, "Ana ganha XP pelo abate (%d -> %d)" % [before, xp()])
		check(big["hp"] > big["base"] * 1.5, "em grupo o monstro fica mais forte (%d -> %d de vida)" % [big["base"], big["hp"]])
		check(gold() == 500, "o ouro só entra ao pegar a sacolinha")
		var bags: Dictionary = director.get("loot").get("bags")
		if await until(func() -> bool: return not (director.get("loot").get("bags") as Dictionary).is_empty(), 4.0):
			bags = director.get("loot").get("bags")
			hero.global_position = bags[bags.keys()[0]]["pos"] + Vector3(0.5, 0.2, 0)
			await create_timer(0.6).timeout
			check(bags.size() == 1, "Ana vê só a sacolinha dela")
			director.get("loot").call("take", bags.keys()[0] + 1)      # tenta a do Beto, que não é dela
			await create_timer(0.8).timeout
			check(gold() == 500, "e não consegue pegar a do Beto")
			director.get("loot").call("take", bags.keys()[0])
			check(await until(func() -> bool: return gold() > 500, 4.0), "Ana pega o ouro (%d)" % gold())
		else:
			check(false, "a sacolinha cai")
		await create_timer(7.0).timeout
	else:
		var at_first := xp()
		await say("/ouro 900")
		check(gold() == 0, "quem não é GM não cria ouro")
		check(await until(func() -> bool: return director.get("party").get("invited_by") == "Ana", 40.0), "o convite da Ana chega")
		check(gold() == 0, "o ouro da Ana não aparece para o Beto (%d)" % gold())
		check(int(quests.get("captain")) == 0 and int(director.get("campaign").get("step")) == 0, "as missões da Ana não mexem nas do Beto")
		director.get("party").call("press")
		check(await until(func() -> bool: return xp() > at_first, 25.0), "Beto, ao lado, também ganha XP (%d)" % xp())
		await create_timer(4.0).timeout
		var mine: Dictionary = director.get("loot").get("bags")
		check(mine.size() == 1 and gold() == 0, "Ana pegou a dela e a do Beto continua no chão")
		if not mine.is_empty():
			me().global_position = mine[mine.keys()[0]]["pos"] + Vector3(0.5, 0.2, 0)
			await create_timer(0.6).timeout
			director.get("loot").call("take", mine.keys()[0])
		check(await until(func() -> bool: return gold() > 0, 5.0), "e ele pega a própria sacolinha (%d de ouro)" % gold())
		check(int(quests.call("total_kills")) > 0, "e o abate conta para as missões dele")
	var kept_xp := xp()
	var kept_gold := gold()
	net.call("leave_game", "")
	await create_timer(2.5).timeout
	res = await net.call("ask", "login")
	check(int(res["characters"]["guardian"]["progress"]["xp"]) >= kept_xp and kept_xp > 0, "ao sair, o servidor salva na hora")
	check(await enter("guardian"), "entra de novo")
	await create_timer(1.0).timeout
	check(gold() == kept_gold and xp() >= kept_xp, "volta com o mesmo ouro (%d) e XP" % gold())
	check(int(quests.get("captain")) == (2 if a else 0), "e com as próprias missões")
	if not a:
		var again: Dictionary = await net.call("ask", "delete", {"class": "guardian"})
		check(not again.get("ok", true), "não apaga personagem que está no mundo")
	net.call("leave_game", "")
	print("RESULT ", failed)
	quit(failed)
