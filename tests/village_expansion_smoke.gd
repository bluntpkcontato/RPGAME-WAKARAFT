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
	_check(root.get_node("NetworkManager").call("host_game", 47495, "VillageTest", {"class": "guardian"}) == OK, "Host enters world")
	await physics_frame
	var village := current_scene.find_child("Village", true, false) as Node3D
	_check(village != null, "Village exists")
	_check(village.find_child("forge_house", true, false) != null, "Tripo workshop is placed")
	_check(village.find_child("cottage_house", true, false) != null, "Tripo cottage is placed")
	var walls := village.find_children("VillageWall*", "", true, false)
	_check(walls.size() == 6, "Six wall runs close perimeter (%d)" % walls.size())
	_check(village.find_child("VillageBattlements", true, false) != null, "Battlements are instanced")
	var origin := village.to_global(Vector3(-39, 2, -8))
	var end := village.to_global(Vector3(-44, 2, -8))
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.collision_mask = 1
	var blocked: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(query)
	_check(not blocked.is_empty(), "West wall has collision")
	var open_a := village.to_global(Vector3(25, 2.2, 0.5))
	var open_b := village.to_global(Vector3(33, 2.2, 0.5))
	var gate_query := PhysicsRayQueryParameters3D.create(open_a, open_b)
	gate_query.collision_mask = 1
	var gate_hit: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(gate_query)
	_check(gate_hit.is_empty(), "East gate remains passable")
	var shop_query := PhysicsRayQueryParameters3D.create(village.to_global(Vector3(-28, 2.8, -8)), village.to_global(Vector3(-34, 2.8, -8)))
	shop_query.collision_mask = 1
	var shop_hit: Dictionary = current_scene.get_world_3d().direct_space_state.intersect_ray(shop_query)
	_check(shop_hit.is_empty(), "Workshop frontage remains open")
	var life := village.find_child("Life", true, false)
	var road: PackedVector3Array = life.call("path", Vector3(-20, 0, 2), Vector3(-28, 0, -8))
	_check(road.size() >= 2, "Residents have a path to the new houses")
	var guard := current_scene.find_child("WatchGuard0", true, false) as Node3D
	var figure: Node3D = guard.get("_visual")
	var mesh: MeshInstance3D = figure.get("_morph")
	_check(mesh != null and mesh.mesh.get_blend_shape_count() >= 5, "Guard has walk and attack poses")
	var raider: Node3D = director.call("_spawn_creature", "hood_raider", Vector3(75, 0, 160))
	var mob_visual: Node3D = raider.get("_sprite_visual")
	var mob_mesh: MeshInstance3D = mob_visual.get("_morph")
	_check(mob_mesh != null and mob_mesh.mesh.get_blend_shape_count() >= 5, "Raider has walk and attack poses")
	print("VILLAGE_EXPANSION %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)

func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1
