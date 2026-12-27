extends SceneTree
## Saque: o bicho morto deixa uma sacolinha; E pega tudo, F escolhe.
## Precisa de janela. Fotos opcionais:
##   godot --path . --script tests/loot_smoke.gd -- [pasta]

const GameData = preload("res://scripts/game/game_data.gd")
const Kit = preload("res://scripts/ui/ui_kit.gd")

var _failed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	await process_frame
	_check(root.get_node("NetworkManager").call("host_game", 57464, "LootQA", {"class":"guardian"}) == OK, "Host starts")
	await _frames(12)
	var player := current_scene.get_node("Players/1") as Node3D
	player.global_position = Vector3(-8, 0.05, 12)
	for icon: String in ["essence", "stone", "raw_fish", "honey"]:
		_check(not Kit.resource_icon_path(icon).is_empty(), "painted icon for %s" % icon)
	var at := Vector3(-8, 0.05, 10.8)
	var loot: Node = director.get("loot")
	var menu: Node = current_scene.find_child("LootMenu", true, false)
	var out := args[0] if args.size() > 0 else ""

	# E pega tudo
	var before: Dictionary = (director.get("stash") as Dictionary).duplicate()
	await _kill(director, "wolf", at)
	var bags: Dictionary = loot.get("bags")
	_check(bags.size() == 1, "wolf leaves one bag (%d)" % bags.size())
	_check(int(director.get("stash").get("hide", 0)) == int(before.get("hide", 0)), "nothing reaches the stash before pickup")
	await create_timer(0.8).timeout
	player.global_position = Vector3(-6.6, 0.05, 11.4)
	await create_timer(0.6).timeout
	await _shot(out, "sacolinha")
	await _tap(KEY_E)
	await create_timer(0.2).timeout
	var stash: Dictionary = director.get("stash")
	for res: String in ["gold", "hide", "essence"]:
		_check(int(stash.get(res, 0)) > int(before.get(res, 0)), "E takes %s" % res)
	_check((loot.get("bags") as Dictionary).is_empty(), "empty bag is gone")

	# F escolhe item por item
	await create_timer(0.6).timeout
	before = stash.duplicate()
	await _kill(director, "goblin", at)
	for bag: Dictionary in (loot.get("bags") as Dictionary).values():   # a orelha agora é sorteio
		bag["loot"]["goblin_ear"] = 1
	await create_timer(0.8).timeout
	await _tap(KEY_V)
	await create_timer(0.3).timeout
	_check(bool(menu.get("active")), "V opens the chooser")
	await _shot(out, "escolha")
	var button := menu.find_child("goblin_ear", true, false) as Button
	_check(button != null, "chooser lists the ear")
	if button != null:
		button.pressed.emit()
	await create_timer(0.3).timeout
	stash = director.get("stash")
	_check(int(stash.get("goblin_ear", 0)) > int(before.get("goblin_ear", 0)), "clicking takes only that item")
	_check(int(stash.get("gold", 0)) == int(before.get("gold", 0)), "gold stays in the bag")
	await _tap(KEY_V)
	await create_timer(0.6).timeout
	_check(not bool(menu.get("active")) and (loot.get("bags") as Dictionary).size() == 1, "F closes and the bag stays")
	await _tap(KEY_E)
	await create_timer(0.3).timeout
	_check((loot.get("bags") as Dictionary).is_empty(), "E then empties it")

	# longe demais não pega; tempo esgotado some
	await _kill(director, "goblin", at + Vector3(12, 0, 0))
	var id: int = (loot.get("bags") as Dictionary).keys()[0]
	loot.call("take", id)
	await _frames(3)
	_check((loot.get("bags") as Dictionary).has(id), "too far to take")
	var saved: Array = loot.call("snapshot")
	loot.call("reset")
	loot.call("restore", saved)
	_check((loot.get("bags") as Dictionary).size() == 1, "bags survive save and load")
	for bag: Dictionary in (loot.get("bags") as Dictionary).values():
		bag["left"] = 0.01
	await create_timer(0.3).timeout
	_check((loot.get("bags") as Dictionary).is_empty(), "old bags vanish")
	var needs: Dictionary = director.get("survival").call("status", 1)
	needs["health_potion"] = GameData.POTION_CAP - 1
	loot.call("begin")
	loot.call("add_item", "health_potion", 3)
	loot.call("end", player.global_position + Vector3.UP * 3.0)
	id = loot.get("bags").keys()[0]
	loot.call("take", id, "health_potion")
	loot.call("take", id, "health_potion")
	_check(needs.health_potion == GameData.POTION_CAP and loot.get("bags")[id].items.health_potion == 2, "Overflow stays after repeated pickup")
	_check(absf(loot.get("bags")[id].pos.y - WorldTerrain.snap(player.global_position).y) < 0.04, "Flying drop grounded")
	print("LOOT %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _kill(director: Node, kind: String, at: Vector3) -> void:
	var enemy: Node3D = director.call("_spawn_creature", kind, at)
	await _frames(2)
	director.call("enemy_killed", enemy)
	enemy.queue_free()
	await _frames(3)


func _tap(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await create_timer(0.12).timeout
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(2)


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
