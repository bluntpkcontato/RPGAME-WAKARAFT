extends SceneTree
## World and character saving: autosave at dawn and when the room closes, the
## per-computer player id, renames, old name-keyed saves, and reopening.
##   godot --headless --path . --script res://tests/save_smoke.gd

const WorldSave = preload("res://scripts/game/world_save.gd")

var _failures := 0


func _initialize() -> void:
	await _run()
	print("SAVE ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var network := root.get_node("NetworkManager")
	var save := "user://save-smoke-%d.save" % OS.get_process_id()
	var temp := OS.get_environment("TEMP")
	if not temp.is_empty():
		save = temp.path_join(save.get_file())
	_expect(not bool(director.get("autosave")), "Test scripts never autosave over the real world")
	director.set("save_path", save)
	director.set("autosave", true)

	# The computer id: created once, kept, and validated.
	var uid: String = network.call("local_uid")
	_expect(uid.length() == 32 and uid == network.call("local_uid"), "Each computer keeps one player id")
	_expect(FileAccess.file_exists("user://player_id.cfg"), "The id lives in user://")
	_expect(network.call("_clean_uid", "../etc;rm") == "" and network.call("_clean_uid", "ABCDEF0123456789") == "abcdef0123456789", "Ids from the network are cleaned")

	hud.name_input.text = "Viajante"
	hud.port_input.text = "57437"
	hud.start_host()
	await _frames(7)
	var player := current_scene.get_node_or_null("Players/1") as Node3D
	_expect(player != null, "The host enters the game")
	if player == null:
		return
	_expect(network.call("player_uid", 1) == uid, "The host registers its own id")
	var info: Dictionary = network.call("get_player_info", 1)
	var key: String = director.call("_character_key", 1, info)
	_expect(key.contains(uid), "Characters are keyed by the computer id")
	var renamed := info.duplicate(true)
	renamed["name"] = "Outro Nome"
	_expect(director.call("_character_key", 1, renamed) == key, "Renaming keeps the same character")
	var other_class := info.duplicate(true)
	other_class["character"]["class"] = "druid" if info["character"]["class"] != "druid" else "ranger"
	_expect(director.call("_character_key", 1, other_class) != key, "Another class is another character")
	_expect(director.call("_character_key", 2, info) != key, "A second copy on the same computer gets its own character")

	# Progress to keep.
	director.get("gear")[1] = ["sharp_axe", "leather_armor"]
	director.get("stash")["wood"] = 17

	# Autosave at dawn.
	director.call("_enter_phase", "dawn")
	await _frames(2)
	var snapshot := WorldSave.read(save)
	_expect(not snapshot.is_empty(), "Dawn saves the world by itself")
	_expect(int(snapshot.get("stash", {}).get("wood", 0)) == 17, "The dawn save has the stash")
	var record: Dictionary = snapshot.get("characters", {}).get(key, {})
	_expect(record.get("gear", []) == ["sharp_axe", "leather_armor"], "The dawn save has the host's crafted gear")

	# Autosave when the room closes (the leave button).
	director.get("stash")["wood"] = 23
	hud.leave_button.pressed.emit()
	await _frames(5)
	snapshot = WorldSave.read(save)
	_expect(int(snapshot.get("stash", {}).get("wood", 0)) == 23, "Leaving the room saves the latest state")
	_expect(not bool(director.get("running")), "The room closed")

	# Reopen: the same character comes back with its gear.
	_expect(director.call("prepare_saved_world"), "The autosaved world can be reopened")
	hud.start_host()
	await _frames(9)
	_expect(int(director.get("stash").get("wood", 0)) == 23, "The reopened world keeps the stash")
	_expect(director.get("gear").get(1, []) == ["sharp_axe", "leather_armor"], "The host gets the same character back")
	network.call("leave_game")
	await _frames(5)

	# A world saved before ids (keyed by name) hands the character over once.
	var characters: Dictionary = director.get("_characters")
	characters.clear()
	var legacy: String = director.call("_legacy_key", 2, {"name": "Lia", "character": {"race": "elf", "class": "ranger"}})
	characters[legacy] = {"gear": ["stone_pick"], "pos": Vector3.ZERO}
	var new_key := "[\"uid\",\"0123456789abcdef\",\"elf\",\"ranger\"]"
	director.call("_adopt_legacy_character", new_key, 2, {"name": "Lia", "character": {"race": "elf", "class": "ranger"}})
	_expect(characters.has(new_key) and not characters.has(legacy), "Old name-keyed characters move to the player id")
	_expect(characters[new_key]["gear"] == ["stone_pick"], "The moved character keeps its gear")

	for path: String in [save, save + ".bak", save + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _expect(ok: bool, label: String) -> void:
	if ok:
		print("  ok  ", label)
	else:
		_failures += 1
		push_error("FAIL " + label)
		print("FAIL  ", label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
