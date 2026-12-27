extends SceneTree
## Mochila: peças vestem o herói, bônus de set e expansão com ouro. Precisa de janela:
##   godot --path . --script res://tests/backpack_smoke.gd -- [pasta das fotos]

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Runa"
	hud.port_input.text = "57466"
	hud.start_host()
	await _frames(12)
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var player := current_scene.get_node("Players/1")
	var game_hud := current_scene.find_child("GameHud", true, false)
	var bag := game_hud.get_node("Inventory") as Control
	await create_timer(0.5).timeout
	var avatar: Node = player.get("avatar")
	var bare: Dictionary = (avatar.get("profile")["appearance"] as Dictionary).duplicate()
	var health := float(player.get("max_health"))

	var stash: Dictionary = director.get("stash")
	for res: String in {"wood": 30, "stone": 12, "hide": 9, "goblin_ear": 4, "iron": 7, "dragon_scale": 5, "essence": 3}:
		stash[res] = {"wood": 30, "stone": 12, "hide": 9, "goblin_ear": 4, "iron": 7, "dragon_scale": 5, "essence": 3}[res]
	stash["gold"] = 100
	director.get("gear")[1] = ["iron_armor", "iron_legs", "iron_boots", "iron_gloves", "iron_helm", "dragon_helm", "leather_armor"]
	await create_timer(0.6).timeout
	var look: Dictionary = avatar.get("profile")["appearance"]
	_check(look["top"] == "dragao" or look["top"] == "ferro", "owned armor shows on the hero (%s)" % look["top"])
	_check(look["helm"] == "dragao" and look["feet"] == "ferro" and look["gloves"] == "ferro" and look["bottom"] == "ferro", "each slot wears its best piece")

	for slot_item: Array in [["helm", "iron_helm"], ["armor", "iron_armor"]]:
		director.rpc_id(1, "request_equip", slot_item[0], slot_item[1])
	await create_timer(0.5).timeout
	_check(int(director.call("set_pieces", 1).get("ferro", 0)) == 5, "five iron pieces count as a set")
	_check(is_equal_approx(float(player.get("max_health")) - health, 45.0 + 14 + 8 + 8 + 10 + 20), "pieces and set add health (%.0f)" % (float(player.get("max_health")) - health))

	bag.call("open_for", player, director)
	await create_timer(1.2).timeout
	await _shot(out, "mochila")
	var expand: Button = bag.get("_expand")
	_check(int(director.call("bag_slots")) == 24 and not expand.disabled, "24 slots and enough gold to expand")
	expand.pressed.emit()
	await _frames(5)
	_check(int(director.call("bag_slots")) == 32 and int(stash["gold"]) == 40, "expanding costs 60 gold and adds 8")

	# desvestir pela mochila
	bag.call("_show_strip", "helm")
	await _frames(3)
	(bag.get("_slots")["helm"]["buttons"][0] as Button).pressed.emit()
	await create_timer(0.5).timeout
	look = avatar.get("profile")["appearance"]
	_check(look["helm"] == bare["helm"], "taking the helm off shows the hair again")
	await _shot(out, "mochila_sem_elmo")
	bag.call("close_inventory")

	# mochila cheia não aceita material novo
	var filled := 0
	for res: String in preload("res://scripts/game/game_data.gd").RESOURCES:
		if not res in ["gold", "essence", "meat"] and director.call("bag_used") < director.call("bag_slots"):
			stash[res] = maxi(int(stash.get(res, 0)), 1)
	stash.erase("meat")
	_check(int(director.call("room_for", "meat")) == 0, "full bag refuses a new material")
	_check(int(director.call("room_for", "wood")) > 0 and int(director.call("room_for", "gold")) > 0, "but still stacks and takes gold")
	print("BACKPACK %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _shot(folder: String, name: String) -> void:
	if folder.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(count: int) -> void:
	for i in count:
		await process_frame
