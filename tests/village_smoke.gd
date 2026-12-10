extends SceneTree
## Village checks: the west expansion is walkable, the smith and the peddler
## act as crafting stations, and Caramelo follows whoever calls him.
##   godot --headless --path . --script tests/village_smoke.gd

const GameData = preload("res://scripts/game/game_data.gd")

var _failed := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Runa"
	hud.port_input.text = "57463"
	hud.start_host()
	await _frames(12)
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("running", true)
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var village := current_scene.get_node_or_null("Frontier/Village") as Node3D
	_check(village != null, "village is built")
	if village == null:
		_finish()
		return
	var smith := village.get_node_or_null("Npc_blacksmith") as Node3D
	var peddler := village.get_node_or_null("Npc_merchant") as Node3D
	var dog := village.get_node_or_null("Dog") as Node3D
	_check(smith != null and peddler != null and dog != null, "smith, peddler and dog are in the village")
	_check(GameData.in_world(Vector2(-232, 4)), "the west strip is inside the world")
	_check(not bool(director.call("near_craft_station", Vector3(-196, 0, -40), "forge")), "no forge away from the smith")
	if smith != null:
		var by_smith := smith.global_position + Vector3(1.2, 0, 0)
		_check(bool(director.call("near_craft_station", by_smith, "forge")), "the smith works as a forge")
		_check(bool(director.call("near_craft_station", by_smith, "workbench")), "the smith works as a workbench")
		_check(not bool(director.call("near_craft_station", by_smith, "alchemy")), "the smith brews no potions")
		var info: Dictionary = smith.call("interaction_info", player)
		_check(info.get("kind", "") == "craft" and info.get("station", "") == "forge", "talking to the smith opens the forge")
		var problem := str(director.call("craft_problem", 1, "iron_armor", by_smith))
		_check(not problem.contains("forja"), "forge recipes are allowed by the smith (%s)" % problem)
	if peddler != null:
		var by_peddler := peddler.global_position + Vector3(1.2, 0, 0)
		_check(bool(director.call("near_craft_station", by_peddler, "alchemy")), "the peddler brews potions")
	if dog != null:
		player.global_position = dog.global_position + Vector3(1.5, 0.05, 0)
		await _frames(4)
		dog.call("request_use")
		await _frames(2)
		_check(int(dog.get("follow_peer")) == 1, "Caramelo follows the player who called him")
		player.global_position = dog.global_position + Vector3(14, 0.05, 0)
		await _frames(420)
		var gap := Vector2(dog.global_position.x - player.global_position.x, dog.global_position.z - player.global_position.z).length()
		_check(gap < 4.0, "Caramelo catches up (gap %.1f m)" % gap)
		dog.call("request_use")
		await _frames(2)
		_check(int(dog.get("follow_peer")) == 0, "Caramelo goes home when told")
	_finish()


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _finish() -> void:
	print("VILLAGE %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
