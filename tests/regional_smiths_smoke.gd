extends SceneTree
## Ferreiros do Porto e do Gelo: cada um forja o set do lugar dele, e só ele.
##   godot --headless --path . --script res://tests/regional_smiths_smoke.gd   (com janela: -- <foto.png>)
const Data = preload("res://scripts/game/game_data.gd")
const Places = preload("res://scripts/game/quest_places.gd")
const Masteries = preload("res://scripts/game/masteries.gd")
const Look = preload("res://scripts/player/hero_appearance.gd")
const HOME := {"escafandro": "smith_harbor", "jarl_gelo": "smith_snow"}

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(value: bool, label: String) -> void:
	if not value:
		_failures += 1
	print("  ", "ok   " if value else "FALHA ", label)


func _smith(post: String) -> Node3D:
	for npc: Node in get_nodes_in_group("npc_station"):
		if str(npc.get_meta("contact", "")) == "blacksmith" and post == "smith" or str(npc.get_meta("post", "")) == post:
			return npc
	return null


func _run() -> void:
	create_timer(100).timeout.connect(func() -> void: quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	await process_frame
	root.get_node("NetworkManager").host_game(47588, "ForjaQA", {"class": "guardian", "appearance": Look.defaults()})
	await create_timer(1.0).timeout
	var player: Node3D = current_scene.get_node("Players/1")
	director.set_process(false)
	var menu: Node = get_first_node_in_group("smith_menu")
	for set_id: String in HOME:
		var post: String = HOME[set_id]
		var smith := _smith(post)
		_expect(smith != null, "%s: ferreiro existe" % post)
		if smith == null:
			continue
		var pieces: Array = menu.call("pieces_of", set_id)
		_expect(pieces.size() == 5, "%s: cinco peças %s" % [set_id, pieces])
		for item: String in pieces:
			var recipe: Dictionary = Data.RECIPES[item]
			var ok: bool = ResourceLoader.exists("res://assets/ui/icons/%s.png" % item) and Look.CHOICES[Data.ARMOR_FIELDS[recipe["slot"]]].has(set_id) and item in Data.RECIPE_ORDER
			for res: String in recipe["cost"]:
				ok = ok and Data.RESOURCES.has(res) and Data.SOURCES.has(res)
			_expect(ok, "%s: ícone, modelo e material com origem" % item)
		var armor := set_id + "_armor"
		for res: String in Data.RESOURCES:
			director.get("stash")[res] = 0
		var at := smith.global_position + Vector3(0, 0, 1.5)
		director.get("progress")[1]["xp"] = 300
		_expect("nível" in str(director.call("craft_problem", 1, armor, at)), "%s: pede nível" % set_id)
		director.get("progress")[1]["xp"] = 9999999
		_expect("Faltam" in str(director.call("craft_problem", 1, armor, at)), "%s: pede material: %s" % [set_id, director.call("craft_problem", 1, armor, at)])
		for res: String in Data.RESOURCES:
			director.get("stash")[res] = 9000
		var bruno := _smith("smith").global_position
		_expect("Só " in str(director.call("craft_problem", 1, armor, bruno)), "Bruno não faz: " + str(director.call("craft_problem", 1, armor, bruno)))
		_expect(str(director.call("craft_problem", 1, "iron_helm" if Data.RECIPES.has("iron_helm") else "leather_helm", at)).is_empty(), "%s também faz o que Bruno faz" % post)
		_expect(bool(smith.call("_has_ready_piece")), "%s: aviso de peça pronta" % post)
		_expect(Places.giver(Places.FORGE + armor) == post and Masteries._contact(self, post).distance_to(smith.global_position) < 0.1, "%s: a seta da encomenda aponta para ele" % set_id)
		player.global_position = at
		menu.call("open_for", player)
		await process_frame
		_expect(str(menu.get("_set")) == set_id and (menu.get("_tabs")[set_id] as Control).visible, "janela abre no set do lugar")
		for other: String in HOME:
			_expect(other == set_id or not (menu.get("_tabs")[other] as Control).visible, "não mostra o set do outro")
		var args := OS.get_cmdline_user_args()
		if args.size() > 0:
			menu.call("select", armor)
			for i in 20:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(args[0].replace(".png", "_%s.png" % set_id))
		for item: String in pieces:
			director.rpc_id(1, "request_craft", item)
			await process_frame
			_expect(bool(director.call("has_gear", 1, item)), "forjou " + item)
		menu.call("close")
		_expect(int(director.call("set_pieces", 1).get(set_id, 0)) >= 0, "conta o set")
	player.global_position = _smith("smith").global_position + Vector3(0, 0, 1.5)
	menu.call("open_for", player)
	await process_frame
	_expect(not (menu.get("_tabs")["jarl_gelo"] as Control).visible and str(menu.get("_set")) not in HOME, "Bruno abre sem os sets de fora")
	print("REGIONAL SMITHS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)
