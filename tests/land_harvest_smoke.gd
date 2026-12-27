extends SceneTree
## Todo mundo tem o que colher, no lugar certo e alcançável; colher rende, esgota, rebrota e fica salvo.
##   -- [pasta para fotos]
const Desert = preload("res://scripts/world/desert_map.gd")
## Mundo novo entra aqui: o mínimo de cada material.
const WANT := {
	"ermo": {"wood": 20, "stone": 10, "fiber": 4, "mushroom": 30, "fruit": 6, "honey": 6},
	"neve": {"wood": 300, "stone": 40, "fiber": 20, "mushroom": 24, "fruit": 28, "copper": 3, "iron": 3},
	"deserto": {"wood": 36, "stone": 30, "fiber": 20, "mushroom": 14, "fruit": 28, "copper": 4, "iron": 4, "crystal": 4},
}
var failed := false


func _initialize() -> void:
	create_timer(100).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Variant = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Colheita"
	hud.port_input.text = "57961"
	hud.start_host()
	var players := current_scene.get_node("Players")
	for i in 600:
		await physics_frame
		if players.get_child_count() == 1:
			break
	var hero: Variant = players.get_child(0)
	hero.immortal = true
	var wilds: Node = get_first_node_in_group("wilds")
	var count := {}
	var sample := {}
	var keys := {}
	for node: Node in get_nodes_in_group("resource_nodes"):
		var realm := WorldTerrain.realm((node as Node3D).global_position)
		var res := str(node.get("resource"))
		var id := realm + "/" + res
		count[id] = int(count.get(id, 0)) + 1
		if not sample.has(id):
			sample[id] = []
		sample[id].append(node)
		check(not keys.has(node.state_key()), "nome repetido " + node.state_key()) if keys.has(node.state_key()) else keys.set(node.state_key(), 1)
	var wild := {}
	for key: String in wilds.get("_harvestables"):
		var entry: Dictionary = wilds.get("_harvestables")[key]
		var id := WorldTerrain.realm(entry["pos"]) + "/" + str(entry["resource"])
		count[id] = int(count.get(id, 0)) + 1
		if not wild.has(id):
			wild[id] = []
		wild[id].append(entry)
	for realm: String in WANT:
		for res: String in WANT[realm]:
			var id := realm + "/" + res
			check(int(count.get(id, 0)) >= int(WANT[realm][res]), "%s: %d" % [id, int(count.get(id, 0))])
	# nada nasce dentro de outra coisa
	var space: PhysicsDirectSpaceState3D = hero.get_world_3d().direct_space_state
	var probe := PhysicsShapeQueryParameters3D.new()
	var ball := CylinderShape3D.new()
	ball.height = 1.0
	probe.shape = ball
	probe.collision_mask = 1
	var clash := 0
	for id: String in sample:
		if id.begins_with("ermo"):
			continue
		for node: Node3D in sample[id]:
			ball.radius = (node.get("_collider").shape as Shape3D).get("radius")
			probe.transform = Transform3D(Basis(), node.global_position + Vector3.UP * 1.0)
			for hit: Dictionary in space.intersect_shape(probe, 12):
				if hit["collider"].get_meta("resource_node", null) != node and not WorldTerrain.is_relief(hit["collider"]) and hit["collider"] != hero:
					clash += 1
					print("  DENTRO ", node.name, " ", node.global_position.snapped(Vector3.ONE * .1), " de ", hit["collider"].get_parent().name, "/", hit["collider"].name)
	check(clash == 0, "nada dentro de nada (%d)" % clash)
	# colhe um de cada, na neve e no deserto
	for id: String in sample:
		var res := id.get_slice("/", 1)
		if id.begins_with("ermo") or res in ["iron", "copper", "crystal"]:
			continue
		var node: Node3D = sample[id][1]
		hero.global_position = WorldTerrain.snap(node.global_position + Vector3(1.2, 0, 0), .1)
		await physics_frame
		var before := int(director.stash.get(res, 0))
		check(not node.interaction_info(hero).is_empty(), id + " oferece: " + str(node.interaction_info(hero).get("text", "")))
		for i in int(node.max_hits):
			node.rpc_id(1, "request_harvest")
			await physics_frame
		check(int(director.stash.get(res, 0)) > before and node.depleted, id + " rende e esgota")
		node.regrow()
		check(not node.depleted, id + " rebrota")
	for id: String in ["neve/wood", "neve/stone"]:
		var entry: Dictionary = wild[id][7]
		var res := id.get_slice("/", 1)
		hero.global_position = WorldTerrain.snap(entry["pos"] + Vector3(float(entry["radius"]) - .5, 0, 0), .1)
		await physics_frame
		var mine: Dictionary = wilds.nearest_harvestable(entry["pos"])
		check(not mine.is_empty(), id + " ao alcance")
		var before := int(director.stash.get(res, 0))
		for i in int(entry["max_hits"]):
			wilds.rpc_id(1, "request_wild_harvest", entry["key"])
			await physics_frame
		check(int(director.stash.get(res, 0)) > before and entry["depleted"], id + " cai e rende")
		check(entry["key"] in wilds.depleted_keys(), id + " fica salvo")
		wilds.regrow_all()
		var where: Transform3D = entry["mm"].get_instance_transform(entry["idx"])
		check(not entry["depleted"] and (DisplayServer.get_name() == "headless" or where.origin.is_equal_approx((entry["frame"] as Transform3D).origin)), id + " volta para o mesmo lugar")
	var args := OS.get_cmdline_user_args()
	for id: String in (sample if not args.is_empty() else {}):
		if id.begins_with("ermo"):
			continue
		hero.global_position = WorldTerrain.snap(sample[id][2].global_position + Vector3(1.5, 0, 0), .1)
		for i in 45:
			await physics_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/colhe_%s.png" % [args[0], id.replace("/", "_")])
	print("LAND HARVEST ", "FAIL" if failed else "PASS")
	quit(int(failed))
