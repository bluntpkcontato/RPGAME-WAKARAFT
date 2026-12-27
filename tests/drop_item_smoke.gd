extends SceneTree
## Largar item da mochila: vira sacolinha no chão e abre espaço. Precisa de janela:
##   godot --path . --script res://tests/drop_item_smoke.gd -- [pasta das fotos]

const Data = preload("res://scripts/game/game_data.gd")
var _failed := 0
var _bag: Control


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	await process_frame
	root.get_node("NetworkManager").call("host_game", 57481, "LargarQA", {"class": "guardian"})
	await create_timer(1.0).timeout
	var player := current_scene.get_node("Players/1") as Node3D
	player.global_position = Vector3(-8, 0.05, 12)
	var loot: Node = director.get("loot")
	var stash: Dictionary = director.get("stash")
	var pack: Dictionary = director.get("survival").call("status", 1)
	stash.clear()
	for res: String in Data.RESOURCES:
		if res != "meat" and int(director.call("bag_used")) < int(director.call("bag_slots")):
			stash[res] = 9
	pack["bandage"] = 3
	director.get("gear")[1] = Data.slot_items("weapon").filter(func(i: String) -> bool: return Data.weapon_usable(i, "guardian")).slice(0, 2) + ["iron_armor"]
	_check(int(director.call("room_for", "meat")) == 0, "mochila cheia")
	_bag = current_scene.find_child("GameHud", true, false).get_node("Inventory")
	_bag.call("open_for", player, director)
	await create_timer(0.8).timeout

	# clique de verdade no material, depois os botões
	await _click(_cell("hide"))
	_check(_bag.get("_selected_id") == "hide", "clique seleciona o material")
	await _shot(out, "largar_material")
	await _press("DropOne")
	_check(int(stash["hide"]) == 8, "Largar 1 tira um (%d)" % int(stash["hide"]))
	await _press("DropAll")
	_check(int(stash["hide"]) == 0 and int(director.call("room_for", "meat")) > 0, "largar tudo abre espaço")
	var bags: Dictionary = loot.get("bags")
	_check(bags.size() == 1 and int(bags.values()[0]["loot"].get("hide", 0)) == 9, "uma sacolinha só com as 9 peles")

	# arrastar: dentro da janela não larga, fora larga
	await _drag(_cell("fiber"), Vector2(640, 360))
	_check(int(stash["fiber"]) == 9, "soltar dentro da janela não larga")
	await _drag(_cell("fiber"), Vector2(40, 400))
	_check(int(stash["fiber"]) == 0, "arrastar para fora larga a pilha")

	# consumível, arma guardada, arma em uso, armadura
	loot.call("drop", "bandage", 2)
	var worn := str(director.call("equipped_item", 1, "weapon"))
	var spare: String = director.get("gear")[1].filter(func(i: String) -> bool: return i != worn and i != "iron_armor")[0]
	_check(director.call("has_gear", 1, spare), "tem uma arma guardada")
	for item: String in [worn, "iron_armor", "gold", "nada"]:
		loot.call("drop", item, 1)
	loot.call("drop", "wood", -5)
	await _wait(0.2)
	_check(int(pack["bandage"]) == 1, "larga curativo")
	_check(director.call("has_gear", 1, worn) and director.call("has_gear", 1, "iron_armor"), "arma em uso e armadura ficam")
	_bag.set("_selected_id", spare)
	await _wait(0.2)
	await _shot(out, "largar_arma")
	await _press("DropOne")
	await _wait(0.2)
	_check(not director.call("has_gear", 1, spare), "arma guardada cai (%s)" % spare)
	_bag.call("close_inventory")
	await _wait(0.6)
	await _shot(out, "largar_chao")

	loot.call("take", int(bags.keys()[0]), spare)
	await _wait(0.2)
	_check(int(Data.RECIPES[spare].get("level", 1)) <= 1 or not director.call("has_gear", 1, spare), "arma respeita o nível")

	# pegar de volta não conta como coleta nova
	director.get("progress")[1]["xp"] = 10000000
	var collected := int(director.get("collected").get("hide", 0))
	if not bags.is_empty():
		loot.call("take", int(bags.keys()[0]))
	await _wait(0.3)
	_check(int(stash["hide"]) == 9 and int(stash["fiber"]) == 9 and int(pack["bandage"]) == 3, "pega tudo de volta")
	_check(director.call("has_gear", 1, spare), "a arma volta")
	_check(int(director.get("collected").get("hide", 0)) == collected, "não conta como coleta")
	_check((loot.get("bags") as Dictionary).is_empty(), "a sacolinha some")
	print("LARGAR %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(mini(_failed, 1))


func _cell(res: String) -> Control:
	return _bag.find_child("Mat_" + res, true, false)


func _press(what: String) -> void:
	var button := _bag.find_child(what, true, false) as Button
	_check(button.is_visible_in_tree() and not button.disabled, "%s disponível" % what)
	button.pressed.emit()
	await _wait(0.3)


func _mouse(at: Vector2, pressed: Variant, mask := 0) -> void:
	var event: InputEventMouse
	if pressed == null:
		event = InputEventMouseMotion.new()
		(event as InputEventMouseMotion).relative = Vector2(12, 0)
	else:
		event = InputEventMouseButton.new()
		event.set("button_index", MOUSE_BUTTON_LEFT)
		event.set("pressed", pressed)
	event.button_mask = mask
	event.position = at
	event.global_position = at
	root.push_input(event, true)
	await process_frame


func _click(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	await _mouse(at, null)
	await _mouse(at, true, 1)
	await _mouse(at, false)
	await _wait(0.3)


func _drag(control: Control, to: Vector2) -> void:
	var at := control.get_global_rect().get_center()
	await _mouse(at, null)
	await _mouse(at, true, 1)
	for i in 6:
		await _mouse(at.lerp(to, (i + 1) / 6.0), null, 1)
	await _mouse(to, false)
	await _wait(0.3)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(folder: String, title: String) -> void:
	if not folder.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join(title + ".png"))


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1
