extends SceneTree
## Régua de equilíbrio: herói de cada nível com o set e a arma do nível dele contra os bichos do mapa.
## Mostra segundos para matar só com o golpe básico (os poderes cortam para perto da metade) e em
## quantos golpes o herói cai, sozinho e em grupo.
const Data = preload("res://scripts/game/game_data.gd")
const Snow = preload("res://scripts/world/snow_map.gd")
const Talents = preload("res://scripts/game/talents.gd")


func _initialize() -> void:
	create_timer(80).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d: Variant = current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.port_input.text = "57963"
	hud.start_host()
	for i in 20:
		await physics_frame
	var hero: Variant = current_scene.get_node("Players/1")
	var kit := {}      # nível -> [vida, dano por segundo]
	for level: int in [10, 12, 14, 16, 18, 20]:
		var xp := 0
		for l in range(1, level):
			xp += Talents.xp_to_next(l)
		d.progress[1]["xp"] = xp
		d.progress[1]["attrs"] = {"str": 8 if level < 16 else 10, "con": 5 if level < 16 else 8}
		var best := {}
		for id: String in Data.RECIPE_ORDER:
			var r: Dictionary = Data.RECIPES[id]
			var slot := str(r.get("slot", ""))
			if slot.is_empty() or int(r.get("level", 0)) > level or not str(r.get("class", "guardian")) in ["guardian", ""]:
				continue
			var worth := float(r.get("health_bonus", 0)) + 100.0 * float(r.get("damage_mult", 0))
			if not best.has(slot) or worth > best[slot][0]:
				best[slot] = [worth, id]
		d.gear[1] = best.values().map(func(b: Array) -> String: return b[1])
		await physics_frame
		hero._gear_health = -1.0
		for i in 5:
			await physics_frame
		var health: float = 150.0 + d.gear_stat(hero, "health_bonus", 0.0)
		var dps: float = 54.0 / 1.16 * d.gear_stat(hero, "damage_mult", 1.0)
		kit[level] = [health, dps]
		print("NÍVEL %d vida %d (%d) dano/s %d  %s" % [level, health, hero.max_health, dps, d.gear[1]])
	var seen := {}
	for row: Dictionary in Data.WILD_ENCOUNTERS:
		var at: Vector3 = row["pos"]
		if WorldTerrain.realm(at) == "ermo":
			continue
		var kind := str(row["kind"])
		var level := int(d.enemy_level(kind, at, ""))
		if seen.has([kind, level]):
			continue
		seen[[kind, level]] = 1
		var e: Dictionary = Data.ENEMIES[kind]
		var up := 0.0 if e.has("fixed_level") else Data.power_levels(level)
		var hp := float(e["health"]) * Data.ENEMY_HEALTH * (1.0 + Data.ENEMY_HEALTH_PER_LEVEL * up)
		var hit := 0.0
		for a: Dictionary in e["attacks"]:
			hit = maxf(hit, float(a["damage"]) * (1.0 + Data.ENEMY_DAMAGE_PER_LEVEL * up))
		var me: Array = kit[clampi(ceili(level / 2.0) * 2, 10, 20)]
		var line := "%-18s nv%d vida %5d golpe %3d | %5.1f s, cai em %.1f golpes" % [kind, level, hp, hit, hp / me[1], me[0] / hit]
		if e.get("boss", false):
			for n: int in [2, 4]:
				line += " | %d: %.0f s" % [n, hp * (1.0 + float(e.get("party_health", Data.PARTY_BOSS_HEALTH)) * (n - 1)) / me[1] / n]
		print(line)
	quit()
