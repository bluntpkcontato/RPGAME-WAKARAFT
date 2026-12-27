extends SceneTree
## Terras Nevadas: nível por área (10 ao 17, Yeti 18, Dragão 19), força acima do 12 e materiais próprios.
##   godot --headless --path . --script res://tests/snow_levels_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
const SnowMap = preload("res://scripts/world/snow_map.gd")
const Places = preload("res://scripts/game/quest_places.gd")
const OWN := {"yeti_hide": "frost_yeti", "yeti_tusk": "frost_yeti", "walrus_ivory": "frost_walrus", "living_ice": "frost_elemental"}
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()
	create_timer(100.0).timeout.connect(func() -> void: quit(2))


func _expect(ok: bool, what: String) -> void:
	print("  ok  " if ok else "  FALHOU  ", what)
	if not ok:
		_failures += 1


func _run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Node = current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = str(7400 + OS.get_process_id() % 300)
	hud.start_host()
	for i in 12:
		await physics_frame
	var seen := {}
	var worst := {}
	for row: Dictionary in Data.WILD_ENCOUNTERS:
		var at: Vector3 = row["pos"]
		if not SnowMap.holds(at.z):
			continue
		var kind: String = row["kind"]
		var level: int = d.call("enemy_level", kind, at, "")
		seen[level] = str(seen.get(level, "")) + " " + kind.trim_prefix("frost_")
		if not Data.ENEMIES[kind].has("fixed_level"):
			for attack: Dictionary in Data.ENEMIES[kind]["attacks"]:
				worst[kind] = maxf(worst.get(kind, 0.0), float(attack["damage"]) * (1.0 + Data.ENEMY_DAMAGE_PER_LEVEL * Data.power_levels(level)))
	var order := seen.keys()
	order.sort()
	for level: int in order:
		print("  nível ", level, ":", seen[level])
	_expect(order == [10, 11, 12, 13, 14, 15, 16, 17, 18, 19], "Do 10 ao 19 sem buraco %s" % [order])
	print("  golpe mais forte dos comuns: ", worst)
	var dragon := 0.0
	for attack: Dictionary in Data.ENEMIES["frost_dragon"]["attacks"]:
		dragon = maxf(dragon, float(attack["damage"]))
	_expect(worst.values().max() < dragon, "Nenhum bicho comum bate mais que o Dragão de Gelo (%.0f)" % dragon)
	_expect(Data.power_levels(1) == 0.0 and Data.power_levels(12) == 11.0, "Até o 12 a força é a de sempre")
	# O bicho nasce de verdade com o nível do lugar.
	var body: Node = d.call("_spawn_creature", "frost_wolf", WorldTerrain.snap(Vector3(54, 0, -792)))
	await physics_frame
	_expect(int(body.get("level")) == SnowMap.level_at(body.global_position), "Lobo nasce no nível %d com %.0f de vida" % [body.get("level"), body.get("max_health")])
	# O tigre da primeira caçada: perto do acampamento e em terreno livre.
	var spot := WorldTerrain.snap(Vector3(64, 0, -752), 0.1)
	var ball := SphereShape3D.new()
	ball.radius = 0.95
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.transform.origin = spot + Vector3.UP * 1.3
	ask.collision_mask = 1
	var hits: Array = (current_scene as Node3D).get_world_3d().direct_space_state.intersect_shape(ask)
	_expect(hits.is_empty() and is_nan(WorldTerrain.water_surface_at(spot)), "Tigre do acampamento em chão livre %s %s" % [spot, hits.map(func(h: Dictionary) -> String: return str(h["collider"].get_path()))])
	for res: String in OWN:
		_expect(Data.RESOURCES.has(res) and Data.SOURCES.has(res) and Data.ELF_SELL_PRICES.has(res) and ResourceLoader.exists("res://assets/ui/icons/res_%s.png" % res), res + ": nome, origem, preço e ícone")
		_expect((Places.material(d, res, SnowMap.arrival(), self) as Vector3).is_finite(), res + ": a seta sabe onde achar")
		var got := 0
		for i in 300:
			d.get("loot").call("begin")
			d.call("roll_bag", OWN[res], 1, 1)
			got += int(d.get("loot").get("_open").loot.get(res, 0))
		_expect(got > 0, "%s: %.2f por %s" % [res, got / 300.0, OWN[res]])
	d.get("loot").set("_open", {})
	_expect(Places.material(d, "troll_hide", Vector3.ZERO, self).z > SnowMap.EDGE_Z, "Pele de troll se acha no Ermo")
	print("SNOW_LEVELS ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)
