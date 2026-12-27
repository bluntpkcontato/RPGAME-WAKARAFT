extends SceneTree
## Um convidado aceita a missão, examina a carga e lê uma placa; o anfitrião guarda. Dois processos:
##   ... --script res://tests/far_quests_network_smoke.gd -- host 57983   (e "client 57983")

func until(test: Callable, seconds := 20.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await create_timer(0.1).timeout
	return false


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)


func _initialize() -> void:
	create_timer(80).timeout.connect(func() -> void: quit(2))
	var args := OS.get_cmdline_user_args()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	var net := root.get_node("NetworkManager")
	if args[0] == "host":
		net.host_game(int(args[1]), "Anfitriao", {"class": "guardian"})
		check(await until(func() -> bool: return d.progress.size() == 2, 45.0), "cliente entrou")
		check(await until(func() -> bool: return d.quests.stage_of("mill_grain", d) == 1, 30.0), "aceite do convidado")
		check(await until(func() -> bool: return d.quests.far_found.has("mill_grain:1")), "achado do convidado")
		check(await until(func() -> bool: return d.quests.far_found.has("lore:mill_sign")), "placa lida pelo convidado")
		check(not current_scene.find_child("QuestJournal", true, false).active, "o anfitrião não ganha a caixa de leitura")
		await create_timer(3.0).timeout
	else:
		await create_timer(3.0).timeout
		net.join_game("127.0.0.1", int(args[1]), "Visita", {"class": "arcanist"})
		var me := [0]
		check(await until(func() -> bool:
			me[0] = root.multiplayer.get_unique_id()
			return d.is_running() and d.player_for_peer(me[0]) != null, 40.0), "entrou")
		var p: Variant = d.player_for_peer(me[0])
		var j: Variant = current_scene.find_child("QuestJournal", true, false)
		var npc := current_scene.find_child("Npc_mill_grain", true, false) as Node3D
		for i in 60:
			p.global_position = npc.global_position + Vector3(1.2, 0.1, 1.2)
			d.quests.rpc_id(1, "request_journal", "accept", "mill_grain", "mill_grain")
			await create_timer(0.25).timeout
			if d.quests.stage_of("mill_grain", d) == 1:
				break
		check(d.quests.stage_of("mill_grain", d) == 1, "missão aceita aparece no convidado")
		for pair: Array in [["Find_mill_grain_1", "mill_grain:1"], ["Lore_mill_sign", "lore:mill_sign"]]:
			var spot := current_scene.find_child(pair[0], true, false) as Node3D
			for i in 60:
				p.global_position = spot.global_position + Vector3(1.1, 0.1, 1.1)
				spot.rpc_id(1, "request_search")
				await create_timer(0.25).timeout
				if d.quests.far_found.has(pair[1]):
					break
			check(d.quests.far_found.has(pair[1]), pair[1] + " volta para o convidado")
		check(await until(func() -> bool: return j.active, 3.0), "texto abre só para quem leu")
	print("FIM ", args[0])
	quit()
