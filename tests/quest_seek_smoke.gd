extends SceneTree
## Missão de procurar: longe só há a pista escrita; de perto aparecem a marca e o "?".
## Gente, monstros e entrega continuam marcados de qualquer distância.
##   godot --headless --path . --script res://tests/quest_seek_smoke.gd
##   com janela e "-- <pasta>" também tira fotos.
var fails := 0
var out := ""
var d: Variant
var q: Variant
var j: Variant
var p: Variant


func check(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	fails += int(not ok)


func stand(at: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	await create_timer(0.55).timeout


func shot(label: String) -> void:
	if out.is_empty():
		return
	await create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + label + ".png")


## Longe: sem posição e "procure". Perto (8 m): posição certa e "?" aceso.
func seek(id: String, node: Node3D, mark: Label3D, label: String) -> void:
	var goal := node.global_position
	d.progress[1]["tracked_quest"] = id
	await stand(goal + Vector3(20, 3, 0))
	check(j.followed.id == id and not (j.followed.pos as Vector3).is_finite() and j.distance_text(j.followed) == "procure", label + ": a 20 m só a pista: " + str(j.followed.step).replace("\n", " | "))
	check(not mark.is_visible_in_tree(), label + ": sem ? de longe")
	await stand(goal + Vector3(8, 1, 0))
	check((j.followed.pos as Vector3).distance_to(goal) < 1.5, label + ": a 8 m a marca aparece")
	check(mark.is_visible_in_tree(), label + ": e o ? também")


func _initialize() -> void:
	create_timer(75).timeout.connect(func() -> void: quit(2))
	if not OS.get_cmdline_user_args().is_empty():
		out = OS.get_cmdline_user_args()[0]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	d = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	check(root.get_node("NetworkManager").host_game(47700 + OS.get_process_id() % 200, "Pistas", {"class": "guardian"}) == OK, "mundo aberto")
	await create_timer(0.8).timeout
	p = current_scene.get_node("Players/1")
	p.health = 99999.0
	q = d.quests
	j = current_scene.find_child("QuestJournal", true, false)
	for id: String in ["ridge_scout", "caravan_goods", "mill_grain", "tower_diary", "first_mount", "stripes", "harbor_pier"]:
		q.side_quest_stage[id] = 1
		q.discovered[id] = true
	q.discovered["echo"] = true
	for node: Node in get_nodes_in_group("interactable"):
		if node is Node3D and "clue_step" in node and (node.clue_step == 0 or node.quest_id != "echo"):
			await seek(node.quest_id, node, node._label, node.quest_id)
	for find: Node3D in get_nodes_in_group("far_finds"):
		if str(find.name) in ["Find_mill_grain_2", "Find_tower_diary_0"]:
			await seek(find.quest_id, find, find._mark, find.name)
			if str(find.name) == "Find_mill_grain_2":
				check("caixote" in j.followed.step, "a pista na tela é a do que está perto")
	var track: Variant = d.pets.get_node("Track0")
	await seek("first_mount", track, track._mark, "pegadas")
	# Material de catar
	d.stash["plank"] = 2
	d.stash["iron"] = 0
	d.progress[1]["tracked_quest"] = "harbor_pier"
	await stand(Vector3(-105, 1, 4))
	check(j.followed.seek and "Caverna do Ferro" in j.followed.step, "ferro longe: " + str(j.followed.step).replace("\n", " | "))
	# Continuam marcados
	d.progress[1]["tracked_quest"] = "stripes"
	await stand(Vector3(-105, 1, 4))
	check((j.followed.pos as Vector3).is_finite() and not j.followed.seek, "caça ao tigre segue marcada: " + j.distance_text(j.followed))
	q.side_quest_stage["ridge_scout"] = 2
	d.progress[1]["tracked_quest"] = "ridge_scout"
	await stand(Vector3(-105, 1, 4))
	check((j.followed.pos as Vector3).is_finite(), "entrega segue marcada: " + j.distance_text(j.followed))
	if not out.is_empty():
		d.progress[1]["tracked_quest"] = "mill_grain"
		var crate: Vector3 = Vector3(-168, WorldTerrain.height_at(-168, 188), 188)
		await stand(crate + Vector3(20, 2, 8))
		for enemy: Node in d.get_enemies():
			enemy.queue_free()
		await shot("1_longe")
		await stand(crate + Vector3(4, 1, 4))
		await shot("2_perto")
		j.open_journal(p) if j.has_method("open_journal") else current_scene.find_child("GameHud", true, false)._input(_key(KEY_L))
		await create_timer(0.4).timeout
		j._select("mill_grain")
		await shot("3_diario")
	print("QUEST SEEK ", "PASS" if fails == 0 else "FAIL %d" % fails)
	quit(0 if fails == 0 else 1)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e
