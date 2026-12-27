extends SceneTree

var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(120).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	await process_frame
	var net := root.get_node("NetworkManager")
	_check(net.call("host_game", 47493, "WatchTest", {"class": "guardian"}) == OK, "Host starts")
	await process_frame
	_check(current_scene.get_node_or_null("Players/1") != null, "Player enters world")
	var post := current_scene.get_node("WatchPost")
	current_scene.get_node("Players/1").global_position = post.global_position + Vector3(0, 1, 3)
	await create_timer(0.3).timeout
	_check(post.get_node("Rovan").get("quest_id") == "watch_supplies", "Quartermaster offers supplies quest")
	director.set("phase", "day")
	var guard := post.get_node("WatchGuard0") as Node3D
	var origin := guard.position
	await create_timer(1.0).timeout
	_check(guard.position.distance_to(origin) > 0.1, "Guard moves on daytime patrol")
	director.set("phase", "night")
	await physics_frame
	await physics_frame
	_check(guard.get("route") == guard.get("night_route"), "Night shift switches route")
	director.set("phase", "day")
	await physics_frame
	await physics_frame
	_check(guard.get("route") == guard.get("day_route"), "Day shift restores route")
	var quests: Node = director.get("quests")
	quests.call("restore", {})
	var stash: Dictionary = director.get("stash")
	stash["stolen_supplies"] = 0
	stash["goblin_fang"] = 0
	quests.call("side_quest_talk", "watch_supplies", director, post.position)
	quests.call("side_quest_talk", "watch_supplies", director, post.position)
	_check(quests.get("side_quest_stage").get("watch_supplies") == 1, "Missing supplies block completion")
	_check(not post.get_node("RestoredSupplies").visible, "Post starts without reserves")
	stash["stolen_supplies"] = 2
	stash["goblin_fang"] = 3
	var gold := int(stash.get("gold", 0))
	quests.call("side_quest_talk", "watch_supplies", director, post.position)
	_check(stash["goblin_fang"] == 0 and stash["stolen_supplies"] == 0, "Delivery consumes required supplies")
	_check(int(stash.get("gold", 0)) == gold + 120, "Delivery rewards gold")
	_check(post.get_node("RestoredSupplies").visible, "Delivery visibly restores reserves")
	quests.call("side_quest_talk", "watch_supplies", director, post.position)
	_check(int(stash.get("gold", 0)) == gold + 120, "Reward cannot be repeated")
	var saved: Dictionary = quests.call("snapshot").duplicate(true)
	quests.call("restore", {})
	_check(not post.get_node("RestoredSupplies").visible, "Reset clears reserves")
	quests.call("restore", saved)
	_check(post.get_node("RestoredSupplies").visible, "Loaded quest restores reserves")
	print("WATCH_POST %s" % ("PASS" if failed == 0 else "FAIL"))
	quit(0 if failed == 0 else 1)

func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failed += 1
