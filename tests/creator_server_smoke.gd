extends SceneTree
## Modo Criador no mundo online: só a conta das opções do servidor manda, os outros veem.
## Servidor (sem --script) e dois jogadores juntos, cada um com seu APPDATA:
##   ... --headless -- --servidor --porta=41710 --gm=anateste
##   ... --headless --script res://tests/creator_server_smoke.gd -- --online a 41710   (a criadora)
##   ... --headless --script res://tests/creator_server_smoke.gd -- --online b 41710   (um jogador)
## Depois de religar o servidor, com "c" no lugar de "b": o que foi posto continua lá.
var net: Node
var director: Node
var creator: Node
var failed := 0
var lines: Array = []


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
	failed += int(not ok)
	print("PASS " if ok else "FAIL ", text)


func me() -> Node3D:
	return director.call("player_for_peer", net.multiplayer.get_unique_id()) if net.call("is_session_active") else null


func part(what: String) -> Dictionary:
	return creator.get("state")[what]


func say(text: String) -> void:
	director.get("chat").call("send", text)
	await create_timer(0.9).timeout


func enter() -> bool:
	net.call("enter_world", "guardian")
	return await until(func() -> bool: return me() != null and (director.get("progress") as Dictionary).has(net.multiplayer.get_unique_id()), 30.0)


func heard(piece: String) -> Callable:
	return func() -> bool: return lines.any(func(l: String) -> bool: return l.contains(piece))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var who := args[1]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	creator = director.get("creator")
	director.get("chat").connect("line_added", func(_k: String, _w: String, _s: int, t: String) -> void: lines.append(t))
	net = root.get_node("NetworkManager")
	net.set("server_port", int(args[2]))
	net.call("set_login", "anateste" if who == "a" else "beto", "segredo123")
	var res: Dictionary = {}
	for i in 8:
		res = await net.call("ask", "login" if who == "c" else "register")
		if res.get("ok", false):
			break
		await create_timer(2.0).timeout
	check(res.get("ok", false), "conta no servidor %s" % res.get("error", ""))
	if who == "b":
		res = await net.call("ask", "create", {"class": "guardian", "name": "GM", "appearance": {}})
		check(not res.get("ok", true), "ninguém cria personagem chamado GM")
	if who != "c":
		res = await net.call("ask", "create", {"class": "guardian", "name": "Ana" if who == "a" else "Beto", "appearance": {}})
	check(await enter(), "entra no mundo")
	if me() == null:
		print("RESULT ", failed)
		quit(1)
		return
	if who == "c":
		check(await until(func() -> bool: return part("pieces").has("torre1") and creator.call("node_of", "torre1") != null), "a torre sobreviveu ao desligar o servidor")
		check(part("world").has("n:Frontier/Village/" + casa()) and part("mobs").has("bicho1"), "a casa tirada e o ponto de bicho também")
	elif who == "a":
		await criadora()
	else:
		await jogador()
	net.call("leave_game", "")
	print("RESULT ", failed)
	quit(failed)


func casa() -> String:
	for child: Node in current_scene.get_node("Frontier/Village").get_children():
		if str(child.name).begins_with("Casa") or str(child.name).begins_with("cottage"):
			return str(child.name)
	return ""


func criadora() -> void:
	check(await until(func() -> bool: return bool(director.get("chat").get("gm_here"))), "a conta das opções é reconhecida")
	check(int(director.call("level_of", net.multiplayer.get_unique_id())) == 1, "o personagem dela não muda sozinho")
	check(await until(heard("tentei"), 90.0), "o jogador já tentou mexer")
	check(part("pieces").is_empty() and part("world").is_empty() and part("mobs").is_empty(), "nada do que ele pediu passou")
	creator.call("ask_mode", true)
	check(await until(func() -> bool: return bool(creator.get("on_here"))), "modo ligado")
	var at := me().global_position + Vector3(9, 0, 0)
	var p := [at.x, at.y, at.z]
	creator.call("ask", [["pieces", "torre1", {"k": "torre", "p": p, "y": 0.0, "s": 1.0}]])
	creator.call("ask", [["world", "n:Frontier/Village/" + casa(), {"gone": true}]])
	creator.call("ask", [["mobs", "bicho1", {"k": "wolf", "p": [p[0] + 6.0, p[1], p[2]], "l": 3, "n": 2}]])
	check(await until(func() -> bool: return part("pieces").has("torre1") and part("mobs").has("bicho1")), "torre, casa e bicho aceitos")
	me().call("set_creator_fly", true)
	me().global_position.y += 25.0
	await say("pronto")
	check(await until(heard("voltei"), 60.0), "o jogador saiu e voltou")
	check(me().global_position.y > at.y + 18.0, "o servidor não puxa quem voa para o chão")
	creator.call("ask_mode", false)
	await until(func() -> bool: return not bool(creator.get("on_here")))
	creator.call("ask", [["pieces", "torre1", null]])
	await create_timer(1.0).timeout
	check(part("pieces").has("torre1"), "com o modo desligado nem ela tira nada")
	await say("fim")


func jogador() -> void:
	check(await until(func() -> bool: return (net.get("players") as Dictionary).size() == 2, 90.0), "os dois no mundo")
	await create_timer(1.0).timeout
	check(not bool(director.get("chat").get("gm_here")), "jogador comum não é criador")
	var p := me().global_position
	creator.call("ask_mode", true)
	creator.rpc_id(1, "_request_mode", true)
	creator.call("ask", [["pieces", "invasor", {"k": "torre", "p": [p.x, p.y, p.z], "y": 0.0, "s": 1.0}]])
	creator.call("ask", [["world", "n:Frontier/Village/" + casa(), {"gone": true}]])
	creator.call("ask", [["mobs", "invasor", {"k": "wolf", "p": [p.x, p.y, p.z], "l": 40, "n": 6}]])
	for text: String in ["/modo", "/tudo", "/gm beto", "/ouro 999"]:
		await say(text)
	check(not bool(creator.get("on_here")) and await until(heard("Só o criador")), "todo pedido dele é recusado")
	var panel := get_first_node_in_group("creator_panel")
	panel.call("toggle")
	await create_timer(0.5).timeout
	check(not bool(panel.get("active")), "F10 não abre nada para ele")
	check(int(director.call("level_of", net.multiplayer.get_unique_id())) == 1 and int(director.get("stash").get("gold", 0)) == 0, "e ele não ganhou nada")
	await say("tentei")
	check(await until(heard("pronto"), 60.0), "a criadora construiu")
	var house := current_scene.get_node("Frontier/Village/" + casa()) as Node3D
	check(await until(func() -> bool: return creator.call("node_of", "torre1") != null and not house.is_visible_in_tree()), "ele vê a torre e a casa sumir")
	check(await until(func() -> bool: return get_nodes_in_group("enemies").any(func(e: Node) -> bool: return str(e.get("kind")) == "wolf" and int(e.get("level")) == 3)), "e o lobo de nível 3")
	net.call("leave_game", "")
	await create_timer(2.5).timeout
	check(house.is_visible_in_tree() and creator.call("node_of", "torre1") == null, "ao sair o mapa volta ao normal")
	await net.call("ask", "login")
	check(await enter(), "entra de novo")
	check(await until(func() -> bool: return creator.call("node_of", "torre1") != null and not house.is_visible_in_tree()), "quem entra depois recebe tudo")
	await say("voltei")
	check(await until(heard("fim"), 40.0), "a criadora terminou")
