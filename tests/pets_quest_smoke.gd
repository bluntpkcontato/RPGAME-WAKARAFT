extends SceneTree
## Missão da primeira montaria: aceitar com o Tico, pegadas, Lumira mansa, isca, entrega e rumores dos bichos.
##   godot --headless --path . --script res://tests/pets_quest_smoke.gd
## Com janela e "-- <pasta>" também tira fotos.

const Places = preload("res://scripts/game/quest_places.gd")
const Rumors = preload("res://scripts/game/rumors.gd")
var fails := 0
var folder := ""


func _initialize() -> void:
	run.call_deferred()
	create_timer(240.0).timeout.connect(func() -> void: quit(2))


func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	fails += int(not ok)


func frames(n: int) -> void:
	for i in n:
		for enemy: Node in get_nodes_in_group("enemies"):
			enemy.free()
		await physics_frame


func photo(title: String) -> void:
	if folder.is_empty():
		return
	await frames(50)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [folder, title])


func run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		folder = OS.get_cmdline_user_args()[0]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = str(7400 + OS.get_process_id() % 300)
	hud.start_host()
	await frames(20)
	var hero: Variant = get_first_node_in_group("players")
	var pets: Variant = d.pets
	var q: Variant = d.quests
	var j: Variant = get_first_node_in_group("journal")
	pets._look = 1.0e9
	pets._sync_wild.rpc({})
	check(pets.quest_step() == -1 and q.stage_of("first_mount", d) == 0, "missão disponível e parada")

	var tico: Node3D
	for node: Node3D in get_nodes_in_group("journal_contacts"):
		if node.get_meta("contact", "") == "merchant" and str(node.get("display_name")).begins_with("Tico"):
			tico = node
	check(tico != null and tico._has_first_mount(), "Tico chama com o sinal dourado")
	hero.global_position = tico.global_position + Vector3(0, 0.1, 1.6)
	await frames(20)
	j.talk(hero, tico, {"kind": "merchant"})
	await frames(5)
	j._select("first_mount")
	check(not "Volte" in pets.quest_goal(), "antes de aceitar o objetivo explica a missão")
	await photo("1_tico")
	j._request("accept", "first_mount")
	await frames(5)
	check(pets.quest_step() == 0 and d.progress[1].get("tracked_quest", "") == "first_mount", "aceita e já segue")
	j.close()

	for i in 2:
		var track: Variant = pets.get_node("Track%d" % i)
		var goal: Vector3 = Places.of(d, 1, "first_mount", 1, self)
		check(goal.distance_to(track.global_position) < 1.0, "o mapa aponta a pegada %d" % (i + 1))
		var at: Vector3 = track.global_position
		check(is_nan(WorldTerrain.water_surface_at(at)) or WorldTerrain.water_surface_at(at) < at.y, "pegada %d em chão seco %s" % [i + 1, at])
		hero.global_position = at + Vector3(0.9, 0.2, 0.9)
		await frames(20)
		check(hero.global_position.distance_to(at) < 3.0 and track.visible, "dá para chegar nela")
		check(hero.get("_interact_target") == track, "e o E oferece examinar (%s)" % hero.get("interaction"))
		await photo("2_pegada%d" % (i + 1))
		track.request_use()
		await frames(5)
	check(pets.quest_step() == 2 and pets.wild.get("quest", false) and pets.wild.get("id") == "lumira", "a Lumira aparece no bosque")
	var goal: Vector3 = Places.of(d, 1, "first_mount", 1, self)
	check(goal.distance_to(pets.wild.pos) < 1.0, "e o mapa aponta para ela")

	pets.scare(pets.wild.pos + Vector3(3, 0, 0))
	await frames(130)
	check(pets.wild.is_empty(), "assustada, ela foge")
	await frames(400)
	check(not pets.wild.is_empty(), "e volta sozinha")
	hero.global_position = pets.wild.pos + Vector3(1.5, 0.2, 0.9)
	d.stash["fruit"] = 0
	await frames(20)
	check(hero.get("_interact_target") == pets._creature, "chegou nela")
	check(not pets._creature.interaction_info(hero).ok, "sem fruta: %s" % pets._creature.interaction_info(hero).text)
	print("      ", pets.quest_goal())
	pets.tame(1)
	check(pets.owned(1).is_empty(), "e não doma")
	d.stash["fruit"] = 3
	await photo("3_lumira")
	pets._creature.request_use()
	await frames(5)
	check(pets.active(1) == "lumira" and int(d.stash["fruit"]) == 0 and q.stage_of("first_mount", d) == 2, "com 3 frutas ela vem junto")
	await frames(200)
	check(pets.wild.is_empty(), "e não sobra outra no bosque")
	check(Places.of(d, 1, "first_mount", 2, self).distance_to(tico.global_position) < 6.0, "o mapa manda voltar ao Tico")

	hero.global_position = tico.global_position + Vector3(0, 0.1, 1.6)
	await frames(20)
	var gold := int(d.stash.get("gold", 0))
	j.talk(hero, tico, {"kind": "merchant"})
	await frames(5)
	j._request("deliver", "first_mount")
	await frames(5)
	check(q.stage_of("first_mount", d) == 3 and int(d.stash["gold"]) == gold + 60, "entrega e recebe")
	check(not tico._has_first_mount(), "o sinal do Tico apaga")

	var told := func() -> Array:
		return Rumors.eligible(d, 1, "merchant").filter(func(r: Dictionary) -> bool: return not r.pet.is_empty()).map(func(r: Dictionary) -> String: return r.pet)
	check(told.call().size() == 7 and not "lumira" in told.call(), "rumor só dos sete que faltam")
	j._heard = []
	for i in 80:
		j._hear_rumor()
		await frames(1)
		if not str(j._rumor.pet).is_empty():
			break
	check(str(j._rumor.pet) in pets.clues(1), "rumor ouvido fica anotado: %s" % j._rumor.pet)
	await photo("4_rumor")
	j.close()

	# a mochila conta só o que já se sabe
	var bag: Variant = current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("_clue_text")).front()
	print("      ", bag._clue_text(pets.LIST["voltzir"], pets).replace("\n", " | "))
	check("à noite" in bag._clue_text(pets.LIST["voltzir"], pets) and "0/1" in bag._clue_text(pets.LIST["voltzir"], pets), "a mochila mostra hora, lugar e isca")

	# salvar e voltar
	var kept: Dictionary = q.snapshot()
	q.restore(kept)
	check(q.stage_of("first_mount", d) == 3 and q.far_found.has("first_mount:1"), "a missão fica salva")
	print("PETS QUEST SMOKE ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(mini(fails, 1))
