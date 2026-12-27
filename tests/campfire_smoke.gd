extends SceneTree
## Fogueira de acampamento (tecla B): custo, uma por jogador, lugares proibidos, cozinhar,
## descansar, voltar à vida, incursão chamada na clareira e saves antigos com construções.
##   godot --headless --path . --script res://tests/campfire_smoke.gd [-- pasta_das_fotos]

const Data = preload("res://scripts/game/game_data.gd")
const FIELD := Vector3(84, 0.1, -8)

var _failures := 0
var _out := ""
var _finished := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ""
	await _run()
	_expect(_finished, "o teste chegou ao fim")
	print("CAMPFIRE ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	if not _out.is_empty():
		root.size = Vector2i(1600, 900)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d := current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	d.set("save_path", OS.get_environment("TEMP").path_join("ecos-campfire-%d.save" % OS.get_process_id()))
	await process_frame
	root.get_node("NetworkManager").call("host_game", 47533, "FogoQA",
			{"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await _frames(14)
	var player: Node3D = d.call("player_for_peer", 1)
	var stash: Dictionary = d.get("stash")
	var fires: Dictionary = d.get("structures")
	for action: String in ["build_mode", "build_rotate", "build_next", "build_prev", "eat"]:
		_expect(not InputMap.has_action(action), "ação antiga %s saiu" % action)

	await _move(player, FIELD)
	stash["wood"] = 4
	_expect(str(player.call("light_campfire")).begins_with("Precisa de"), "sem madeira não acende")
	stash["wood"] = 12
	Input.action_press("campfire")
	await _frames(3)
	Input.action_release("campfire")
	await _frames(6)
	_expect(fires.size() == 2 and int(stash["wood"]) == 7, "B acende uma fogueira por 5 madeiras (%d fogos, %d madeiras)" % [fires.size(), int(stash["wood"])])
	if fires.size() < 2:
		return
	var first: Vector3 = fires["campfire_1"]["pos"]
	_expect(current_scene.get_tree().get_nodes_in_group("interactable").any(func(n: Node) -> bool: return str(n.name).begins_with("Fire_campfire_1")), "a fogueira aparece no mundo")

	_expect(float(d.call("shelter_healing", player.global_position)) > 0.0, "perto do fogo descansa")
	player.set("health", 20.0)
	await create_timer(3.0).timeout
	_expect(float(player.get("health")) > 24.0, "a vida volta descansando (%.0f)" % float(player.get("health")))
	_expect(Vector3(d.call("respawn_point", player.global_position)).distance_to(first) < 3.0, "quem cai volta na fogueira")
	await _shot("fogueira")

	stash["fruit"] = 4
	stash["essence"] = 4
	await _move(player, first + Vector3(0, 0.1, 1.6))
	_expect(str(d.call("craft_problem", 1, "health_potion", player.global_position)).is_empty(), "a poção de cura sai na fogueira")
	var before := int(d.get("survival").call("status", 1)["health_potion"])
	d.rpc_id(1, "request_craft", "health_potion")
	await _frames(4)
	_expect(int(d.get("survival").call("status", 1)["health_potion"]) == before + 1 and int(stash["fruit"]) == 2, "cozinhar gasta 2 frutas e dá 1 poção")
	Input.action_press("interact")
	await create_timer(0.7).timeout
	Input.action_release("interact")
	var menu: Control = current_scene.find_child("CraftMenu", true, false)
	_expect(bool(menu.get("active")), "E na fogueira abre as poções")
	await _shot("cozinhar")
	menu.call("set_open", false)
	await _frames(3)

	# Uma por jogador: acender outra apaga a primeira.
	await _move(player, FIELD + Vector3(9, 0, 3))
	_expect(str(player.call("light_campfire")).is_empty(), "acende a segunda")
	await _frames(6)
	_expect(fires.size() == 2 and Vector3(fires["campfire_1"]["pos"]).distance_to(first) > 5.0, "a primeira se apaga")
	var nodes := current_scene.get_tree().get_nodes_in_group("interactable").filter(func(n: Node) -> bool: return str(n.name).begins_with("Fire_campfire_1"))
	_expect(nodes.size() == 1 and (nodes[0] as Node3D).global_position.distance_to(fires["campfire_1"]["pos"]) < 0.1, "só uma fogueira no mundo, no lugar novo")

	# Lugares proibidos. O servidor confere de novo, mesmo com pedido forjado.
	var wolf: Node3D = d.call("_spawn_creature", "wolf", player.global_position + Vector3(7, 0, 0))
	wolf.set_physics_process(false)
	_expect(str(d.call("campfire_problem", player.global_position + Vector3(1.7, 0, 0), player.global_position)).begins_with("Inimigos"), "inimigo perto impede")
	_expect(is_zero_approx(float(d.call("shelter_healing", Vector3(fires["campfire_1"]["pos"])))), "com inimigo perto o fogo não descansa")
	wolf.free()
	await _frames(2)
	var kept: Vector3 = fires["campfire_1"]["pos"]
	stash["wood"] = 40
	d.rpc_id(1, "request_campfire", player.global_position + Vector3(20, 0, 0))
	d.rpc_id(1, "request_campfire", Vector3(NAN, 0, 0))
	await _frames(3)
	_expect(fires["campfire_1"]["pos"] == kept and int(stash["wood"]) == 40, "pedido longe demais é recusado pelo anfitrião")
	await _move(player, Data.VILLAGE_CENTER + Vector3(0, 0.1, 3))
	_expect(str(player.call("light_campfire")).begins_with("Na vila"), "na vila não acende")

	await _move(player, Data.WAYSTONE_CENTER + Vector3(0, 0.1, 5))
	_expect(str(player.call("light_campfire")).begins_with("O pátio"), "no pátio das ruínas não acende")
	await _move(player, Data.BUILDER_LOOKOUT + Vector3(0, Data.RAMP_HEIGHT + 0.1, 1.2))
	_expect(not str(d.call("campfire_problem", Data.BUILDER_LOOKOUT, player.global_position)).is_empty(), "não acende em cima do baú do mirante")

	# A onda da noite agora é chamada na fogueira da clareira.
	await _move(player, Data.HEARTH_POS + Vector3(0, 0.1, 1.8))
	d.call("handle_site_request", "hearth", "call_night", 1)
	_expect(d.get("raid_target") == "hearth" and d.get("phase") == "dusk", "a clareira chama a noite")
	d.call("_enter_phase", "night")
	_expect(not (d.get("_spawn_queue") as Array).is_empty(), "a noite chamada traz criaturas")
	_expect((d.call("structure_targets") as Array).size() == 1, "elas atacam a fogueira da clareira")
	stash["wood"] = 40
	d.call("damage_hearth", 9999.0)
	await _frames(2)
	_expect(d.get("phase") == "night" and int(stash["wood"]) == 40, "o fogo apaga, a noite segue e o estoque fica inteiro")
	_expect((d.get("_spawn_queue") as Array).is_empty() and (d.call("structure_targets") as Array).is_empty(), "a onda para de chegar")
	d.call("_enter_phase", "dawn")
	d.call("_enter_phase", "day")
	_expect((d.call("structure_targets") as Array).is_empty(), "de dia ninguém ataca o fogo")

	# Mundo antigo: construções somem, comida e blocos viram material.
	_expect(d.call("save_world") == OK, "o mundo salva")
	var old: Dictionary = preload("res://scripts/game/world_save.gd").read(d.get("save_path"))
	_expect(not old.is_empty() and (old["structures"] as Dictionary).size() == 1, "o save guarda só a clareira")
	old["structures"]["wall_1"] = {"kind": "wall", "pos": Vector3(3, 0, 3), "yaw": 0.0, "built": true, "hp": 50.0}
	old["structures"]["chest_2"] = {"kind": "chest", "pos": Vector3(5, 0, 3), "yaw": 0.0, "built": true, "hp": 50.0}
	old["stash"].merge({"block": 3, "grilled_fish": 2, "stone": 1, "raw_fish": 0}, true)
	var file := FileAccess.open(d.get("save_path"), FileAccess.READ)
	_expect(file != null, "arquivo de save existe")
	file = null
	d.call("_restore_world", old)
	await _frames(3)
	fires = d.get("structures")
	stash = d.get("stash")
	_expect(not fires.has("wall_1") and not fires.has("chest_2"), "construções antigas ficam para trás")
	_expect(int(stash["stone"]) == 7 and int(stash["raw_fish"]) == 2 and not stash.has("block"), "blocos e comida viram material (%d pedra, %d peixe)" % [int(stash["stone"]), int(stash["raw_fish"])])
	for path: String in [d.get("save_path"), str(d.get("save_path")) + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

	# Mirante: a rampa fixa leva até o baú sem construir nada.
	await _move(player, Data.BUILDER_LOOKOUT + Vector3(0, 0.1, 9.5))
	for i in 200:
		var view := root.get_camera_3d().global_basis
		var want := Vector2(Vector3.FORWARD.dot(Vector3(view.x.x, 0, view.x.z).normalized()), Vector3.FORWARD.dot(Vector3(view.z.x, 0, view.z.z).normalized()))
		for pair: Array in [["move_right", want.x], ["move_left", -want.x], ["move_back", want.y], ["move_forward", -want.y]]:
			if InputMap.has_action(pair[0]):
				if pair[1] > 0.05:
					Input.action_press(pair[0], pair[1])
				else:
					Input.action_release(pair[0])
		await physics_frame
		if player.global_position.z < Data.BUILDER_LOOKOUT.z + 1.0:
			break
	for action: String in ["move_right", "move_left", "move_back", "move_forward"]:
		if InputMap.has_action(action):
			Input.action_release(action)
	_expect(absf(player.global_position.y - Data.RAMP_HEIGHT) < 0.2, "sobe a rampa do mirante andando (%s)" % player.global_position)
	await _shot("mirante")
	_finished = true


func _move(player: Node3D, at: Vector3) -> void:
	player.global_position = at
	player.reset_physics_interpolation()
	current_scene.get_node("CameraRig").call("set_target", player, true)
	await _frames(12)


func _shot(title: String) -> void:
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(title + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame


func _expect(ok: bool, what: String) -> void:
	print("  OK  " if ok else "  FAIL  ", what)
	if not ok:
		_failures += 1
