extends SceneTree
## Litoral e cachoeira com plantas do bioma (fora de trilha, cais, água e casas)
## e o golem das runas (modelo, animação, fúria, desmoronar).
## godot --headless --path . --script res://tests/shore_falls_golem_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	print("  ", "ok  " if ok else "FAIL  ", label)
	if not ok:
		failures += 1


func _initialize() -> void:
	await _run()
	print("SHORE FALLS GOLEM ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	var temp := OS.get_environment("TEMP")
	if not temp.is_empty():
		director.set("save_path", temp.path_join("shore-smoke-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Praia"
	hud.port_input.text = "57473"
	hud.start_host()
	await frames(10)
	var wilds := get_first_node_in_group("wilds")
	var frontier := current_scene.get_node("Frontier")
	var batches: Dictionary = wilds.get("_batches")
	var coast := {}
	var falls := {}
	var bad: Array[String] = []
	for kind: String in batches:
		for chunk: Vector2i in batches[kind]:
			for frame: Transform3D in batches[kind][chunk]:
				var p := frame.origin
				var flat := Vector2(p.x, p.z)
				if p.z > 258.0:
					coast[kind] = int(coast.get(kind, 0)) + 1
					if WorldTerrain.QUAY.grow(4.0).has_point(flat):
						bad.append("%s no cais %s" % [kind, p])
					if p.z > WorldTerrain.coast_z(p.x) - 0.3 and kind != "lily":
						bad.append("%s no mar %s" % [kind, p])
					if WorldTerrain.is_water_walkway(p):
						bad.append("%s no píer %s" % [kind, p])
				elif Rect2(-96, -236, 100, 98).has_point(flat):
					falls[kind] = int(falls.get(kind, 0)) + 1
					if kind in ["lily", "lily_flower", "reed"]:
						continue
					var surface := WorldTerrain.water_surface_at(p)
					if not is_nan(surface) and WorldTerrain.height_at(p.x, p.z) < surface:
						bad.append("%s na água da cachoeira %s" % [kind, p])
					if p.x > -50.0 and p.x < -33.0 and p.z > -188.0 and p.z < -176.0:
						bad.append("%s na passagem atrás da queda %s" % [kind, p])
				else:
					continue
				if kind in ["lily", "lily_flower", "reed", "pebble", "shell", "starfish"]:
					continue
				if float(frontier.call("_distance_to_route", p)) < 1.6:
					bad.append("%s na trilha %s" % [kind, p])
				if p.z > 258.0 and float(wilds.call("_distance_to_harbor_road", p)) < 1.6:
					bad.append("%s na estrada do porto %s" % [kind, p])
	print("COAST ", coast)
	print("FALLS ", falls)
	var palms := int(coast.get("palm_a", 0)) + int(coast.get("palm_b", 0))
	check(palms >= 30, "Palmeiras ao longo de toda a costa (%d)" % palms)
	check(int(coast.get("grass_dune", 0)) > 800 and int(coast.get("shell", 0)) > 40 and int(coast.get("driftwood", 0)) > 5 and int(coast.get("beach_rock", 0)) > 20,
		"Capim de duna, conchas, madeira do mar e rochas na praia")
	var west := 0
	var east := 0
	for kind: String in ["palm_a", "palm_b", "beach_plant", "beach_plant_b"]:
		for chunk: Vector2i in batches[kind]:
			for frame: Transform3D in batches[kind][chunk]:
				if frame.origin.x < -60.0:
					west += 1
				elif frame.origin.x > 70.0:
					east += 1
	check(west > 20 and east > 20, "Plantas longe do porto, nos dois lados (oeste %d, leste %d)" % [west, east])
	check(int(falls.get("fern", 0)) > 150 and int(falls.get("moss_rock", 0)) > 20 and int(falls.get("reed", 0)) > 40, "Samambaias, pedras com musgo e juncos na cachoeira")
	var falls_trees := 0
	for kind: String in ["pine_a", "pine_b", "oak_a", "oak_c", "birch", "dead"]:
		falls_trees += int(falls.get(kind, 0))
	check(falls_trees >= 25, "Árvores do bioma em volta da cachoeira (%d)" % falls_trees)
	var flowers := 0
	for kind: String in falls:
		if kind.begins_with("flower_"):
			flowers += int(falls[kind])
	check(flowers > 60, "Flores na cachoeira (%d)" % flowers)
	check(bad.is_empty(), "Nada em trilha, cais, píer, mar ou água (%d erros) %s" % [bad.size(), str(bad.slice(0, 6))])
	var harvest: Dictionary = wilds.get("_harvestables")
	var palm_key := ""
	for key: String in harvest:
		if str(harvest[key]["kind"]) == "palm_a":
			palm_key = key
			break
	check(not palm_key.is_empty() and str(harvest[palm_key]["resource"]) == "wood", "Palmeiras dão madeira como as outras árvores")

	# --- Golem das runas ---
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	var arena := WorldTerrain.snap(Vector3(-70, 0, 150))
	player.global_position = arena + Vector3(0, 0.1, 0)
	var golem: Node3D = director.call("spawn_waystone_guardian", arena + Vector3(-1.5, 0, -4.5))
	golem.set_physics_process(false)      # sem isto ele já ataca e o brilho de repouso sai errado
	await frames(40)
	var model: Dictionary = golem.get("_model")
	check(model.has("runes") and model.has("orbit") and model.has("jaw") and (model["fists"] as Array).size() == 2, "Modelo novo: punhos, mandíbula e pedras rúnicas")
	var meshes := (golem.get("_model_root") as Node).find_children("*", "MeshInstance3D", true, false).size()
	check(meshes <= 84, "Peças juntadas por material (%d malhas)" % meshes)
	var region := Data.region_level(Vector2(golem.global_position.x - Data.VILLAGE_CENTER.x, golem.global_position.z - Data.VILLAGE_CENTER.z).length())
	check(int(golem.get("level")) == region and region > 1, "Nível da região (%d)" % region)
	var heart: StandardMaterial3D = model["heart"]
	var calm_glow := heart.emission_energy_multiplier
	# Preparo: as runas sobem até o golpe (IA parada para segurar o estado).
	golem.set_physics_process(false)
	golem.call("_rpc_telegraph", "circle", golem.global_position, 0.0, {"radius": 3.45, "recover": 1.15}, 1.2)
	golem.set("state", "windup")
	await create_timer(1.0).timeout
	var arm: Node3D = (model["arms"] as Array)[0]
	check(arm.rotation.x > 1.8, "Preparo do golpe de chão ergue os punhos (%.2f)" % arm.rotation.x)
	check(heart.emission_energy_multiplier > calm_glow + 1.5, "Runas acendem antes do golpe (%.2f -> %.2f)" % [calm_glow, heart.emission_energy_multiplier])
	golem.set("state", "recover")
	await create_timer(0.8).timeout
	check(heart.emission_energy_multiplier < calm_glow, "Na recuperação as runas apagam (janela de bater)")
	golem.set("state", "chase")
	golem.set_physics_process(true)
	var hp: float = golem.get("max_health")
	golem.call("take_damage", hp * 0.6, player)
	await frames(10)
	check(bool(golem.call("_sentinel_enraged")) and float(golem.get("_roar_hold")) > 0.0 and float(golem.get("_roar_t")) > 0.0, "Fúria: para e ruge")
	await create_timer(0.6).timeout
	check(heart.albedo_color.r > 0.9 and heart.albedo_color.g < 0.5, "Runas ficam vermelhas na fúria")
	golem.call("take_damage", hp * 2.0, player)
	await frames(4)
	var corpses := get_nodes_in_group("enemy_corpses")
	var crumbling := corpses.filter(func(c: Node) -> bool: return bool(c.get("_crumble")))
	check(crumbling.size() == 1 and (crumbling[0].get("_pieces") as Array).size() > 20, "Morte: o golem desmorona em pedras")
	await create_timer(2.1).timeout
	if crumbling.size() == 1 and is_instance_valid(crumbling[0]):
		var landed := 0
		for piece: Array in crumbling[0].get("_pieces"):
			if bool(piece[3]):
				landed += 1
		var total := (crumbling[0].get("_pieces") as Array).size()
		check(landed >= total * 0.8, "As pedras caem e assentam no chão (%d de %d)" % [landed, total])
	else:
		check(false, "O corpo ainda existe enquanto as pedras assentam")
	hud.leave_button.pressed.emit()
	await frames(3)


func frames(count: int) -> void:
	for i in count:
		await process_frame
