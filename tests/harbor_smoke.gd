## Conversa com os moradores do porto, missão e pescaria completa. Rodar com janela.
extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if n.begins_with("p"):      # recorte em volta do herói
		var cam := root.get_camera_3d()
		var c := cam.unproject_position(current_scene.get_node("Players/1").global_position + Vector3(0.8, 0.9, 0))
		var k := img.get_width() / root.get_visible_rect().size.x
		img = img.get_region(Rect2i(int(clampf(c.x * k - 320, 0, img.get_width() - 640)), int(clampf(c.y * k - 230, 0, img.get_height() - 460)), 640, 460))
	img.save_png((OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://harbor_") + n + ".png")
func run() -> void:
	create_timer(110).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.autosave = false; d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47519 + OS.get_cmdline_user_args().size(), "Porto", {"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await create_timer(1.0).timeout
	var p: Variant = current_scene.get_node("Players/1")
	var journal: Variant = current_scene.find_child("QuestJournal", true, false)
	var n := 0
	for who: String in [] if "peixe" in OS.get_cmdline_user_args() else ["HarborMaster", "HarborFisher", "Nando", "Tonho", "SeuBeto", "DonaCida", "HarborGuard", "Npc_blacksmith"]:
		var npc: Variant = current_scene.find_child(who, true, false)
		if npc == null:
			print("FAIL sem ", who); continue
		p.global_position = npc.global_position + Vector3(0.2, 0.1, 1.7 if who != "Nando" and who != "SeuBeto" else -1.7)
		p.velocity = Vector3.ZERO
		await create_timer(2.2 if n == 0 else 0.9).timeout
		if n == 0: await shot("jogo")
		print("npc ", who, " ", npc.global_position, " jogador ", p.global_position)
		var info: Dictionary = npc.interaction_info(p)
		p._open_menu(npc, info)
		print("PASS " if journal.active else "FAIL ", "conversa ", who)
		await create_timer(2.6).timeout
		await shot(str(n))
		if n == 0:
			var ev := InputEventKey.new(); ev.physical_keycode = KEY_E; ev.pressed = true
			for k in 2:
				journal._input(ev); await create_timer(0.4).timeout
			print("PASS " if d.quests.side_quest_stage.get("harbor_pier") == 1 else "FAIL ", "E aceita")
			d.stash["plank"] = 6; d.stash["iron"] = 3
			await create_timer(0.6).timeout
			journal._select("harbor_pier")
			await shot("0b")
			journal._input(ev); await create_timer(0.5).timeout; journal._input(ev)
			await create_timer(0.8).timeout
			print("PASS " if d.quests.side_quest_stage.get("harbor_pier", 0) >= 2 else "FAIL ", "entrega ", d.quests.side_quest_stage, d.stash)
			await create_timer(1.5).timeout
			await shot("0c")
		journal.close()
		n += 1
	journal.close()
	# Pescaria completa no píer.
	var spot: Variant = current_scene.find_child("HarborFishing", true, false)
	print("PASS " if not d.has_gear(1, "fishing_rod") else "FAIL ", "começa sem vara")
	d.grant_gear_all(["fishing_rod"])
	p.global_position = spot.global_position + Vector3(-0.9, 0.1, 0); p.velocity = Vector3.ZERO
	await create_timer(1.5).timeout
	print("PASS " if spot.interaction_info(p).get("ok", false) else "FAIL ", "ponto de pesca")
	var before: int = d.stash.get("raw_fish", 0)
	spot.start_fishing(p)
	await create_timer(0.55).timeout; await shot("p1")
	await create_timer(0.35).timeout; await shot("p2")
	await create_timer(1.2).timeout; await shot("p3")
	spot._timer = 0.0
	await create_timer(0.3).timeout; await shot("p4")
	spot._start_fight()
	var t := 0.0
	while spot.state == "fight" and t < 25.0:
		if spot._strain < 0.45: Input.action_press("interact")
		elif spot._strain > 0.75: Input.action_release("interact")
		await process_frame
		t += root.get_process_delta_time()
		if t > 1.0 and n < 90: n = 90; await shot("p5")
	Input.action_release("interact")
	await create_timer(0.3).timeout; await shot("p6")
	await create_timer(1.2).timeout; await shot("p7")
	print("PASS " if int(d.stash.get("raw_fish", 0)) > before else "FAIL ", "peixe na mochila em ", t, " s")
	await create_timer(1.5).timeout; await shot("p8")
	await create_timer(1.0).timeout
	var look: Node = p.avatar._created
	print("PASS " if not look._fishing.busy() and (look._gear_items["sword"] as Node3D).visible else "FAIL ", "arma volta para a mão")
	quit()
