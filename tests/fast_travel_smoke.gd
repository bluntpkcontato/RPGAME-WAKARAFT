extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	create_timer(120).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var net := root.get_node("NetworkManager")
	_check(net.call("host_game", 47494, "TravelTest", {"class": "guardian"}) == OK, "Host starts")
	var player := current_scene.get_node("Players/1") as Node3D
	var travel: Node = director.get("fast_travel")
	var village := current_scene.get_node("TravelStone_village") as Node3D
	var caravan := current_scene.get_node("TravelStone_caravan") as Node3D
	var residents: Array = []
	for node: Node in current_scene.get_children():
		if node.get_script() != null and str(node.get_script().resource_path).ends_with("route_villager.gd"):
			residents.append(node)
	_check(residents.size() == 4, "Four route residents spawned")
	var resident: Node3D = residents[0]
	player.global_position = resident.global_position + Vector3(1, 0, 0)
	var before := resident.global_position
	await create_timer(8.0).timeout   # espera 4,5 s antes de andar
	_check(resident.global_position.distance_to(before) > 0.3, "Caravan resident follows daily route")
	_check(travel.call("snapshot").is_empty(), "All waystones start undiscovered")
	player.global_position = village.global_position + Vector3(1, 0, 0)
	travel.call("activate", "village", 1)
	_check(travel.get("unlocked").has("village"), "Village discovered")
	player.global_position = caravan.global_position + Vector3(1, 0, 0)
	travel.call("activate", "caravan", 1)
	_check(travel.get("unlocked").has("caravan"), "Caravan discovered")
	var menu: Control = get_nodes_in_group("fast_travel_menu")[0]
	travel.call("_open_menu", "caravan")
	_check(menu.visible and menu.find_children("*", "Button", true, false).size() >= 2, "Travel menu lists discovered destination")
	menu.call("close_menu")
	for enemy: Node in get_nodes_in_group("enemies"):
		enemy.queue_free()
	await process_frame
	travel.call("request_travel", "caravan", "village")
	_check(player.global_position.distance_to(village.global_position) < 5.0, "Travel reaches village")
	var saved: Array = travel.call("snapshot")
	travel.call("restore", [])
	_check(travel.call("snapshot").is_empty(), "Reset clears discoveries")
	travel.call("restore", saved)
	_check(travel.get("unlocked").has("caravan"), "Save restores discoveries")
	player.global_position = caravan.global_position + Vector3(1, 0, 0)
	travel.call("request_travel", "caravan", "watch")
	_check(player.global_position.distance_to(caravan.global_position) < 4.0, "Undiscovered destination blocked")
	var apple_tree := current_scene.get_node("Orchard_apple") as Node3D
	player.global_position = apple_tree.global_position + Vector3(1, 0, 0)
	var stash: Dictionary = director.get("stash")
	var apples := int(stash.get("fruit", 0))
	apple_tree.call("request_pick")
	_check(int(stash.get("fruit", 0)) == apples + 2, "Apple tree yields edible apples")
	apple_tree.call("request_pick")
	_check(int(stash.get("fruit", 0)) == apples + 2, "Fruit tree respects harvest cooldown")
	var raider: Node3D = director.call("_spawn_creature", "hood_raider", Vector3(75, 0, 160))
	_check(raider != null and raider.get("_sprite_visual") != null, "Hooded raider spawns with 3D visual")
	var king_walk := current_scene.find_child("KingCourtWalk", true, false) as Node3D
	_check(king_walk != null and king_walk.visible, "King appears on daytime courtyard route")
	var wagon := current_scene.get_node("OrchardWagon") as Node3D
	var wagon_mesh: MeshInstance3D = wagon.get("_morph")
	_check(wagon_mesh != null and wagon_mesh.mesh.get_blend_shape_count() >= 4, "Wagon has wheel and hoof animation shapes")
	var wagon_before := wagon.global_position
	await create_timer(8.0).timeout
	_check(wagon.global_position.distance_to(wagon_before) > 1.0, "Wagon follows road during day")
	print("FAST_TRAVEL %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1
