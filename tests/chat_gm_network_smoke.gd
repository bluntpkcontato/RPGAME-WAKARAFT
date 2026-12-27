extends SceneTree
## Permissão de GM pela rede. Dois processos com a mesma porta:
##   ... --headless --script res://tests/chat_gm_network_smoke.gd -- host 57963
##   ... --headless --script res://tests/chat_gm_network_smoke.gd -- client 57963
const GmAccess = preload("res://scripts/game/gm_access.gd")

var lines: Array = []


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
	print("PASS " if ok else "FAIL ", text)


func heard(kind: String, part: String) -> Callable:
	return func() -> bool: return lines.any(func(l: Array) -> bool: return l[0] == kind and str(l[3]).contains(part))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var host := args[0] == "host"
	var temp := OS.get_environment("TEMP").path_join("ecos-chatnet-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp)
	GmAccess.path = temp.path_join("gm.cfg")
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", temp.path_join("mundo.save"))
	var chat: Node = director.get("chat")
	chat.set("log_path", temp.path_join("registro.txt"))
	chat.connect("line_added", func(k: String, w: String, s: int, t: String) -> void: lines.append([k, w, s, t]))
	var net := root.get_node("NetworkManager")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Dono" if host else "GM"
	hud.port_input.text = args[1]
	hud.address_input.text = "127.0.0.1"
	if host:
		hud.start_host()
	else:
		await create_timer(3.0).timeout
		hud.start_join()
	var players := current_scene.get_node("Players")
	if not await until(func() -> bool: return players.get_child_count() == 2, 25.0):
		check(false, "os dois entram")
		quit(1)
		return
	await create_timer(1.0).timeout
	if host:
		var other := 0
		for peer: int in net.get("players"):
			other = peer if peer != 1 else other
		check(net.get("players")[other]["name"] == "Jogador 2", "visitante chamado GM perde o nome reservado")
		check(int(director.call("level_of", other)) == 1, "e não ganha a conta GM")
		check(await until(heard("say", "tentei")), "o anfitrião ouve o visitante")
		check(int(director.get("stash").get("gold", 0)) == 0 and director.get("phase") == "day", "os comandos do visitante não passaram")
		check(not FileAccess.file_exists(temp.path_join("registro.txt")), "comando recusado não entra no registro")
		chat.call("send", "/gm jogador_2")
		check(await until(func() -> bool: return int(director.get("stash").get("gold", 0)) == 77), "promovido, o visitante usa /ouro")
		check(await until(heard("say", "voltei")), "o visitante foi e voltou")
		chat.call("send", "/nivel 12 jogador_2")
		chat.call("send", "/trazer todos")
		check(await until(heard("say", "cheguei")), "o visitante foi trazido")
		chat.call("send", "/gm tirar jogador_2")
		check(await until(heard("say", "sem poder")), "o visitante perde o poder")
		check(int(director.get("stash").get("gold", 0)) == 77 and GmAccess.all().is_empty(), "e /ouro não passa mais")
		chat.get("_recent").clear()
		chat.call("send", "/expulsar jogador_2")
		check(await until(func() -> bool: return (net.get("players") as Dictionary).size() == 1, 10.0) and await until(heard("info", "Jogador 2 saiu"), 5.0), "expulso, com aviso de saída")
	else:
		var me: Variant = null
		for p: Node in players.get_children():
			if p.is_multiplayer_authority():
				me = p
		check(not chat.get("gm_here"), "o visitante não é GM")
		for text: String in ["/ouro 999", "/hora noite", "/gm GM"]:
			chat.call("send", text)
		check(await until(heard("error", "Só um GM")), "o visitante recebe a recusa")
		# chamar direto o que só o anfitrião manda também não funciona
		chat.rpc_id(1, "_line", "ok", "", 0, "falso")
		chat.rpc_id(1, "set_immortal", true)
		chat.call("send", "tentei")
		check(await until(func() -> bool: return chat.get("gm_here")), "promovido")
		await create_timer(5.0).timeout
		chat.call("send", "/ouro 77")
		chat.call("send", "/gm jogador_2")
		check(await until(heard("error", "Só o dono")), "GM promovido não promove outros")
		var from: Vector3 = me.global_position
		chat.call("send", "/ir pomar")
		check(await until(func() -> bool: return me.global_position.distance_to(from) > 30.0), "o visitante viaja")
		chat.call("send", "voltei")
		check(await until(func() -> bool: return me.global_position.distance_to(from) < 15.0), "e é trazido de volta")
		check(await until(func() -> bool: return int(director.call("level_of", me.peer_id())) == 12), "o nível novo chega ao visitante")
		chat.call("send", "cheguei")
		check(await until(func() -> bool: return not chat.get("gm_here")), "deixa de ser GM")
		await create_timer(5.0).timeout
		chat.call("send", "/ouro 5")
		await create_timer(0.5).timeout
		chat.call("send", "sem poder")
		check(await until(func() -> bool: return not net.call("is_session_active")), "o expulso volta para o início")
	print("FIM ", args[0])
	quit()
