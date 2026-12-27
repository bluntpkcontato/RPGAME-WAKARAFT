extends SceneTree
## Ferreiro: falar abre as missÃµes, acompanhar mostra o que falta, forjar gasta
## o material. Precisa de janela:
##   godot --path . --script res://tests/smith_smoke.gd -- [pasta das fotos]

var _failed := 0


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
	_check(root.get_node("NetworkManager").call("host_game", 47468, "SmithQA", {"class":"guardian","appearance":preload("res://scripts/player/hero_appearance.gd").defaults()}) == OK, "host")
	await _frames(12)
	var journal: Variant = current_scene.find_child("QuestJournal", true, false)
	var player := current_scene.get_node("Players/1") as Node3D
	var smith := current_scene.find_child("Npc_blacksmith", true, false) as Node3D
	var menu: Node = current_scene.find_child("SmithMenu", true, false)
	var game_hud := current_scene.find_child("GameHud", true, false)

	_check(str(director.call("craft_problem", 1, "leather_legs", player.global_position + Vector3(40, 0, 0))).contains("ferreiro"), "armor is only forged by the smith")
	player.global_position = smith.global_position + Vector3(1.3, 0.05, 0.4)
	await create_timer(0.8).timeout
	await _hold(KEY_E, 0.6)
	_check(journal.active and not menu.get("active"), "E opens conversation before shop")
	if journal.active:
		for button in journal._list.get_children():
			if button.text.begins_with("Forjar"):
				button.pressed.emit()
				break
	_check(bool(menu.get("active")), "talking to the smith opens the quests")

	var stash: Dictionary = director.get("stash")
	stash["dragon_scale"] = 3
	stash["gold"] = 40
	menu.call("show_set", "dragao")
	menu.call("select", "dragon_helm")
	menu.call("toggle_track")
	await create_timer(0.4).timeout
	await _shot(out, "ferreiro")
	var quest: Label = game_hud.get("_current_objective")
	_check(quest.text.contains("3/5") and quest.text.contains("40/200"), "tracked quest shows what is missing (%s)" % quest.text)
	menu.call("close")
	await create_timer(0.4).timeout
	await _shot(out, "missao_na_tela")

	var xp_needed := 0
	for level in range(1, 8):
		xp_needed += preload("res://scripts/game/talents.gd").xp_to_next(level)
	director.call("grant_xp", xp_needed)
	_check(str(director.call("craft_problem", 1, "dragon_helm", smith.global_position)).contains("Dragão Vermelho"), "dragon recipe is locked until the dragon falls")
	director.get("quests").call("on_kill", "red_dragon", player.global_position)
	stash["dragon_scale"] = 5
	stash["gold"] = 250
	await create_timer(0.6).timeout
	_check(quest.text.contains("Volte"), "quest says it is ready")
	_check((smith.get("_mark") as Label3D).visible, "smith shows the ! mark")
	await _hold(KEY_E, 0.6)
	_check(journal.active and not menu.get("active"), "E opens conversation before shop")
	if journal.active:
		for button in journal._list.get_children():
			if button.text.begins_with("Forjar"):
				button.pressed.emit()
				break
	menu.call("select", "dragon_helm")
	await _frames(4)
	(menu.get("_forge") as Button).pressed.emit()
	await create_timer(0.6).timeout
	_check(director.call("has_gear", 1, "dragon_helm"), "forging gives the helm")
	_check(int(stash["dragon_scale"]) == 0 and int(stash["gold"]) == 50, "and spends 5 scales and 200 gold")
	_check(str(menu.get("tracked")) == "" and not str(journal.followed.get("id", "")).begins_with("forge:"), "finished quest leaves the screen")
	_check(str((player.get("avatar") as Node).get("profile").get("appearance", {}).get("helm", "")) == "dragao", "the helm is on the hero")

	(menu.find_child("Bench", true, false) as Button).pressed.emit()
	await _frames(6)
	var craft: Node = current_scene.find_child("CraftMenu", true, false)
	_check(craft != null and bool(craft.get("active")) and not bool(menu.get("active")), "the bench button opens forge and workbench")
	craft.call("set_open", false)
	root.get_node("NetworkManager").call("leave_game", "")
	await _frames(6)
	print("SMITH %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _hold(code: Key, seconds: float) -> void:
	Input.action_press("interact")
	await create_timer(seconds).timeout
	Input.action_release("interact")
	await _frames(3)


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
