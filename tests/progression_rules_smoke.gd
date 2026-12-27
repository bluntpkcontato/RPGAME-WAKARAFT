extends SceneTree
## Regras de progressão: custo crescente dos atributos, devolução de pontos em saves
## antigos, loja sem armadura, madeira/pedra sem preço, receitas presas a chefes,
## bônus da Força e dragão de nível 10.
##   godot --headless --path . --script res://tests/progression_rules_smoke.gd

const Attributes = preload("res://scripts/game/attributes.gd")
const Data = preload("res://scripts/game/game_data.gd")
const Talents = preload("res://scripts/game/talents.gd")

var _failures := 0


func _initialize() -> void:
	await _run()
	print("PROGRESSION_RULES ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	_expect(Attributes.spent({"str": 5}) == 5 and Attributes.spent({"str": 10}) == 15 and Attributes.spent({"str": 15}) == 30, "custo 1/2/3 por faixa")
	_expect(Attributes.fit(7, {"str": 15, "con": 6}).is_empty(), "save antigo acima do limite recebe os pontos de volta")
	_expect(Attributes.fit(7, {"str": 7, "con": 5}) == {"str": 7, "con": 5}, "distribuição que cabe fica como está")
	var attrs := {}
	while Attributes.problem(7, attrs, "str").is_empty():
		attrs["str"] = int(attrs.get("str", 0)) + 1
	_expect(int(attrs["str"]) == 9, "nível 7 chega no máximo a 9 em um atributo (%d)" % int(attrs["str"]))
	for entry: Dictionary in Data.ELF_SHOP_BUY:
		if entry["kind"] == "gear":
			_expect(Data.RECIPES[entry["id"]]["slot"] == "weapon" and int(Data.RECIPES[entry["id"]].get("level", 1)) <= 3, "loja só tem arma simples: %s" % entry["id"])

	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d := current_scene.get_node("GameDirector")
	d.set("autosave", false)
	d.set("character_save_enabled", false)
	await process_frame
	var hosted: Error = root.get_node("NetworkManager").call("host_game", 47491, "RulesQA",
			{"class": "guardian", "appearance": preload("res://scripts/player/hero_appearance.gd").defaults()})
	_expect(hosted == OK, "host")
	for i in 12:
		await process_frame
	var player: Node3D = d.call("player_for_peer", 1)
	var stash: Dictionary = d.get("stash")

	# Venda
	var elf := Node3D.new()
	elf.add_to_group("traveling_elf")
	current_scene.add_child(elf)
	elf.global_position = player.global_position
	for res: String in ["wood", "stone", "plank", "block"]:
		stash[res] = 10
		var gold := int(stash.get("gold", 0))
		d.rpc_id(1, "request_elf_sell", res, 10, false)
		_expect(int(stash[res]) == 10 and int(stash.get("gold", 0)) == gold, "%s não vende" % res)
	stash["hide"] = 2
	var before := int(stash.get("gold", 0))
	d.rpc_id(1, "request_elf_sell", "hide", 2, false)
	_expect(int(stash.get("gold", 0)) == before + 4, "pele continua vendendo")

	# Receitas
	var quests: Node = d.get("quests")
	_expect(str(d.call("set_lock", "ferro")).is_empty(), "ferro é livre")
	_expect(not str(d.call("set_lock", "brejo")).is_empty(), "brejo começa preso")
	stash["gold"] = 900
	_expect(str(d.call("craft_problem", 1, "vigia_armor", player.global_position)).contains("missão"), "set de missão não se forja")
	quests.call("on_kill", "cave_queen", player.global_position)
	_expect(str(d.call("set_lock", "brejo")).is_empty(), "a Rainha libera o brejo")
	quests.call("on_kill", "red_dragon", player.global_position)
	_expect(str(d.call("set_lock", "dragao")).is_empty() and not str(d.call("set_lock", "dragao_espiritual")).is_empty(), "o Dragão libera o set dele, o espiritual ainda pede o Senhor das Ossadas")
	quests.call("on_kill", "cave_lich", player.global_position)
	_expect(str(d.call("set_lock", "dragao_espiritual")).is_empty(), "os dois chefes liberam o espiritual")

	# Força
	var xp := 0
	for level in range(1, 7):
		xp += Talents.xp_to_next(level)
	d.get("progress")[1]["xp"] = xp
	var base_block := float(d.call("shield_block", 1))
	for i in 20:
		d.rpc_id(1, "request_attr", "str")
	_expect(int(d.call("attrs_of", 1).get("str", 0)) == 9, "host respeita o custo (Força %d)" % int(d.call("attrs_of", 1).get("str", 0)))
	_expect(is_equal_approx(float(d.call("shield_block", 1)), base_block + 0.09), "Força aumenta o bloqueio")
	var wolf: Node3D = d.call("_spawn_creature", "wolf", player.global_position + Vector3(2, 0, 0))
	await process_frame
	wolf.set("state", "chase")
	wolf.call("take_damage", 1.0, player, Vector3.ZERO, false)
	_expect(is_equal_approx(float(wolf.get("_stagger")), 0.22 * 1.54), "Força desequilibra por mais tempo (%.3f)" % float(wolf.get("_stagger")))

	# Dragão
	var dragon: Node3D = d.call("_spawn_creature", "red_dragon", player.global_position + Vector3(0, 0, 30))
	await process_frame
	_expect(int(dragon.get("level")) == 10 and is_equal_approx(float(dragon.get("max_health")), 4600.0), "dragão nível 10 com 4600 de vida (%d, %.0f)" % [int(dragon.get("level")), float(dragon.get("max_health"))])
	_expect(is_equal_approx(float(dragon.call("_damage_of", Data.ENEMIES["red_dragon"]["attacks"][1])), 94.0), "sopro tira 94, sem multiplicar de novo")
	_expect(dragon.has_node("LevelTag"), "nível do dragão aparece")


func _expect(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	if not ok:
		_failures += 1
