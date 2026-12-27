extends SceneTree
## Missão seguida: a mesma no quadro, nos mapas e no diário; troca por N; contratos com aceite.
##   godot --headless --path . --script res://tests/quest_tracking_smoke.gd
##   com janela e "-- <pasta>" também tira fotos.

const Data = preload("res://scripts/game/game_data.gd")
const Q = preload("res://scripts/game/quests.gd")
const Places = preload("res://scripts/game/quest_places.gd")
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
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + label + ".png")


func key(hud: Variant, code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	hud._input(e)


func _run() -> void:
	create_timer(75).timeout.connect(func() -> void: quit(2))
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	check(root.get_node("NetworkManager").host_game(47733, "Missoes", {"class": "guardian"}) == OK, "mundo aberto")
	await create_timer(0.8).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var q: Variant = d.quests
	var hud: Variant = current_scene.find_child("GameHud", true, false)
	var j: Variant = current_scene.find_child("QuestJournal", true, false)
	check(j.followed.get("id") == "main" and (j.followed.pos as Vector3).is_finite(), "começa seguindo a campanha: " + j.tracker)
	check(hud._objective_frame.visible and hud._current_objective.text == j.followed.step and hud._objective_distance.text == j.distance_text(j.followed) and hud._objective_distance.text != "", "quadro mostra passo e distância " + hud._objective_distance.text)
	await shot("1_campanha")
	# Contratos
	var board := get_first_node_in_group("quest_board_site") as Node3D
	p.global_position = board.global_position + Vector3(0, 0.1, 1.6)
	await create_timer(0.3).timeout
	for i in 9:
		q.on_kill("wolf")
	check(q.stage_of("wolf_hunt", d) == 0 and j.others.is_empty(), "abates antes de aceitar não contam nem ativam nada")
	q.claim("wolf_hunt", d, p.global_position)
	check(not q.done_day.has("wolf_hunt"), "não entrega sem aceitar")
	hud._board_menu.open_for(p)
	hud._board_menu.accept("wolf_hunt")
	hud._board_menu.accept("clear_goblin_camp")
	await create_timer(0.4).timeout
	await shot("2_mural")
	hud._board_menu.set_open(false)
	check(q.stage_of("wolf_hunt", d) == 1 and q.progress("wolf_hunt", d)[0] == 0 and j.followed.id == "wolf_hunt", "primeiro contrato aceito é seguido, contagem do zero")
	check(j.others.any(func(o: Dictionary) -> bool: return o.id == "clear_goblin_camp"), "o segundo entra nas ativas sem trocar")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(q.snapshot()))
	q.restore(saved)
	check(q.stage_of("wolf_hunt", d) == 1, "aceite volta do save")
	var total: int = q.total_kills()
	for i in 5:
		q.on_kill("wolf")
	check(q.stage_of("wolf_hunt", d) == 2, "cinco lobos depois do aceite")
	await create_timer(0.4).timeout
	check(j.followed.stage == 2 and (j.followed.pos as Vector3).distance_to(board.global_position) < 1.0, "pronta: aponta para o mural")
	# Todos os destinos existem
	for id: String in Q.CONTRACTS:
		if q.stage_of(id, d) == 0:
			q.accept_contract(id, d)
		var at: Vector3 = Places.of(d, 1, id, 1, self)
		print("      ", id, " -> ", at if at.is_finite() else "sem lugar certo", " | ", j._step(id))
	for id: String in Q.SIDE_QUESTS.keys() + ["captain", "mage0", "mage1", "mage2", "mage3"]:
		var give: Vector3 = Places.of(d, 1, id, 2, self)
		var go: Vector3 = Places.of(d, 1, id, 1, self)
		check(give.is_finite() and go.is_finite(), "%s tem quem entrega e para onde ir %s" % [id, go])
	for id: String in Q.CONTRACTS:
		if not id in ["wolf_hunt", "clear_goblin_camp"]:
			q.request_journal("abandon", id)
	check(q.accepted.size() == 2, "abandonar contrato")
	# Vizinhança: capitão e píer
	q.captain = 1
	q.side_quest_stage["harbor_pier"] = 1
	d.stash["plank"] = 2
	d.stash["iron"] = 3
	await create_timer(0.4).timeout
	check(j._active()[1] == "harbor_pier", "pronta para entregar vem logo depois da seguida")
	check(hud._journal_hint.text.contains("1 pronta"), "aviso embaixo do quadro: " + hud._journal_hint.text)
	await shot("3_varias")
	var t := Time.get_ticks_usec()
	for i in 20:
		j._update_followed()
	print("      atualizar custa ms ", (Time.get_ticks_usec() - t) / 20000.0, " (4x por segundo)")
	var seen := {}
	for i in j._active().size():
		key(hud, KEY_N)
		await create_timer(0.35).timeout
		seen[j.followed.id] = true
		check(hud._objective_mission.text == j.followed.title, "N troca para " + j.followed.id)
	check(seen.size() == j._active().size(), "N passa por todas as ativas")
	key(hud, KEY_L)
	await create_timer(0.3).timeout
	await shot("4_diario")
	j._pick("captain")
	check(d.progress[1].tracked_quest == "captain" and j._active()[0] == "captain", "clicar no diário passa a seguir")
	await create_timer(0.35).timeout
	await shot("5_diario_troca")
	j._switch(1)
	await shot("6_descobertas")
	j._switch(0)
	j._show_on_map("captain")
	check(hud._world_map.visible and not j.active, "ver no mapa")
	await shot("7_mapa")
	hud._world_map.close_map()
	# Peça do ferreiro
	hud._smith_menu._director = d
	hud._smith_menu.select("leather_legs") if Data.RECIPES.has("leather_legs") else null
	hud._smith_menu.toggle_track()
	await create_timer(0.35).timeout
	check(str(j.followed.id).begins_with("forge:"), "peça do ferreiro vira missão: " + j.tracker)
	await shot("8_ferreiro")
	d.gear[1].append("leather_legs")
	await create_timer(0.7).timeout
	check(j.followed.id == "main" and hud._smith_menu.tracked == "", "peça pronta sai e volta à campanha")
	# Entrega
	q.request_journal("track", "wolf_hunt")
	q.claim("wolf_hunt", d, p.global_position)
	await create_timer(0.35).timeout
	check(q.stage_of("wolf_hunt", d) == 3 and j.followed.id == "main", "entregue: volta para a campanha")
	check(q.total_kills() == total + 5, "entregar não apaga abates da campanha")
	d.day += 1
	check(q.stage_of("wolf_hunt", d) == 0, "no dia seguinte pede novo aceite")
	print("QUEST TRACKING ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
