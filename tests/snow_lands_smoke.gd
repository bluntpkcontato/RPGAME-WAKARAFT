extends SceneTree
## Terras Nevadas: ida e volta pela Passagem Gélida, trilhas sem obstáculo, gelo e água,
## queda e salvamento na região certa, e nenhum bicho do Ermo por lá.
##   godot --headless --path . --script res://tests/snow_lands_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
const SnowMap = preload("res://scripts/world/snow_map.gd")
const Footprints = preload("res://scripts/world/footprints.gd")
var _failures := 0


func _initialize() -> void:
	await _run()
	print("SNOW_LANDS ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _expect(ok: bool, what: String) -> void:
	print("  ok  " if ok else "  FALHOU  ", what)
	if not ok:
		_failures += 1


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("character_save_enabled", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("snow-lands-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Explorador"
	hud.port_input.text = str(47100 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 12:
		await physics_frame
	var player := current_scene.get_node("Players/1") as CharacterBody3D

	# Cada morador abre seu próprio contato; uma vitória antiga já vale para Torvak.
	var quests: Node = director.get("quests")
	for id: String in preload("res://scripts/game/snow_people.gd").PEOPLE:
		var npc := current_scene.find_child("Npc_" + id, true, false)
		_expect(npc != null and npc.is_in_group("journal_contacts") and npc.get_meta("contact") == id and id in quests.call("contact_ids", id), "Contato da neve: " + id)
	quests.get("kills")["frost_dragon"] = 1
	quests.call("side_quest_talk", "snow_chief", director, player.global_position)
	_expect(quests.call("side_quest_marker_state", "snow_chief", director) == "ready", "Torvak reconhece abate anterior")
	quests.call("side_quest_talk", "snow_chief", director, player.global_position)
	_expect(quests.call("side_quest_marker_state", "snow_chief", director) == "done", "Torvak recebe a notícia")

	var contacts := {}
	for contact: Node3D in get_nodes_in_group("journal_contacts"):
		contacts[contact.get_meta("contact")] = contact
	for route: Array in [["harbor_nets", "mount_water"], ["snow_owl", "mount_flight"], ["harbor_nets", "mount_water"], ["snow_hunter", "mount_night"]]:
		var source: String = route[0]
		var id: String = route[1]
		player.global_position = contacts[source].global_position
		quests.call("request_journal", "accept", id, source)
		if id == "mount_water" and quests.call("stage_of", "mount_flight", director) != 3:
			_expect(quests.call("stage_of", id, director) == 0, "Iara aguarda a missão do gelo")
			continue
		var spec: Dictionary = preload("res://scripts/game/quests.gd").SIDE_QUESTS[id]
		for resource: String in spec.need:
			director.get("stash")[resource] = spec.need[resource]
		_expect(quests.call("stage_of", id, director) == 2, "Entrega disponível: " + id)
		quests.call("request_journal", "deliver", id, source)
		_expect(quests.call("stage_of", id, director) == 3 and spec.mount in director.get("pets").call("owned", 1), "Montaria recebida: " + id)

	# Ida: selo fechado não leva; aberto leva.
	var gate := get_first_node_in_group("north_pass_gate") as Node3D
	player.global_position = WorldTerrain.snap(Vector3(28, 0, -209), 0.1)
	gate.call("request_use")
	await physics_frame
	_expect(not SnowMap.holds(player.global_position.z), "Selo fechado não deixa passar")
	director.get("quests").get("kills")["red_dragon"] = 1
	await process_frame
	gate.call("request_use")
	await physics_frame
	_expect(SnowMap.holds(player.global_position.z), "Passagem aberta leva às Terras Nevadas (%s)" % player.global_position)
	for i in 30:
		await physics_frame
	_expect(absf(player.global_position.y - WorldTerrain.height_at(player.global_position.x, player.global_position.z)) < 0.4, "Chega de pé no chão de neve")
	_expect(Data.in_world(Vector2(player.global_position.x, player.global_position.z)), "A posição conta como dentro do mundo")

	# Anda por cada trilha, nos dois sentidos do relevo, com a física do herói.
	for t in SnowMap.TRAILS.size():
		var path: Array = SnowMap.TRAILS[t]
		var goals: Array[Vector2] = []
		for p: Vector3 in path:
			goals.append(Vector2(p.x, p.z) + SnowMap.CENTER)
		player.global_position = WorldTerrain.snap(Vector3(goals[0].x, 0, goals[0].y), 0.3)
		player.velocity = Vector3.ZERO
		var leg := 1
		var still := 0
		while leg < goals.size() and still < 60:
			await physics_frame
			for k in 5:
				var flat := goals[leg] - Vector2(player.global_position.x, player.global_position.z)
				if flat.length() < 1.0:
					leg += 1
					still = 0
					break
				var before := player.global_position
				var push := flat.normalized() * 6.0
				player.velocity = Vector3(push.x, 0.0 if player.is_on_floor() else player.velocity.y - 0.4, push.y)
				player.move_and_slide()
				still = still + 1 if before.distance_to(player.global_position) < 0.02 else 0
		_expect(leg >= goals.size(), "Trilha %d livre (parou em %s)" % [t, Vector2(player.global_position.x, player.global_position.z) - SnowMap.CENTER])

	# Gelo firme, água só na enseada, pegadas de neve.
	var lake := WorldTerrain.snap(SnowMap.world(SnowMap.LAKE), 0.0)
	_expect(absf(lake.y - SnowMap.ICE_Y) < 0.1 and is_nan(WorldTerrain.water_surface_at(lake)), "Lago congelado é chão")
	_expect(not is_nan(WorldTerrain.water_surface_at(WorldTerrain.snap(SnowMap.world(SnowMap.BAY), 0.0))), "Enseada tem água aberta")
	_expect(Footprints.surface_at(SnowMap.arrival(), self) == "snow", "Pegada na chegada é de neve")

	# Cair na neve volta na neve; cair no Ermo volta no Ermo.
	_expect(SnowMap.holds((director.call("respawn_point", SnowMap.world(Vector2(60, -90))) as Vector3).z), "Quem cai na neve volta na neve")
	_expect(not SnowMap.holds((director.call("respawn_point", Vector3(0, 0, 0)) as Vector3).z), "Quem cai no Ermo volta no Ermo")

	# Sem bichos: uma noite inteira parado na mata.
	player.global_position = WorldTerrain.snap(SnowMap.world(Vector2(-90, 70)), 0.1)
	director.call("_enter_phase", "night")
	Engine.time_scale = 6.0
	for i in 600:
		await physics_frame
	Engine.time_scale = 1.0
	var near := 0
	for enemy: Node3D in director.call("get_enemies"):
		if SnowMap.holds(enemy.global_position.z) and not str(enemy.get("kind")).begins_with("frost_"):
			near += 1
			print("    ", enemy.get("kind"), enemy.global_position, " origem ", enemy.get("roam_origin"), " alvo ", enemy.get("raid_target"))
	_expect(near == 0, "Nenhum bicho do Ermo nas Terras Nevadas (%d)" % near)

	# Volta.
	var back := get_first_node_in_group("snow_gate") as Node3D
	player.set("health", 100.0)
	player.global_position = WorldTerrain.snap(back.global_position + Vector3(0, 0, -2), 0.1)
	await physics_frame
	back.call("request_use")
	await physics_frame
	_expect(not SnowMap.holds(player.global_position.z), "Portão do Degelo devolve ao Ermo (%s)" % player.global_position)
