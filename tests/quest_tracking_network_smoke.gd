extends SceneTree
## Missão seguida vista pelo cliente. Dois processos:
##   ... --script res://tests/quest_tracking_network_smoke.gd -- host 57973   (e "client 57973")


func _initialize() -> void:
	run.call_deferred()


func until(test: Callable, seconds := 20.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if test.call():
			return true
		await create_timer(0.1).timeout
	return false


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)


func run() -> void:
	create_timer(55).timeout.connect(func() -> void: quit(2))
	var args := OS.get_cmdline_user_args()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	var net := root.get_node("NetworkManager")
	var j: Variant = current_scene.find_child("QuestJournal", true, false)
	var board := get_first_node_in_group("quest_board_site") as Node3D
	if args[0] == "host":
		net.host_game(int(args[1]), "Anfitriao", {"class": "guardian"})
		check(await until(func() -> bool: return d.progress.size() == 2, 35.0), "cliente entrou")
		var peer: int = d.progress.keys().filter(func(k: int) -> bool: return k != 1)[0]
		check(await until(func() -> bool: return d.player_for_peer(peer) != null), "herói do cliente")
		d.player_for_peer(peer).global_position = board.global_position + Vector3(0, 0.1, 1.6)
		check(await until(func() -> bool: return d.quests.accepted.has("wolf_hunt")), "contrato do cliente chega ao anfitrião")
		check(d.progress[1].get("tracked_quest", "") == "", "o anfitrião continua na campanha dele")
		for i in 5:
			d.quests.on_kill("wolf")
		await until(func() -> bool: return str(d.progress[peer].get("forge_goal", "")) == "leather_legs")
		await create_timer(3.0).timeout
	else:
		await create_timer(3.0).timeout
		net.join_game("127.0.0.1", int(args[1]), "Visita", {"class": "arcanist"})
		check(await until(func() -> bool: return j.followed.get("id", "") == "main", 30.0), "cliente começa na campanha")
		var me := root.multiplayer.get_unique_id()
		await until(func() -> bool: return d.player_for_peer(me) != null)
		var p: Variant = d.player_for_peer(me)
		for i in 40:   # insiste até o anfitrião ver o herói junto do mural
			p.global_position = board.global_position + Vector3(0, 0.1, 1.6)
			d.quests.rpc_id(1, "request_journal", "accept", "wolf_hunt", "board")
			await create_timer(0.25).timeout
			if j.followed.get("id", "") == "wolf_hunt":
				break
		check(j.followed.get("id", "") == "wolf_hunt", "cliente segue o contrato aceito")
		check(await until(func() -> bool: return j.followed.get("stage", 0) == 2), "fica pronto para o cliente: " + j.tracker)
		var hud: Variant = current_scene.find_child("GameHud", true, false)
		hud._smith_menu._director = d
		hud._smith_menu.tracked = "leather_legs"
		check(await until(func() -> bool: return j.followed.get("id", "") == "forge:leather_legs"), "peça do ferreiro pelo cliente")
	print("FIM ", args[0])
	quit()
