extends SceneTree
## A última missão da Terra é do Rei Aldemar: só a partir do nível 10, pela conversa de verdade
## (diário + request_journal), no trono e no pátio, até a entrega.
##   godot --headless --path . --script res://tests/king_quest_smoke.gd
##   com janela e "-- <pasta>" também tira fotos.

const Talents = preload("res://scripts/game/talents.gd")
const Campaign = preload("res://scripts/game/campaign.gd")
const Places = preload("res://scripts/game/quest_places.gd")
const GameData = preload("res://scripts/game/game_data.gd")
var fails := 0
var out := ""


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	fails += int(not ok)


func shot(label: String) -> void:
	if out.is_empty():
		return
	await create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + label + ".png")


func xp_for(level: int) -> int:
	var xp := 0
	while Talents.level_for(xp) < level:
		xp += 5
	return xp


func _run() -> void:
	create_timer(100).timeout.connect(func() -> void: quit(2))
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
		root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	check(root.get_node("NetworkManager").host_game(47767, "Haldor", {"class": "guardian"}) == OK, "mundo aberto")
	await create_timer(1.0).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var q: Variant = d.quests
	var j: Variant = current_scene.find_child("QuestJournal", true, false)
	var castle: Node3D
	while castle == null or castle.get("_walking_king") == null:
		await create_timer(0.2).timeout
		castle = get_first_node_in_group("castle")
	var seated: Node3D = castle.get("_seated_king")
	var walking: Node3D = castle.get("_walking_king")
	var events: Array = []
	d.event_raised.connect(func(_kind: String, text: String) -> void: events.append(text))

	# Campanha na missão final, herói no nível 9.
	d.campaign.set("step", Campaign.MISSIONS["earth"].size() - 1)
	d.progress[1]["xp"] = xp_for(10) - 5
	await create_timer(0.6).timeout
	check(d.level_of(1) == 9 and d.campaign.current_mission().id == "red_dragon", "nível 9 na última missão")
	var goal: Dictionary = d.evaluate_objectives()[0]
	check(goal.progress == "nível 9/10" and not goal.done, "quadro mostra o nível que falta: %s" % goal.progress)
	var king: Node3D = walking if walking.visible else seated
	check(Places.of(d, 1, "main", 1, self).distance_to(king.global_position) < 1.5, "a marca do mapa leva ao rei que está à vista")
	check(not (castle.get("_king_marks")[0] as Label3D).visible and not (castle.get("_king_marks")[1] as Label3D).visible, "sem sinal na cabeça antes do nível 10")
	p.global_position = king.global_position + king.global_basis * Vector3(0, 0.2, 2.0 if king == seated else -2.0)
	await create_timer(0.3).timeout
	var info: Dictionary = king.call("interaction_info", p)
	check(info.get("kind") == "resident", "dá para falar com o rei (%s)" % info.get("text", ""))
	j.talk(p, king, info)
	await shot("1_nivel9")
	q.request_journal("accept", "king_dragon", "king")
	check(q.stage_of("king_dragon", d) == 0, "nível 9 não consegue aceitar")
	j.close()

	# Sobe para o 10: o rei manda chamar uma vez.
	events.clear()
	d.grant_xp(10)
	await create_timer(0.8).timeout
	check(d.level_of(1) == 10 and not events.any(func(t: String) -> bool: return t.contains("Rei Aldemar")), "o aviso do nível aparece sozinho primeiro")
	await create_timer(6.5).timeout
	check(events.filter(func(t: String) -> bool: return t.contains("Rei Aldemar mandou chamar")).size() == 1, "o rei manda chamar no nível 10")
	await create_timer(1.2).timeout
	check(events.filter(func(t: String) -> bool: return t.contains("Rei Aldemar mandou chamar")).size() == 1, "e chama uma vez só")
	check((castle.get("_king_marks")[0] as Label3D).visible, "sinal de missão nova na cabeça do rei")
	p.global_position = king.global_position + king.global_basis * Vector3(0, 0.2, 2.0 if king == seated else -2.0)
	await shot("2_sinal")
	j.talk(p, king, king.call("interaction_info", p))
	check(j._selected == "king_dragon", "a conversa abre direto na missão")
	await shot("3_oferta")
	j._request("accept", "king_dragon")
	await create_timer(0.6).timeout
	check(q.stage_of("king_dragon", d) == 1 and d.progress[1].tracked_quest == "king_dragon", "missão aceita e seguida")
	j.close()
	await create_timer(0.5).timeout
	var lair := Vector3.INF
	for spot: Dictionary in GameData.WILD_ENCOUNTERS:
		if spot["kind"] == "red_dragon":
			lair = spot["pos"]
	check((j.followed.pos as Vector3).distance_to(lair) < 1.0 and str(j.followed.step).contains("Dragão Vermelho"), "quadro e mapa apontam para o covil: %s" % j.followed.step)
	await shot("4_seguindo")
	var saved: Dictionary = q.snapshot().duplicate(true)
	q.restore(saved)
	check(q.stage_of("king_dragon", d) == 1 and q.discovered.has("king_summons"), "salvar e reabrir guarda a missão")

	# Dragão cai, volta ao trono (noite) e entrega.
	q.on_kill("red_dragon")
	await create_timer(0.4).timeout
	check(q.stage_of("king_dragon", d) == 2 and d.is_north_pass_open(), "dragão vencido: pronta para entregar, passagem aberta")
	check(d.campaign.current_mission().get("id") == "red_dragon", "campanha espera a conversa com o rei")
	d.set("phase", "night")
	await create_timer(0.5).timeout
	check(seated.visible and not walking.visible, "de noite o rei está no trono")
	check(Places.of(d, 1, "king_dragon", 2, self).distance_to(seated.global_position) < 0.5, "a entrega aponta para o trono")
	check(walking.call("interaction_info", p).is_empty(), "o rei escondido não responde")
	p.global_position = seated.global_position + seated.global_basis * Vector3(0, 0.2, 2.4)
	await create_timer(0.5).timeout
	check(p.global_position.distance_to(seated.global_position) <= 3.2, "cabe perto do trono (%.1f m)" % p.global_position.distance_to(seated.global_position))
	j.talk(p, seated, seated.call("interaction_info", p))
	await shot("5_entrega")
	var gold := int(d.stash.get("gold", 0))
	var xp: int = d.xp_of(1)
	j._request("deliver", "king_dragon")
	await create_timer(0.8).timeout
	check(q.stage_of("king_dragon", d) == 3, "missão entregue")
	check(int(d.stash.get("gold", 0)) == gold + 350 and d.xp_of(1) == xp + 250 + 550, "ouro e XP do rei e da campanha (+%d, +%d)" % [int(d.stash.get("gold", 0)) - gold, d.xp_of(1) - xp])
	check(d.campaign.current_mission().get("id") == "snow_fire" and d.campaign.has_flag("north_pass_open"), "capítulo da Terra encerrado")
	j.close()
	await create_timer(0.5).timeout
	check(not (castle.get("_king_marks")[0] as Label3D).visible, "sem sinal depois de concluída")
	await shot("6_fim")
	print("KING QUEST ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(int(fails > 0))
