extends SceneTree
## Missões, recompensas e formas de conseguir as armas: dados válidos, entrega de cada
## missão, mochila cheia, arma por classe, sacolinha, loja do elfo e taxa de queda.
##   godot --headless --path . --script res://tests/quest_rewards_smoke.gd

const Data = preload("res://scripts/game/game_data.gd")
const Quests = preload("res://scripts/game/quests.gd")
const Maps = preload("res://scripts/world/cave_maps.gd")
const Catalog = preload("res://scripts/player/character_catalog.gd")
const CLASSES := ["guardian", "arcanist", "ranger", "druid"]

var _failures := 0


func _initialize() -> void:
	_check_data()
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var d := current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Viajante"
	hud.port_input.text = "57482"
	hud.start_host()
	for i in 12:
		await process_frame
	_expect(bool(d.get("running")), "mundo aberto")
	d.set_physics_process(false)
	_quests(d)
	_weapons(d)
	print("QUEST REWARDS ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _check_map(choices: Dictionary, label: String) -> void:
	for class_id: String in CLASSES:
		var item := str(choices.get(class_id, ""))
		_expect(Data.RECIPES.get(item, {}).get("slot", "") == "weapon" and Data.weapon_usable(item, class_id), "%s: arma de %s (%s)" % [label, class_id, item])


func _check_data() -> void:
	var sources := {}
	var defs: Array = Quests.CONTRACTS.values() + Quests.SIDE_QUESTS.values() + Quests.MAGE_QUESTS
	var bad: Array = []
	for q: Dictionary in defs:
		for field: String in ["need", "reward"]:
			for res: String in q.get(field, {}):
				if not Data.RESOURCES.has(res):
					bad.append(res)
		for item: String in q.get("gear_reward", []):
			if not Data.RECIPES.has(item):
				bad.append(item)
		if q.has("kind") and not Data.ENEMIES.has(q["kind"]):
			bad.append(q["kind"])
		if q.has("weapon_reward"):
			_check_map(q["weapon_reward"], str(q["title"]))
			for item: String in q["weapon_reward"].values():
				sources[item] = true
		if q.get("need", {}).has("wood"):
			bad.append("madeira em " + str(q["title"]))
	for id: String in Maps.ORDER:
		_check_map(Maps.CAVES[id]["weapon"], id)
	for kind: String in Data.WEAPON_DROPS:
		if not Data.ENEMIES.has(kind):
			bad.append(kind)
		for class_id: String in CLASSES:
			var item := str(Data.WEAPON_DROPS[kind].get(class_id, ""))
			if not item.is_empty() and not Data.weapon_usable(item, class_id):
				bad.append(item)
			sources[item] = true
	_expect(bad.is_empty(), "itens, bichos e recompensas existem %s" % [bad])
	for quest: Dictionary in preload("res://scripts/game/masteries.gd").QUESTS.values():
		for item: String in quest.get("weapon_reward", {}).values():
			sources[item] = true
	for item: String in Data.WEAPON_RIG:
		_expect(sources.has(item), "%s cai ou vem de missão" % item)


func _quests(d: Node) -> void:
	var q: Node = d.get("quests")
	var stash: Dictionary = d.get("stash")
	var at := Data.VILLAGE_CENTER
	d.get("gear")[1] = []
	for id: String in Quests.CONTRACTS:
		var c: Dictionary = Quests.CONTRACTS[id]
		_expect(not str(q.call("problem", id, d)).is_empty(), "%s começa pendente" % id)
		q.call("accept_contract", id, d)
		for res: String in c.get("need", {}):
			stash[res] = int(c["need"][res])
		if c["type"] == "hunt":
			for i in int(c["count"]):
				q.call("on_kill", c["kind"])
		if c["type"] == "territory":
			d.get("territories").get("cleared")[c["territory"]] = true
		var xp := int(d.call("xp_of", 1))
		_expect(str(q.call("problem", id, d)).is_empty(), "%s fica pronto (%s)" % [id, q.call("problem", id, d)])
		q.call("claim", id, d, at)
		_expect(int(d.call("xp_of", 1)) > xp and not str(q.call("problem", id, d)).is_empty(), "%s paga uma vez" % id)
		for res: String in c.get("need", {}):
			stash.erase(res)
		for item: String in c.get("gear_reward", []):
			_expect(bool(d.call("has_gear", 1, item)), "%s entrega %s" % [id, item])
		if c.has("weapon_reward"):
			_expect(bool(d.call("has_gear", 1, c["weapon_reward"][d.call("player_class", 1)])), "%s entrega a arma da classe" % id)
	for i in 8:
		var idx: int = int(q.get("mage_stage")) / 2
		for res: String in Quests.MAGE_QUESTS[idx]["need"]:
			stash[res] = 10
		q.call("mage_talk", d, at)
	_expect(int(q.get("mage_stage")) == 8, "os quatro atos de Aldren fecham")
	for id: String in ["axle", "stripes", "ridge_scout", "caravan_goods", "watch_supplies", "harbor_pier", "harbor_nets"]:
		q.call("side_quest_talk", id, d, at)
		_expect(int(q.get("side_quest_stage").get(id, 0)) == 1, "%s aceita" % id)
		q.call("side_quest_talk", id, d, at)
		_expect(int(q.get("side_quest_stage").get(id, 0)) == 1 or Quests.SIDE_QUESTS[id].has("need"), "%s não fecha antes da hora" % id)
		if id == "axle":
			q.call("on_crafted", "tanned_leather")
		elif id == "stripes":
			q.call("on_kill", "tiger")
		elif id in ["ridge_scout", "caravan_goods"]:
			q.call("side_quest_search", id, d, at)
		for res: String in Quests.SIDE_QUESTS[id].get("need", {}):
			stash[res] = 10
		q.call("side_quest_talk", id, d, at)
		_expect(int(q.get("side_quest_stage").get(id, 0)) == 3, "%s concluída" % id)
	# Mochila cheia: nada se perde.
	stash["iron"] = int(d.call("stash_cap")) - 1
	var loot: Node = d.get("loot")
	loot.call("reset")
	q.call("pay_reward", {"iron": 5}, d, at)
	var bags: Dictionary = loot.get("bags")
	_expect(bags.size() == 1 and int(bags.values()[0]["loot"].get("iron", 0)) == 4, "o que não coube fica na sacolinha")
	loot.call("reset")


func _weapons(d: Node) -> void:
	var class_id := str(d.call("player_class", 1))
	var mine := {"guardian": "ember_blade", "arcanist": "horn_staff", "ranger": "amber_bow"}
	var item := str(mine[class_id])
	var other := str(mine["ranger" if class_id != "ranger" else "guardian"])
	var player: Node3D = d.call("player_for_peer", 1)
	var loot: Node = d.get("loot")
	d.get("gear")[1] = []
	d.get("equipped_gear").erase(1)
	for id: String in [item, other]:
		loot.call("begin")
		loot.call("add_item", id, 1)
		loot.call("end", player.global_position)
	var bags: Dictionary = loot.get("bags")
	_expect(bags.size() == 2 and bool(bags.values()[0]["rare"]), "arma faz sacolinha rara")
	for id: int in bags.keys():
		bags[id]["pos"] = player.global_position
		loot.call("take", id, "")
	_expect(bool(d.call("has_gear", 1, item)) and str(d.call("equipped_item", 1, "weapon")) == item, "pega e já veste a arma da classe")
	_expect(not bool(d.call("has_gear", 1, other)) and bags.size() == 1, "arma de outra classe fica no chão")
	var gold := int(d.get("stash").get("gold", 0))
	d.call("grant_class_weapon", mine)
	_expect(int(d.get("stash")["gold"]) == gold + 120, "arma repetida vira ouro")
	loot.call("reset")
	# Taxas de queda
	for kind: String in ["slime", "goblin_dark", "hood_raider", "crystal_golem", "red_dragon"]:
		if not Data.WEAPON_DROPS[kind].has(class_id):
			continue
		d.get("gear")[1] = []
		var hits := 0
		for i in 4000:
			loot.call("begin")
			d.call("_weapon_drop", kind, 5)
			hits += (loot.get("_open")["items"] as Dictionary).size()
		var want := float(Data.WEAPON_DROPS[kind]["chance"]) * 1.16
		_expect(absf(hits / 4000.0 - want) < want * 0.35, "%s solta arma em %.1f%% (esperado %.1f%%)" % [kind, hits / 40.0, want * 100.0])
	loot.set("_open", {})
	# Loja
	var elf := Node3D.new()
	elf.add_to_group("traveling_elf")
	current_scene.add_child(elf)
	elf.global_position = player.global_position
	d.get("stash")["gold"] = 5000
	_expect(str(d.call("elf_buy_problem", 1, item, player.global_position)).contains("indisponível"), "arma forte não está à venda")
	var simple := {"guardian": "bone_cleaver", "arcanist": "crook_staff", "ranger": "thorn_bow"}
	item = str(simple[class_id])
	other = str(simple["ranger" if class_id != "ranger" else "guardian"])
	d.get("gear")[1] = []
	_expect(str(d.call("elf_buy_problem", 1, other, player.global_position)).contains("classe"), "elfo não vende arma de outra classe")
	d.get("progress")[1]["xp"] = 0
	_expect(str(d.call("elf_buy_problem", 1, item, player.global_position)).contains("nível"), "elfo respeita o nível")
	d.get("progress")[1]["xp"] = 9999999
	d.rpc_id(1, "request_elf_buy", item)
	_expect(bool(d.call("has_gear", 1, item)), "elfo vende a arma")


func _expect(ok: bool, label: String) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	if not ok:
		_failures += 1
