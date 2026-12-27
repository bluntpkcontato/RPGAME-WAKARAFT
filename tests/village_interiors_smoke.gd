extends SceneTree
## Verifies the Village upgrade: Ermo Church (enterable, bell tower cutaway,
## altar heal/mana blessing, Father Mateus, lore stone) and the 4 enterable
## buildings (Taverna, ElderLibrary, Quartel, Mercado).
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script tests/village_interiors_smoke.gd

var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	create_timer(120).timeout.connect(func(): quit(2))
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	_check(root.get_node("NetworkManager").call("host_game", 47741, "ChurchTest", {"class": "guardian"}) == OK, "Host enters world")
	await _frames(10)
	director.set("running", true)

	var village := current_scene.find_child("Village", true, false) as Node3D
	var interiors := village.find_child("VillageInteriors", true, false) as Node3D if village != null else null
	var player := current_scene.get_node_or_null("Players/1") as CharacterBody3D
	_check(village != null and interiors != null and player != null, "Village, VillageInteriors and Player exist")
	if village == null or interiors == null or player == null:
		_finish()
		return

	var space: PhysicsDirectSpaceState3D = current_scene.get_world_3d().direct_space_state

	# 1) All 5 enterable buildings: doorway open, walls solid, Casca toggles on enter/exit.
	var rooms := [
		# [node_name, outside_local, inside_local, wall_a_local, wall_b_local]
		["ErmoChurch", Vector3(-19.0, 0, 28.0), Vector3(-25.0, 0, 28.0), Vector3(-27.0, 1.4, 24.5), Vector3(-27.0, 1.4, 21.5)],
		["Taverna_Enterable", Vector3(0.0, 0, -11.0), Vector3(0.0, 0, -16.0), Vector3(-3.0, 1.4, -16.0), Vector3(-5.5, 1.4, -16.0)],
		["ElderLibrary", Vector3(-13.0, 0, -7.2), Vector3(-13.0, 0, -12.0), Vector3(-13.0, 1.4, -14.0), Vector3(-13.0, 1.4, -16.5)],
		["Quartel_Enterable", Vector3(0.0, 0, -22.2), Vector3(0.0, 0, -25.2), Vector3(-3.0, 1.4, -27.0), Vector3(-5.5, 1.4, -27.0)],
		["Mercado_Enterable", Vector3(14.0, 0, 8.2), Vector3(14.0, 0, 12.2), Vector3(14.0, 1.4, 15.0), Vector3(14.0, 1.4, 17.5)],
	]
	for spec: Array in rooms:
		var rname: String = spec[0]
		var room := interiors.get_node_or_null(rname) as Node3D
		var shell := room.get_node_or_null("Casca") as Node3D if room != null else null
		_check(room != null and shell != null, "%s and Casca exist" % rname)
		if room == null or shell == null:
			continue
		# Horizontal ray through open doorway must be clear.
		var out_p := village.to_global((spec[1] as Vector3) + Vector3(0, 1.2, 0))
		var in_p := village.to_global((spec[2] as Vector3) + Vector3(0, 1.2, 0))
		var q_door := PhysicsRayQueryParameters3D.create(out_p, in_p)
		q_door.collision_mask = 1
		var hit_door: Dictionary = space.intersect_ray(q_door)
		_check(hit_door.is_empty(), "%s doorway is passable (hit=%s)" % [rname, str(hit_door.get("collider", "none"))])

		# Wall ray must collide.
		var q_wall := PhysicsRayQueryParameters3D.create(village.to_global(spec[3]), village.to_global(spec[4]))
		q_wall.collision_mask = 1
		_check(not space.intersect_ray(q_wall).is_empty(), "%s exterior wall is solid" % rname)

		# Cutaway shell toggles cleanly as the local player enters & exits.
		player.global_position = village.to_global(spec[1]) + Vector3(0, 0.1, 0)
		await _frames(4)
		_check(shell.visible, "%s Casca visible when outside" % rname)
		player.global_position = village.to_global(spec[2]) + Vector3(0, 0.1, 0)
		await _frames(4)
		_check(not shell.visible, "%s Casca hides when player enters" % rname)
		player.global_position = village.to_global(spec[1]) + Vector3(0, 0.1, 0)
		await _frames(4)
		_check(shell.visible, "%s Casca reappears on exit" % rname)

	# 2) Church Altar restores damaged HP & Mana!
	var church := interiors.get_node_or_null("ErmoChurch") as Node3D
	var altar := church.get_node_or_null("ChurchAltar") as Node3D if church != null else null
	_check(altar != null, "ChurchAltar exists inside ErmoChurch")
	if altar != null:
		player.global_position = village.to_global(Vector3(-29.8, 0.1, 28.0))
		await _frames(4)
		var info: Dictionary = altar.call("interaction_info", player)
		_check(info.get("kind", "") == "church_altar" and bool(info.get("ok", false)), "ChurchAltar interaction_info valid (%s)" % str(info))
		_check(float(altar.call("distance_to", player.global_position)) <= float(altar.call("interaction_radius")), "Player stands within ChurchAltar radius")
		player.set("health", 32.0)
		player.set("mana", 9.0)
		altar.rpc_id(1, "request_use")
		await _frames(6)
		_check(is_equal_approx(float(player.get("health")), float(player.get("max_health"))), "ChurchAltar restores health to max (%.1f / %.1f)" % [float(player.get("health")), float(player.get("max_health"))])
		_check(is_equal_approx(float(player.get("mana")), float(player.get("max_mana"))), "ChurchAltar restores mana to max (%.1f / %.1f)" % [float(player.get("mana")), float(player.get("max_mana"))])

	# 3) Interior NPCs & Village Polish & Churchyard.
	_check(interiors.get_node_or_null("Churchyard") != null, "Churchyard garden exists")
	_check(interiors.get_node_or_null("VillagePolish") != null, "VillagePolish pergola & signs exist")
	for npc_name: String in ["PadreMateus", "TaverneiraMarta", "AnciaoOswaldo", "BoticariaBeatriz"]:
		var npc := interiors.get_node_or_null(npc_name) as Node3D
		_check(npc != null and npc.is_in_group("interactable"), "Interior NPC %s exists and is interactable" % npc_name)

	# 4) Cobblestone A* road reaches the Church entrance.
	var life := village.find_child("Life", true, false)
	var church_road: PackedVector3Array = life.call("path", Vector3(-1, 0, 0.5), Vector3(-19.5, 0, 28.0))
	_check(church_road.size() >= 2, "A* road reaches Ermo Church entrance (%d pts)" % church_road.size())

	# 5) Churchyard lore plaque exists and has clear approaches.
	var lore := current_scene.find_child("Lore_village_church_stone", true, false) as Node3D
	_check(lore != null, "Lore_village_church_stone exists")
	if lore != null:
		var blocked_dirs := 0
		for k in 8:
			var a := TAU * float(k) / 8.0
			var from_p := lore.global_position + Vector3(cos(a) * 1.4, 1.0, sin(a) * 1.4)
			var to_p := lore.global_position + Vector3(cos(a) * 0.4, 1.0, sin(a) * 0.4)
			var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
			q.collision_mask = 1
			if not space.intersect_ray(q).is_empty():
				blocked_dirs += 1
		_check(blocked_dirs == 0, "Lore_village_church_stone clear from all 8 sides (blocked=%d)" % blocked_dirs)

	# 6) No outskirt tree inside Church or Churchyard!
	var bad_trees := 0
	for child: Node in village.get_children():
		if child.name.begins_with("VillageTree_") and child is Node3D:
			var lp: Vector3 = (child as Node3D).position
			if lp.x > -40.5 and lp.x < -19.0 and lp.z > 21.0 and lp.z < 35.5:
				bad_trees += 1
	_check(bad_trees == 0, "No outskirt trees inside Church or Churchyard (%d)" % bad_trees)

	_finish()


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL ") + what)
	if not ok:
		_failed += 1


func _finish() -> void:
	print("VILLAGE_INTERIORS %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
