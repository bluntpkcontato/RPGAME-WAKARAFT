extends SceneTree
## Modo invisível no mundo online: o criador assiste de cima e o outro jogador não percebe.
##   ... --headless -- --servidor --porta=41720 --gm=anateste
##   ... --headless --script res://tests/creator_watch_smoke.gd -- --online a 41720   (criadora)
##   ... --headless --script res://tests/creator_watch_smoke.gd -- --online b 41720   (jogador)
var net: Node
var director: Node
var creator: Node
var failed := 0
var lines: Array = []


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 25.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await physics_frame
	return false


func check(ok: bool, text: String) -> void:
	failed += int(not ok)
	print("PASS " if ok else "FAIL ", text)


func body(mine: bool) -> Node3D:
	for node: Node in current_scene.get_node("Players").get_children():
		if (node.name == str(net.multiplayer.get_unique_id())) == mine and not node.is_queued_for_deletion():
			return node
	return null


func say(text: String) -> void:
	director.get("chat").call("send", text)
	await create_timer(0.7).timeout


## Com janela e uma pasta no fim da linha de comando, guarda fotos.
func shot(title: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 3 and DisplayServer.get_name() != "headless":
		for i in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[3].path_join(title + ".png"))


func heard(piece: String) -> Callable:
	return func() -> bool: return lines.any(func(l: String) -> bool: return l.contains(piece))


func enter() -> bool:
	net.call("enter_world", "guardian")
	return await until(func() -> bool: return net.call("is_session_active") and body(true) != null and (director.get("progress") as Dictionary).has(net.multiplayer.get_unique_id()), 40.0)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var a := args[1] == "a"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	creator = director.get("creator")
	director.get("chat").connect("line_added", func(_k: String, _w: String, _s: int, t: String) -> void: lines.append(t))
	net = root.get_node("NetworkManager")
	net.set("server_port", int(args[2]))
	net.call("set_login", "anateste" if a else "beto", "segredo123")
	for i in 8:
		if (await net.call("ask", "register")).get("ok", false):
			break
		await create_timer(2.0).timeout
	await net.call("ask", "create", {"class": "guardian", "name": "Ana" if a else "Beto", "appearance": {}})
	check(await enter(), "entra no mundo")
	check(await until(func() -> bool: return get_nodes_in_group("players").size() == 2, 90.0), "os dois se veem no começo")
	if a:
		await criadora()
	else:
		await jogador()
	net.call("leave_game", "")
	print("RESULT ", failed)
	quit(failed)


func criadora() -> void:
	check(await until(heard("tentei")), "o jogador tentou ficar invisível")
	check(body(false).is_in_group("players") and body(false).visible, "e continua à vista")
	var beto := int(str(body(false).name))
	var panel := get_first_node_in_group("creator_panel")
	await panel.call("watch", beto)
	check(bool(creator.get("unseen_here")) and bool(body(true).get("creator_fly")), "assistir já deixa invisível e voando")
	check(await until(func() -> bool: return Vector2(body(true).global_position.x - body(false).global_position.x, body(true).global_position.z - body(false).global_position.z).length() < 1.0), "a câmera dela está em cima dele")
	check(not bool(body(true).call("set_creator_fly", false)), "invisível não pousa")
	await say("oi, sou eu")
	check(heard("falar mostraria").call(), "falar não entrega")
	await say("/aviso agora")
	check(await until(heard("andei")), "ele andou para longe")
	await create_timer(1.0).timeout
	check(body(true).global_position.distance_to(body(false).global_position) < 1.5, "e ela foi junto")
	await shot("assistindo")
	panel.call("toggle")
	panel.call("show_tab", 4)
	check(bool(panel.get("active")) and panel.get("_list").find_children("*", "Button", true, false).size() == 3, "a aba mostra o jogador")
	await shot("aba-jogadores")
	panel.call("close")
	# cai e volta: continua invisível
	net.call("leave_game", "")
	await create_timer(2.5).timeout
	await net.call("ask", "login")
	check(await enter(), "entra de novo")
	check(await until(func() -> bool: return bool(creator.get("unseen_here")) and bool(body(true).get("creator_fly")) and bool(body(true).get("unseen"))), "e volta já invisível")
	await create_timer(2.0).timeout
	await say("/aviso voltei")
	check(await until(heard("nada mudou"), 60.0), "ele não notou a volta")
	creator.call("ask_unseen", false)
	check(await until(func() -> bool: return not bool(creator.get("unseen_here"))), "aparece de novo")
	await create_timer(1.0).timeout
	body(true).global_position += Vector3(5, 2, 0)
	check(await until(heard("vi voce"), 40.0), "e ele a vê")


func notices() -> Array:
	return get_meta("avisos", [])


func gone() -> bool:
	var ana := body(false)
	return (ana == null or (not ana.is_visible_in_tree() and not ana.is_in_group("players"))) and (net.get("players") as Dictionary).size() == 1


func jogador() -> void:
	director.connect("event_raised", func(_k: String, t: String) -> void: set_meta("avisos", notices() + [t]))
	var told := func(piece: String) -> Callable: return func() -> bool: return notices().any(func(t: String) -> bool: return t.contains(piece)) or heard(piece).call()
	creator.call("ask_unseen", true)
	creator.rpc_id(1, "_request_unseen", true)
	await create_timer(1.0).timeout
	await say("tentei")
	check(not bool(creator.get("unseen_here")), "jogador comum não fica invisível")
	check(await until(gone), "a Ana some: corpo, grupo e lista")
	check(await until(heard("Ana saiu")), "para ele, ela saiu do mundo")
	var last: Vector3 = body(false).position if body(false) != null else Vector3.ZERO
	check(await until(told.call("agora")), "o aviso chega sem nome")
	check(not heard("sou eu").call(), "a fala dela não chega")
	var me := body(true)
	me.set("immortal", true)
	me.global_position += Vector3(14, 1, 6)
	await create_timer(2.0).timeout
	check(body(false) == null or body(false).position.is_equal_approx(last), "a posição dela não é enviada a ele")
	lines.clear()
	await say("/quem")
	check(heard("Beto").call() and not heard("Ana").call(), "/quem não a mostra")
	await say("/convidar Ana")
	check(heard("Não achei").call(), "nem dá para convidar")
	lines.clear()
	await say("andei")
	var slipped := [false]
	var watch := func() -> bool:
		slipped[0] = slipped[0] or get_nodes_in_group("players").size() > 1 or (net.get("players") as Dictionary).size() > 1
		return told.call("voltei").call()
	check(await until(watch, 60.0), "ela saiu e voltou")
	check(gone() and not slipped[0] and not heard("Ana").call(), "sem aparecer nem por um instante")
	# quem entra com ela já invisível também não a vê
	net.call("leave_game", "")
	await create_timer(2.5).timeout
	await net.call("ask", "login")
	check(await enter(), "ele entra de novo")
	await create_timer(1.0).timeout
	check(gone(), "e continua sem vê-la")
	await say("nada mudou")
	check(await until(func() -> bool: return not gone() and body(false) != null and body(false).is_visible_in_tree() and body(false).is_in_group("players")), "ela aparece de novo")
	var was: Vector3 = body(false).position
	check(await until(func() -> bool: return body(false).position.distance_to(was) > 3.0 or body(false).position.distance_to(body(true).position) < 200.0), "com a posição de verdade")
	await say("vi voce")
