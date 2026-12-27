extends SceneTree
## Missão do mestre pela rede: anfitrião Guardião, cliente Arcanista. Dois processos:
##   ... --script res://tests/masteries_network_smoke.gd -- host 57971
##   ... --script res://tests/masteries_network_smoke.gd -- client 57971

const M = preload("res://scripts/game/masteries.gd")


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 25.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await create_timer(0.1).timeout
	return false


func check(value: bool, label: String) -> void:
	print("PASS " if value else "FAIL ", label)


func person(contact: String) -> Node3D:
	for node: Node in get_nodes_in_group("journal_contacts"):
		if node.get_meta("contact", "") == contact:
			return node
	return null


func run() -> void:
	create_timer(80).timeout.connect(func() -> void:
		print("FAIL tempo")
		quit(2))
	var args := OS.get_cmdline_user_args()
	var hosting := args[0] == "host"
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	var net: Variant = root.get_node("NetworkManager")
	if hosting:
		net.host_game(int(args[1]), "Anfitriao", {"class": "guardian"})
		check(await until(func() -> bool: return d.progress.size() == 2), "dois jogadores")
		var guest: int = d.progress.keys().filter(func(id: int) -> bool: return id != 1)[0]
		d.progress[guest]["xp"] = 90000
		d.stash["gold"] = 40
		d.set("_dirty", true)
		check(await until(func() -> bool: return M.stage(d, guest, "arc_fire") == 1), "cliente aceitou")
		check((d.progress[1]["mastery"]["quests"] as Dictionary).is_empty(), "o anfitrião não recebeu a missão do cliente")
		check(await until(func() -> bool: return M.goal_progress(d, guest, "arc_fire", 1)[0] == 1), "cliente pegou a encomenda")
		check(d.stash["gold"] == 0, "e pagou 40 de ouro")
		var body: Node3D = d.player_for_peer(guest)
		for i in 3:
			d.quests.on_kill("scorpion_fox", body.global_position)
		d.stash["molten_stinger"] = 2
		d.set("_dirty", true)
		check(await until(func() -> bool: return M.stage(d, guest, "arc_fire") == 3), "cliente entregou")
		check((d.progress[1]["mastery"]["quests"] as Dictionary).is_empty(), "a prova concluída é só do cliente")
		await create_timer(3.0).timeout
	else:
		await create_timer(2.0).timeout
		net.join_game("127.0.0.1", int(args[1]), "Aprendiz", {"class": "arcanist"})
		var me := [0]
		check(await until(func() -> bool:
			me[0] = root.multiplayer.get_unique_id()
			return me[0] > 1 and d.level_of(me[0]) >= 5 and d.player_for_peer(me[0]) != null), "entrou com nível")
		var hero: Node3D = d.player_for_peer(me[0])
		var master := person("master_arcanist")
		hero.global_position = master.global_position + Vector3(1.2, 0.1, 0)
		await create_timer(1.0).timeout
		check(M.marker(d, me[0], "master_arcanist") == "new" and M.marker(d, me[0], "master_guardian") == "", "o ! aparece só no mestre da classe")
		d.quests.rpc_id(1, "request_journal", "accept", "arc_fire", "master_arcanist")
		check(await until(func() -> bool: return d.quests.stage_of("arc_fire", d) == 1), "missão aparece ativa no cliente")
		var smith := person("blacksmith")
		hero.global_position = smith.global_position + Vector3(1.4, 0.1, 0)
		await create_timer(1.0).timeout
		check(M.parcels(d, me[0], "blacksmith").size() == 1, "Bruno tem a encomenda")
		d.quests.rpc_id(1, "request_journal", "fetch", "arc_fire", "blacksmith")
		check(await until(func() -> bool: return d.quests.stage_of("arc_fire", d) == 2), "cliente vê a missão pronta")
		hero.global_position = master.global_position + Vector3(1.2, 0.1, 0)
		await create_timer(1.0).timeout
		d.quests.rpc_id(1, "request_journal", "deliver", "arc_fire", "master_arcanist")
		check(await until(func() -> bool: return d.quests.stage_of("arc_fire", d) == 3), "cliente vê a prova concluída")
	quit()
