extends SceneTree
## Natação pela rede: o servidor soma os metros do convidado e devolve o nível. Dois processos:
##   ... --script res://tests/swim_network_smoke.gd -- host 57971
##   ... --script res://tests/swim_network_smoke.gd -- client 57971


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 60.0) -> bool:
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
	var hosting := args[0] == "host"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Anfitriao" if hosting else "Visita"
	hud.port_input.text = args[1]
	var players := current_scene.get_node("Players")
	if hosting:
		hud.start_host()
		check(await until(func() -> bool: return players.get_child_count() >= 2), "convidado entrou")
		var guest := 0
		for p: Node in players.get_children():
			if int(p.call("peer_id")) != 1:
				guest = int(p.call("peer_id"))
		await until(func() -> bool: return director.progress.has(guest))
		director.progress[guest]["swim"] = 140.0
		director.set("_dirty", true)
		check(await until(func() -> bool: return int(director.call("swim_level", guest)) == 2, 45.0), "servidor somou o nado do convidado (%.0f m)" % float(director.call("swim_meters", guest)))
		check(float(director.call("swim_meters", 1)) == 0.0, "quem nao nadou nao treina")
		await create_timer(4.0).timeout
	else:
		await create_timer(3.0).timeout
		hud.address_input.text = "127.0.0.1"
		hud.start_join()
		var mine := func() -> Node: return players.get_node_or_null(str(root.multiplayer.get_unique_id()))
		check(await until(func() -> bool: return root.multiplayer.get_unique_id() != 1 and mine.call() != null), "entrou")
		var me: Variant = mine.call()
		check(await until(func() -> bool: return float(director.call("swim_meters", me.peer_id())) >= 140.0), "metros chegam na tela do convidado")
		var focus := root.gui_get_focus_owner()
		if focus != null:
			focus.release_focus()
		me.global_position = Vector3(20, -0.7, 460)
		me.velocity = Vector3.ZERO
		var done := await until(func() -> bool:
			Input.action_press("move_left")
			return me.swim_level == 2, 30.0)
		check(done and is_equal_approx(me.max_breath, 35.0), "convidado subiu para o nivel 2 (folego %.0f)" % me.max_breath)
	print("SWIM NET FIM")
	quit()
