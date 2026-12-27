extends SceneTree
## FPS com 5 jogadores de verdade soltando poder. Servidor com --gm=bot0, um processo por jogador:
##   (janela)  ... --windowed --script res://tests/mmo_party_fps.gd -- --online 0 41700 pasta_das_fotos
##   (sem tela) ... --headless --script res://tests/mmo_party_fps.gd -- --online 1..4 41700
const CLASSES := ["guardian", "arcanist", "arcanist", "ranger", "druid"]
const NAMES := ["Bot Zero", "Bot Um", "Bot Dois", "Bot Tres", "Bot Quatro"]
var net: Node
var director: Node


func _initialize() -> void:
	run.call_deferred()


func me() -> Node3D:
	return director.call("player_for_peer", net.multiplayer.get_unique_id()) if net.call("is_session_active") else null


func say(text: String) -> void:
	director.get("chat").call("send", text)
	await create_timer(1.1).timeout


func measure(title: String, seconds: float) -> void:
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var parts := [0.0, 0.0, 0.0, 0.0]
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var limit := last + int(seconds * 1e6)
	while last < limit:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		parts[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		parts[1] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		parts[2] += RenderingServer.viewport_get_measured_render_time_cpu(view)
		parts[3] += RenderingServer.viewport_get_measured_render_time_gpu(view)
	times.sort()
	var sum := 0.0
	for t in times:
		sum += t
	var slow := times[int(times.size() * 0.99)]
	print("FPS %s: média %.0f, piores 1%% %.0f, pior quadro %.0f ms, bichos %d" % [title, 1000.0 * times.size() / sum, 1000.0 / slow, times[-1], get_nodes_in_group("enemies").size()])
	print("      ms por quadro: scripts %.1f, física %.1f, desenho CPU %.1f, placa %.1f, chamadas %d" % [parts[0] / times.size(), parts[1] / times.size(), parts[2] / times.size(), parts[3] / times.size(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])


func cast(index: int, foe: Node3D) -> void:
	var hero := me()
	if hero == null:
		return
	var at := foe.global_position if foe != null else hero.global_position + Vector3(2, 0, 2)
	var aim := at - hero.global_position
	aim.y = 0
	hero.rpc_id(1, "_server_attack", index % 3, hero.global_position, aim.normalized(), at)
	director.get_node("Powers").rpc_id(1, "request", index % 5, aim, at)
	if index % 4 == 0:
		hero.rpc_id(1, "_server_special", hero.global_position, aim.normalized())


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var who := int(args[1])
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	net = root.get_node("NetworkManager")
	net.set("server_port", int(args[2]))
	net.call("set_login", "bot%d" % who, "senha de teste")
	for i in 8:
		if (await net.call("ask", "register")).get("ok", false):
			break
	await net.call("ask", "create", {"class": CLASSES[who], "name": NAMES[who], "appearance": {}})
	net.call("enter_world", CLASSES[who])
	while me() == null:
		await process_frame
	if who > 0:
		Engine.max_fps = 20
		# Robô leve: só a rede e os corpos. Cada amigo usa o próprio PC; aqui estão todos no mesmo.
		for part: Node in current_scene.get_children():
			if not str(part.name) in ["Players", "GameDirector", "PlayerSpawner", "EnemySpawner", "Enemies"] and not part is MultiplayerSpawner:
				part.process_mode = Node.PROCESS_MODE_DISABLED
		var n := who
		while net.call("is_session_active"):
			await create_timer(0.45).timeout
			if not (director.get("party").get("invited_by") as String).is_empty():
				director.get("party").call("press")
			var hero := me()
			if hero == null:
				continue
			hero.set("mana", hero.get("max_mana"))
			hero.set("health", hero.get("max_health"))
			# só luta depois que o líder chamou os monstros
			var foe: Node3D = null
			for e: Node3D in get_nodes_in_group("enemies"):
				if e.global_position.distance_to(hero.global_position) < 16.0:
					foe = e
			if foe != null:
				n += 1
				cast(n, foe)
		quit()
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await create_timer(3.0).timeout
	await measure("chegando", 4.0)
	while (net.get("players") as Dictionary).size() < (int(args[4]) if args.size() > 4 else 5):
		await create_timer(0.5).timeout
	await say("/imortal")
	for i in range(1, (net.get("players") as Dictionary).size()):
		await say("/nivel 20 " + NAMES[i])
		await say("/imortal " + NAMES[i])
		await say("/convidar " + NAMES[i])
	await say("/hora dia")
	await say("/trazer todos")
	await create_timer(2.0).timeout
	print("GRUPO ", (director.get("party").get("mates") as Array).size() + 1)
	await measure("parados na praça", 6.0)
	await say("/criar troll 4 20")
	await say("/criar lobo 4 20")
	await measure("luta, primeiros golpes", 6.0)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[3].path_join("fps.png"))
	await measure("luta, seguindo", 8.0)
	print("EFEITOS vivos ", get_nodes_in_group("pixel_fx").size(), "  vida dos bichos ", get_nodes_in_group("enemies").map(func(e: Node) -> String: return "%d/%d" % [e.get("health"), e.get("max_health")]))
	if "partes" in args:      # desliga uma parte por vez para saber quanto cada uma pesa
		for part: String in ["Interface", "PostFx", "moradores", "bichos", "jogadores", "efeitos"]:
			var off: Array = []
			match part:
				"moradores":
					off = root.find_children("*", "AnimationPlayer", true, false).filter(func(a: Node) -> bool: return not _inside(a, ["players", "enemies"])).map(func(a: Node) -> Node: return a.get_parent())
				"bichos":
					off = get_nodes_in_group("enemies")
				"jogadores":
					off = get_nodes_in_group("players").map(func(p: Node) -> Node: return p.get("avatar"))
				"efeitos":
					off = get_nodes_in_group("game_vfx") + root.find_children("EffekseerVfxPool*", "", true, false) + root.find_children("*VfxPool*", "", true, false)
				_:
					off = [current_scene.get_node(part)]
			for node: Node in off:
				node.process_mode = Node.PROCESS_MODE_DISABLED
				if "visible" in node:
					node.set("visible", false)
			await create_timer(0.3).timeout
			await measure("sem %s (%d)" % [part, off.size()], 3.0)
			for node: Variant in off:
				if is_instance_valid(node):
					node.process_mode = Node.PROCESS_MODE_INHERIT
					if "visible" in node:
						node.set("visible", true)
		await measure("tudo ligado", 3.0)
	print("RESULT 0")
	net.call("leave_game", "")
	quit()


func _inside(node: Node, groups: Array) -> bool:
	while node != null:
		for group: String in groups:
			if node.is_in_group(group):
				return true
		node = node.get_parent()
	return false
