extends SceneTree
## Moradores, missões e achados dos lugares novos: o herói chega em cada um, o aviso
## aparece, a missão anda, o save guarda e a entrega paga uma vez.
## godot --headless --path . --script res://tests/far_quests_smoke.gd

const FarQuests = preload("res://scripts/game/far_quests.gd")
const Places = preload("res://scripts/game/quest_places.gd")
var _failed := 0
var player: CharacterBody3D
var director: Node
var journal: Node


func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	_failed += 0 if ok else 1


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


## Anda em linha reta, de 5 m até perto do alvo, em oito direções. Devolve o melhor ponto de parada.
func _approach(goal: Vector3, name: String, reach := 5.0) -> Vector3:
	var best := Vector3.INF
	var open := 0
	for k in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
		var from := goal + dir * reach
		var floor_y := WorldTerrain.height_at(from.x, from.z)
		var high := goal.y - WorldTerrain.height_at(goal.x, goal.z) > 0.5
		player.global_position = Vector3(from.x, (goal.y if high else floor_y) + 0.3, from.z)
		player.velocity = Vector3.ZERO
		if player.test_move(player.global_transform, Vector3.ZERO):
			continue
		for i in 90:
			var flat := goal - player.global_position
			flat.y = 0.0
			if flat.length() < 1.5:
				break
			player.velocity = flat.normalized() * 6.0 + Vector3.DOWN * 4.0
			player.move_and_slide()
		var off := goal - player.global_position
		if Vector2(off.x, off.z).length() < 1.7 and absf(off.y) < 1.2:
			open += 1
			if not best.is_finite():
				best = player.global_position
	if open < 2 and reach > 3.0:   # ilhota e ponta de cais: não há 5 m de chão em volta
		return await _approach(goal, name, 1.8)
	_check(open >= 2, "%s: dá para chegar por %d de 8 lados" % [name, open])
	return best


func _use(node: Node3D, name: String) -> bool:
	var stand: Vector3 = await _approach(node.global_position, name)
	if not stand.is_finite():
		return false
	player.global_position = stand
	player.velocity = Vector3.ZERO
	await _wait(12)
	var target: Variant = player.get("_interact_target")
	var hit: bool = target == node
	if not hit:
		print("      alvo=", target, " aviso=", player.get("interaction"))
	return hit


func _talk(id: String, action: String) -> void:
	director.get("quests").call("request_journal", action, id, id)
	await _wait(3)


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("achados-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Teste"
	hud.port_input.text = str(58600 + OS.get_process_id() % 400)
	hud.start_host()
	await _wait(10)
	player = current_scene.get_node("Players/1") as CharacterBody3D
	player.set("health", 99999.0)
	journal = get_first_node_in_group("journal")
	var q: Node = director.get("quests")
	var finds := {}
	for node: Node3D in get_nodes_in_group("far_finds"):
		finds[str(node.name)] = node
	for id: String in FarQuests.QUESTS:
		if not FarQuests.PEOPLE.has(id):      # as de Azhar estão em desert_story_smoke.gd
			continue
		var quest: Dictionary = FarQuests.QUESTS[id]
		var total: int = quest["finds"].size()
		print("--- ", id)
		var npc: Node3D
		for node: Node3D in get_nodes_in_group("field_quest_npcs"):
			if node.get("quest_id") == id:
				npc = node
		_check(npc != null, id + " tem morador")
		_check(await _use(npc, "morador " + id), id + ": aviso de conversa")
		var here := player.global_position
		await _talk(id, "accept")
		_check(int(q.get("side_quest_stage").get(id, 0)) == 1, id + " aceita")
		q.call("side_quest_talk", id, director, here)
		_check(int(q.get("side_quest_stage").get(id, 0)) == 1, id + " não fecha antes da hora")
		for i in total:
			var find: Node3D = finds["Find_%s_%d" % [id, i]]
			if quest.get("ordered", false):
				_check(Places.of(director, 1, id, 1, self).distance_to(find.global_position) < 0.6, "%s: marcador no passo %d" % [id, i + 1])
				if i + 1 < total:
					var later: Node3D = finds["Find_%s_%d" % [id, i + 1]]
					_check(later.call("interaction_info", player).is_empty(), "%s: passo %d espera a vez" % [id, i + 2])
			var title := str(find.get("display_name")).get_slice(" / ", 0)
			_check(await _use(find, title), title + ": aviso de examinar")
			find.rpc_id(1, "request_search")
			await _wait(3)
			_check(q.call("far_count", id) == i + 1, "%s encontrado (%s)" % [title, journal.call("_entry", id).goal])
			if (quest["finds"][i] as Dictionary).has("read"):
				_check(bool(journal.get("active")), title + ": abre para ler")
				journal.call("close")
			if i == 0 and total > 1:
				# Salva no meio, recarrega e continua de onde parou.
				var saved: Dictionary = JSON.parse_string(JSON.stringify(q.call("snapshot")))
				q.call("restore", saved)
				_check(q.call("far_count", id) == 1 and q.call("stage_of", id, director) == 1, id + ": save guarda o meio")
		_check(q.call("stage_of", id, director) == 2, id + " pronta para entregar")
		player.global_position = here
		player.velocity = Vector3.ZERO
		await _wait(6)
		var xp := int(director.call("xp_of", 1))
		await _talk(id, "deliver")
		_check(q.call("stage_of", id, director) == 3 and int(director.call("xp_of", 1)) > xp, id + " entregue e paga")
		xp = int(director.call("xp_of", 1))
		await _talk(id, "deliver")
		_check(int(director.call("xp_of", 1)) == xp, id + " paga uma vez só")
	print("--- textos")
	for id: String in FarQuests.LORE:
		var text: Node3D = finds["Lore_" + id]
		_check(await _use(text, id), id + ": aviso de ler")
		var xp := int(director.call("xp_of", 1))
		text.rpc_id(1, "request_search")
		await _wait(3)
		_check(bool(journal.get("active")) and int(director.call("xp_of", 1)) > xp, id + ": abre e vale experiência")
		journal.call("close")
		xp = int(director.call("xp_of", 1))
		text.rpc_id(1, "request_search")
		await _wait(3)
		_check(bool(journal.get("active")) and int(director.call("xp_of", 1)) == xp, id + ": relê sem pagar de novo")
		journal.call("close")
	print("--- antes de aceitar, abandonar e mundo novo")
	q.call("restore", {})
	var sack: Node3D = finds["Find_mill_grain_0"]
	_check(await _use(sack, "saco sem missão"), "saco sem missão: aviso")
	sack.rpc_id(1, "request_search")
	await _wait(3)
	_check(q.call("far_count", "mill_grain") == 0 and q.get("discovered").has("mill_grain"), "sem missão, só aponta o dono")
	journal.call("close")
	q.get("side_quest_stage")["mill_grain"] = 1
	sack.rpc_id(1, "request_search")
	await _wait(3)
	q.call("request_journal", "abandon", "mill_grain")
	_check(q.call("far_count", "mill_grain") == 0 and q.call("stage_of", "mill_grain", director) == 0, "abandonar limpa os achados")
	print("RESULT failed=", _failed)
	quit(1 if _failed else 0)
