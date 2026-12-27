extends SceneTree
## Fotos da escolha da pedra na conversa e da aba Pedras (precisa de janela).
##   godot --path . --script res://tests/stones_capture.gd -- <pasta de saída>

const M = preload("res://scripts/game/masteries.gd")

var out := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(200).timeout.connect(func() -> void: quit(2))
	out = OS.get_cmdline_user_args()[0]
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(57581, "Viajante", {"class": "guardian"})
	await create_timer(0.6).timeout
	var p: Variant = current_scene.get_node("Players/1")
	print("sala aberta ", Time.get_ticks_msec())
	var journal: Variant = current_scene.find_child("QuestJournal", true, false)
	d.progress[1]["xp"] = 3800
	d.stash["crystal"] = 2
	var id := "guard_stone"
	d.progress[1]["mastery"]["quests"][id] = {"stage": 1, "n": {"0": 10, "1": 1}}
	var npc: Node3D = get_nodes_in_group("class_masters").filter(func(n: Node) -> bool: return n.get("master") == "master_guardian")[0]
	p.global_position = npc.global_position - npc.global_basis.z * 1.6
	await create_timer(1.0).timeout
	p._open_menu(npc, npc.interaction_info(p))
	await create_timer(3.0).timeout
	if is_instance_valid(journal._typing):
		journal._typing.visible_ratio = 1.0
	await _shot("pedras_escolha")
	journal._detail.find_child("Pick_tormenta", true, false).pressed.emit()
	await create_timer(0.6).timeout
	journal.close()
	p.global_position = Vector3(-2.85, 0.3, -0.65) + Vector3(1.6, 0, 1.6)
	await create_timer(1.0).timeout
	var window: Variant = get_first_node_in_group("talent_window")
	window.open_for(p, d)
	window.show_page(3)
	await create_timer(0.4).timeout
	await _shot("pedras_uma")
	d.give_stone(1, "colosso")
	await create_timer(0.4).timeout
	await _shot("pedras_duas")
	quit()


func _shot(name: String) -> void:
	print("foto ", name)
	await process_frame
	RenderingServer.force_draw()     # janela coberta não desenha sozinha
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
