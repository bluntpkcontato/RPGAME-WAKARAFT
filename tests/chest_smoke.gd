extends SceneTree
## O baú guarda, devolve, salva e não dobra nada.
##   godot --headless --path . --script res://tests/chest_smoke.gd [-- <captura.png>]   (com janela para a foto)

var _fails := 0
var d: Variant
var p: Variant
var chest: Variant


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	create_timer(120).timeout.connect(func() -> void: quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	d = current_scene.get_node("GameDirector")
	d.autosave = false
	d.character_save_enabled = false
	await process_frame
	root.get_node("NetworkManager").host_game(47586, "BauQA", {"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	await create_timer(1.0).timeout
	p = d.player_for_peer(1)
	chest = d.chest
	d.stash.merge({"iron": 80, "wood": 40, "crystal": 5, "gold": 500, "spider_silk": 12}, true)
	d.gear[1] = ["iron_helm", "iron_armor", "leather_armor", "blue_iron_legs", "tempered_weapon", "stone_pick"]
	d.equipped_gear[1] = {"armor": "iron_armor", "helm": "iron_helm", "weapon": ""}
	d.gear_upgrades[1] = {"leather_armor": 3}
	p.global_position = Vector3(0, 40, 200)
	chest.request_move.rpc_id(1, "iron", 80, true)
	_ok(int(d.stash.iron) == 80, "longe do Ivo o baú não abre")
	var ivo: Node3D
	for npc: Node3D in get_nodes_in_group("journal_contacts"):
		if npc.get_meta("contact", "") == "keeper":
			ivo = npc
			break
	p.global_position = ivo.global_position + Vector3(0, 0.1, 1.5)
	await create_timer(0.3).timeout
	var used: int = d.bag_used()
	chest.request_move.rpc_id(1, "iron", 80, true)
	_ok(int(d.stash.iron) == 0 and int(chest.of(1).mats.iron) == 80 and d.bag_used() == used - 1, "80 de ferro foram para o baú e liberaram um espaço")
	chest.request_move.rpc_id(1, "iron", 30, false)
	_ok(int(d.stash.iron) == 30 and int(chest.of(1).mats.iron) == 50, "voltaram 30")
	chest.request_move.rpc_id(1, "gold", 100, true)
	_ok(int(d.stash.gold) == 500, "ouro fica na bolsa")
	chest.request_move.rpc_id(1, "iron", -5, true)
	chest.request_move.rpc_id(1, "crystal", 9999, true)
	chest.request_move.rpc_id(1, "crystal", 9999, true)
	_ok(int(d.stash.iron) == 30 and int(d.stash.crystal) == 0 and int(chest.of(1).mats.crystal) == 5, "quantidade inventada não cria material")
	chest.request_move.rpc_id(1, "iron_armor", 1, true)
	_ok(d.has_gear(1, "iron_armor"), "peça vestida não vai")
	chest.request_move.rpc_id(1, "stone_pick", 1, true)
	_ok(d.has_gear(1, "stone_pick"), "ferramenta não vai")
	chest.request_move.rpc_id(1, "leather_armor", 1, true)
	_ok(not d.has_gear(1, "leather_armor") and d.owns_gear(1, "leather_armor") and chest.holds(1, "leather_armor"), "couro guardado")
	_ok(str(d.craft_problem(1, "leather_armor", p.global_position)).contains("baú"), "a forja lembra que ela está no baú")
	var before: Array = chest.of(1).gear.duplicate()
	chest.request_move.rpc_id(1, "leather_armor", 1, true)
	_ok(chest.of(1).gear == before, "guardar de novo não dobra")
	chest.request_move.rpc_id(1, "leather_armor", 1, false)
	_ok(d.has_gear(1, "leather_armor") and d.item_upgrade(1, "leather_armor") == 3 and d.equipped_item(1, "armor") == "iron_armor", "volta com o +3 e sem trocar o que está vestido")
	chest.request_move.rpc_id(1, "leather_armor", 1, true)
	var had := int(d.survival.status(1).health_potion)
	chest.request_move.rpc_id(1, "health_potion", had, true)
	_ok(had > 0 and int(d.survival.status(1).health_potion) == 0 and int(chest.of(1).cons.health_potion) == had, "%d poções guardadas" % had)
	chest.request_store_materials.rpc_id(1)
	_ok(d.bag_used() == 0 and int(chest.of(1).mats.wood) == 40 and int(chest.of(1).mats.iron) == 80, "guardar tudo esvazia a mochila")
	# salvar e voltar
	var saved: Dictionary = bytes_to_var(var_to_bytes(d.progress[1]))
	var back: Dictionary = chest.clean(saved.chest, d.gear[1])
	_ok(back == chest.of(1), "o arquivo devolve o mesmo baú")
	d.save_path = "user://chest_smoke.save"
	d.save_world()
	var world: Dictionary = preload("res://scripts/game/world_save.gd").read(d.save_path)
	var record: Dictionary = world.characters.values()[0]
	_ok(int(record.progress.chest.mats.iron) == 80, "o mundo salvo leva o baú")
	var older := record.duplicate(true)
	older.progress.chest = {"mats": {"iron": 999}, "cons": {}, "gear": []}
	older.erase("saved_at")
	_ok(int(d._merge_character_save(record, older, "guardian").progress.chest.mats.iron) == 80, "conta mais velha que o mundo não traz baú velho de volta")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(d.save_path))
	_ok(chest.clean({"mats": {"iron": -4, "xis": 3, "wood": "a"}, "cons": 7, "gear": ["leather_armor", "iron_armor", 3, "nada"]}, ["iron_armor"]) == {"mats": {}, "cons": {}, "gear": ["leather_armor"]}, "arquivo estranho é limpo, e peça repetida fica só na mochila")
	# limite de espaços
	var many := {}
	for res: String in chest.GameData.RESOURCES:
		if many.size() < chest.SLOTS and not res in chest.GameData.BAG_FREE and res != "copper":
			many[res] = 1
	var keep: Dictionary = d.progress[1].chest
	d.progress[1].chest = {"mats": many, "cons": {}, "gear": range(chest.SLOTS - many.size()).map(func(n: int) -> String: return "x%d" % n)}
	d.stash.copper = 5
	chest.request_move.rpc_id(1, "copper", 5, true)
	_ok(int(d.stash.copper) == 5, "baú cheio recusa material novo")
	d.progress[1].chest = keep
	# janela
	var menu: Variant = current_scene.find_child("ChestMenu", true, false)
	d.stash.merge({"wood": 40, "stone": 18}, true)
	menu.open_for(p)
	await create_timer(0.5).timeout
	var cell: Button = menu._chest.get_node("iron")
	cell.pressed.emit()
	await create_timer(0.2).timeout
	_ok(menu.active and int(d.stash.iron) == 80 and menu._bag.has_node("iron") and not menu._chest.has_node("iron"), "clicar no ferro do baú passa ele para a mochila")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		menu._chest.get_child(0).mouse_entered.emit()
		await create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(args[0])
	print("CHEST ", "OK" if _fails == 0 else "%d FALHAS" % _fails)
	quit(mini(_fails, 1))


func _ok(good: bool, what: String) -> void:
	print("  OK  " if good else "  FAIL  ", what)
	_fails += int(not good)
