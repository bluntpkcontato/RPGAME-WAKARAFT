extends SceneTree
## Modo Criador na própria máquina: quem pode, peças, mapa, bichos, voo, tela e arquivo.
##   godot [--headless] --path . --script res://tests/creator_smoke.gd -- [pasta das fotos]

const GameData = preload("res://scripts/game/game_data.gd")
var Catalog: GDScript
var failed := 0
var director: Node
var creator: Node3D
var me: Node3D
var out := ""


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	failed += int(not ok)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func shot(title: String) -> void:
	if out.is_empty() or DisplayServer.get_name() == "headless":
		return
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(title + ".png"))


func put(kind: String, at: Vector3, id: String) -> void:
	creator.call("ask", [["pieces", id, {"k": kind, "p": [at.x, at.y, at.z], "y": 0.5, "s": 1.0}]])
	await frames(2)


func bodies(node: Node) -> int:
	return node.find_children("*", "CollisionShape3D", true, false).size()


func solid_at(at: Vector3) -> bool:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = at
	query.collision_mask = 1
	return not creator.get_world_3d().direct_space_state.intersect_point(query).is_empty()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else ""
	Catalog = load("res://scripts/world/creator_catalog.gd")
	var temp := OS.get_environment("TEMP").path_join("ecos-criador-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp)
	root.size = Vector2i(1600, 900)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", temp.path_join("mundo.save"))
	creator = director.get("creator")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	check(hud.hero_select.find_child("GmButton", true, false) == null, "a criação de personagem não tem mais GM")
	hud.name_input.text = "GM"
	hud.port_input.text = str(57500 + OS.get_process_id() % 90)
	hud.start_host()
	await frames(40)
	me = current_scene.get_node("Players/1")
	check(int(director.call("level_of", 1)) == 1 and not bool(director.call("is_gm_account", 1)), "o nome GM não dá mais nada")

	# Desligado, nenhum pedido passa
	var by := me.global_position + Vector3(4, 0, 0)
	await put("barril", by, "x1")
	check((creator.get("state")["pieces"] as Dictionary).is_empty(), "com o modo desligado nada muda")
	creator.call("ask_mode", true)
	await frames(2)
	check(bool(director.call("is_gm_account", 1)), "modo ligado dá passe livre")

	# Todas as peças montam, com a colisão que prometem
	var yard := Vector3(0, 60, 0)
	var n := 0
	for group: Array in Catalog.GROUPS:
		for row: Array in group[1]:
			var at := yard + Vector3((n % 10) * 16.0, 0, floorf(n / 10.0) * 16.0)
			n += 1
			await put(row[0], at, "c_" + row[0])
			var node := creator.call("node_of", "c_" + row[0]) as Node3D
			var box: AABB = Catalog.bounds(node, false) if node != null else AABB()
			var good: bool = node != null and (row[4] == "" or bodies(node) > 0) and (DisplayServer.get_name() == "headless" or box.size.length() > 0.2)
			check(good, "%s: %.1f x %.1f x %.1f m, pé em %.2f, %d colisões" % [row[0], box.size.x, box.size.y, box.size.z, box.position.y, bodies(node) if node != null else 0])
	check(solid_at(yard + Vector3(0, 1.5, 0)), "a primeira casa é sólida onde foi posta")

	# Recusas
	var before := (creator.get("state")["pieces"] as Dictionary).size()
	creator.call("ask", [["pieces", "ruim", {"k": "nao_existe", "p": [0, 0, 0]}]])
	creator.call("ask", [["pieces", "ruim", {"k": "barril", "p": [NAN, 0, 0]}]])
	creator.call("ask", [["world", "n:Ground", {"gone": true}]])
	creator.call("ask", [["world", "n:Frontier", {"gone": true}]])
	creator.call("ask", [["world", "n:Players/1", {"gone": true}]])
	await frames(2)
	check((creator.get("state")["pieces"] as Dictionary).size() == before and (creator.get("state")["world"] as Dictionary).is_empty(), "peça inválida, chão e jogador são recusados")

	# Uma casa da vila: tirar, devolver, mover e copiar
	var village := current_scene.get_node("Frontier/Village") as Node3D
	var house: Node3D = null
	for child: Node in village.get_children():
		if str(child.name).begins_with("Casa") or str(child.name).begins_with("cottage"):
			house = child
			break
	var wall: Node = house.find_children("*", "StaticBody3D", true, false)[0]
	var units: Array = creator.call("chain", wall)
	check(house in units or DisplayServer.get_name() == "headless", "clicar na parede acha a casa (%s)" % house.name)
	var key := str(creator.call("key_of", house, wall))
	check(creator.call("resolve", key) == house, "a chave acha a casa de volta (%s)" % key)
	var part := str(creator.call("key_of", wall, wall))
	check(creator.call("resolve", part) == wall, "a chave por lugar também (%s)" % part)
	var spot := (wall.find_children("*", "CollisionShape3D", true, false)[0] as Node3D).global_position
	check(solid_at(spot), "a casa é sólida")
	creator.call("ask", [["world", key, {"gone": true}]])
	await frames(3)
	check(not house.is_visible_in_tree() and not solid_at(spot), "tirada: some e deixa passar")
	var home := house.global_position
	var foot := [home.x, home.y, home.z]
	var away := home + Vector3(0, 40, 0)
	creator.call("ask", [["pieces", "copia", {"k": "copia:" + key, "o": foot, "p": [away.x, away.y, away.z], "y": 0.0, "s": 1.0}]])
	await frames(3)
	check(creator.call("node_of", "copia") != null and solid_at(spot + Vector3(0, 40, 0)), "a cópia da casa tirada aparece e é sólida")
	creator.call("ask", [["world", key, {"o": foot, "p": [home.x, home.y + 80.0, home.z], "y": 0.0, "s": 1.0}]])
	await frames(3)
	check(house.is_visible_in_tree() and solid_at(spot + Vector3(0, 80, 0)) and not solid_at(spot), "movida: está no lugar novo")
	creator.call("ask", [["world", key, null]])
	await frames(3)
	check(house.global_position.is_equal_approx(home) and solid_at(spot), "devolvida: igual a antes")

	# Árvore do mato
	var wilds := get_first_node_in_group("wilds")
	var tree := ""
	for k: String in wilds.get("_harvestables"):
		if wilds.get("_harvestables")[k]["collider"] != null:
			tree = k
			break
	var col := wilds.get("_harvestables")[tree]["collider"] as CollisionShape3D
	creator.call("ask", [["world", "w:" + tree, {"gone": true}]])
	await frames(3)
	check(col.disabled, "árvore do mato tirada")
	wilds.call("reset_all")
	await frames(2)
	creator.call("ask", [["world", "w:" + tree, null]])
	await frames(3)
	check(not col.disabled and not bool(wilds.get("_harvestables")[tree]["depleted"]), "árvore devolvida")

	# Bichos
	var field: Vector3 = WorldTerrain.snap(GameData.WILD_ENCOUNTERS[2]["pos"])
	me.set("immortal", true)
	me.global_position = field + Vector3(12, 1, 0)
	await frames(150)
	var wild: Dictionary = director.get("_wild_spawned")
	check(wild.has(2), "o bando do mapa nasceu")
	var wolf: Node = wild[2]["nodes"][0]
	creator.call("ask_mob", str(wolf.name))
	await frames(150)
	check(bool(creator.call("is_quiet", 2)) and not is_instance_valid(wolf) and not wild.has(2), "o bando tirado não volta")
	creator.call("ask", [["mobs", "m1", {"k": "goblin", "p": [field.x, field.y, field.z], "l": 7, "n": 3}]])
	await frames(60)
	var pack: Array = get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e.has_meta("creator_id"))
	check(pack.size() == 3 and int(pack[0].get("level")) == 7, "3 goblins de nível 7 (%d)" % pack.size())
	creator.call("ask_mob", str(pack[0].name), field + Vector3(6, 0, 0))
	await frames(60)
	check(absf(float(creator.get("state")["mobs"]["m1"]["p"][0]) - field.x - 6.0) < 0.01, "mudar o bicho leva o ponto junto")
	creator.call("ask", [["mobs", "m1", null]])
	await frames(60)
	check(get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e.has_meta("creator_id") and not e.is_queued_for_deletion()).is_empty(), "ponto tirado, bichos também")

	# Voo: atravessa a casa, e não pousa dentro dela
	check(bool(me.call("set_creator_fly", true)), "levanta voo")
	me.global_position = spot
	await frames(3)
	check(not bool(me.call("set_creator_fly", false)), "não pousa dentro da parede")
	Input.action_press("jump")
	await frames(60)
	Input.action_release("jump")
	check(me.global_position.y > spot.y + 6.0, "sobe com Espaço (%.1f m)" % (me.global_position.y - spot.y))

	# Tela
	var panel := get_first_node_in_group("creator_panel")
	me.global_position = WorldTerrain.snap(Vector3(home.x + 9, 0, home.z + 3)) + Vector3(0, 6, 0)
	await frames(60)
	panel.call("toggle")
	await frames(3)
	check(bool(panel.get("active")) and bool(me.get("building")), "F10 abre a tela")
	for tab in 5:
		panel.call("show_tab", tab)
		await frames(3)
		await shot("aba-%d" % tab)
		check(panel.get("_list").get_child_count() > 0, "aba %d tem conteúdo" % tab)
	panel.call("show_tab", 0)
	panel.call("take_piece", "casa_sobrado")
	await frames(10)
	check(panel.get("_ghost") != null, "peça na mão")
	await shot("peca-na-mao")
	panel.call("let_go")
	panel.set("_collider", wall)
	panel.set("_chain", [house] as Array[Node3D])
	panel.set("_step", 0)
	panel.call("_pick_map")
	for i in 3:      # a tela muda no quadro desenhado, não no de física
		await process_frame
	check(panel.get("_pick_box").visible and not panel.get("_options").visible, "o escolhido toma o lugar dos ajustes")
	await shot("escolhido")
	panel.call("unpick")
	panel.get("_search").text = "tijolo"
	panel.call("_fill")
	check(panel.get("_list").find_children("*", "Button", true, false).size() == 7, "a busca olha todas as partes")
	for slice in 4:
		panel.call("show_tab", 2)
		panel.call("_show_part", slice)
		await frames(2)
		await shot("mundo-%d" % slice)
	panel.call("let_go")
	panel.call("close")
	await frames(4)
	check(not bool(me.get("building")), "fechar devolve o controle")

	# Arquivo: sai e volta
	creator.call("_flush")
	var file := str(creator.call("file_path"))
	check(FileAccess.file_exists(file), "arquivo gravado")
	var pieces := (creator.get("state")["pieces"] as Dictionary).size()
	hud.leave_button.pressed.emit()
	await frames(10)
	check((creator.get("state")["pieces"] as Dictionary).is_empty() and creator.get_child_count() == 0 and not bool(creator.get("on_here")), "sair limpa tudo")
	hud.port_input.text = str(57600 + OS.get_process_id() % 90)
	hud.start_host()
	await frames(40)
	check((creator.get("state")["pieces"] as Dictionary).size() == pieces and creator.call("node_of", "c_torre") != null and bool(creator.call("is_quiet", 2)), "o mundo volta com tudo (%d peças)" % pieces)
	print("CRIADOR %s" % ("PASS" if failed == 0 else "FAIL (%d)" % failed))
	quit(0 if failed == 0 else 1)
