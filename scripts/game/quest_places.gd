extends RefCounted
## Para onde cada missão manda o jogador agora. É a única fonte de destino: o quadro
## da tela, o minimapa e o mapa M leem daqui (por meio do diário). INF = sem lugar certo.

const GameData = preload("res://scripts/game/game_data.gd")
const Masteries = preload("res://scripts/game/masteries.gd")
const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const Quests = preload("res://scripts/game/quests.gd")

const FORGE := "forge:"      # peça encomendada ao ferreiro: "forge:dragon_helm"
## Quem solta cada material (GameDirector._creature_drops).
const DROPPED_BY := {
	"hide": ["wolf", "boar"], "alpha_fang": ["wolf"], "goblin_ear": ["goblin"], "goblin_fang": ["goblin"],
	"goblin_badge": ["goblin"], "brute_totem": ["goblin_dark"], "stolen_supplies": ["goblin"],
	"spider_silk": ["spider"], "venom_gland": ["spider"], "venom_fang": ["spider"],
	"slime_gel": ["slime"], "slime_core": ["slime"], "bone_dust": ["skeleton_mage"],
	"soul_ember": ["skeleton_mage"], "cursed_page": ["skeleton_mage"], "crypt_seal": ["skeleton_mage"],
	"brass_gear": ["mecawolf"], "energy_condenser": ["mecawolf"], "bat_wing": ["zoifly"], "eyeball_lens": ["zoifly"],
	"molten_stinger": ["scorpion_fox"], "obsidian_scale": ["scorpion_fox"], "bog_hide": ["marsh_toad"],
	"marsh_amber": ["marsh_toad"], "runic_geode": ["crystal_golem"], "dragon_scale": ["red_dragon"],
	"dragon_fang": ["red_dragon"], "dragon_heart": ["red_dragon"], "meat": ["boar", "marsh_toad"],
	"yeti_hide": ["frost_yeti"], "yeti_tusk": ["frost_yeti"], "walrus_ivory": ["frost_walrus"], "living_ice": ["frost_elemental"],
}
const IN_CAVE := {"miner_hammer": "ferro", "troll_hide": "ferro", "troll_tusk": "ferro", "queen_chitin": "brejo", "lich_phylactery": "cripta"}
const AT_BENCH := ["plank", "beacon_core", "cursed_grimoire"]
## Missão de procurar não marca o lugar: a pista está no texto e a marca só aparece de perto.
## Material de catar aparece um pouco antes, porque o ponto some quando é colhido.
const GATHER_REVEAL := 30.0
## Onde costuma haver cada material de catar (o resto cai de bicho e segue marcado).
const WHERE := {
	"wood": "árvores e troncos, principalmente no Pomar e perto da Ponte; na neve, os pinheiros; no deserto, as acácias",
	"stone": "pedras perto da Ponte, do Mirante e do Bosque; na neve e no deserto também há",
	"fiber": "juncos na beira do rio, perto da Ponte, e na Lagoa; capim-algodão na neve e babosa no deserto",
	"copper": "nas pedras da Mina Desabada",
	"iron": "na Caverna do Ferro, a leste",
	"crystal": "no fundo da Caverna do Ferro ou nas Ruínas",
	"fruit": "nas árvores do Pomar, nas bagas de inverno da neve e nos figos-da-índia do deserto",
	"mushroom": "na sombra do Bosque das Brumas ou perto da Lagoa; entre os pinheiros da neve e à sombra das pedras do deserto",
	"honey": "nas árvores do Pomar e perto da Ponte",
	"raw_fish": "pescando no Porto, no rio ou na lagoa, com a vara",
	"essence": "nos inimigos e em lugares afastados do Ermo",
}


## Onde o jogador está para medir distância: dentro de uma caverna vale a boca dela.
static func standing(player: Node3D) -> Vector3:
	return CaveMaps.surface_proxy(player.global_position)


## Contato que dá e recebe a missão.
static func giver(id: String) -> String:
	if id in Quests.MOUNT_CONTACTS.values():
		return str(Quests.MOUNT_CONTACTS.find_key(id))
	if Masteries.QUESTS.has(id):
		return str(Masteries.QUESTS[id]["master"])
	if id.begins_with(FORGE):
		var station := str(GameData.RECIPES.get(id.trim_prefix(FORGE), {}).get("station", ""))
		return station if GameData.REGIONAL_SMITHS.has(station) else "blacksmith"
	if id in ["axle", "stripes"]:
		return "blacksmith"
	if id.begins_with("mage") or id == "echo":
		return "mage"
	if id == "first_mount":
		return "merchant"
	if id == "king_dragon":
		return "king"
	if Quests.SIDE_QUESTS.get(id, {}).has("giver"):   # SnowStory e MaskQuests
		return str(Quests.SIDE_QUESTS[id]["giver"])
	return "board" if Quests.CONTRACTS.has(id) else id


## Quem recebe a missão pronta: quase sempre quem a deu.
static func taker(id: String) -> String:
	return str(Quests.SIDE_QUESTS.get(id, {}).get("taker", giver(id)))


## O que o jogador pode ver na tela e nos mapas: igual a `of`, menos o que ele precisa
## procurar, que fica INF até chegar perto. `seek` diz a distância em que aparece.
static func shown(director: Node, peer: int, id: String, stage: int, tree: SceneTree) -> Vector3:
	var spot := of(director, peer, id, stage, tree)
	var reach := seek(director, peer, id, stage)
	if reach <= 0.0 or not spot.is_finite():
		return spot
	var at := standing(director.call("player_for_peer", peer))
	return spot if Vector2(spot.x - at.x, spot.z - at.z).length() <= reach else Vector3.INF


## 0 = destino marcado (gente, monstros, territórios); senão, a que distância o alvo aparece.
static func seek(director: Node, peer: int, id: String, stage: int) -> float:
	if id == "main":
		var inner := behind(director, open_objective(director))
		if not inner.is_empty():
			return seek(director, peer, inner, int(director.get("quests").call("stage_of", inner, director, peer)))
	elif stage == 2 or (stage == 0 and id != "echo"):
		return 0.0
	elif id != "stripes" and Quests.SIDE_QUESTS.get(id, {}).has("search_target"):
		return Quests.FarQuests.REVEAL
	return GATHER_REVEAL if WHERE.has(gathering(director, peer, id)) else 0.0


## Material que falta agora nesta missão ("" quando ela não pede nenhum).
static func gathering(director: Node, peer: int, id: String) -> String:
	var need := {}
	if id == "main":
		var goal := open_objective(director)
		var inner := behind(director, goal)
		if inner.is_empty():
			return str(goal["resource"]) if goal.get("type", "") == "collect" else ""
		return gathering(director, peer, inner) if int(director.get("quests").call("stage_of", inner, director, peer)) == 1 else ""
	if id.begins_with(FORGE):
		var recipe: Dictionary = GameData.RECIPES[id.trim_prefix(FORGE)]
		if str(director.call("set_lock", str(recipe.get("set", "")))).is_empty():
			need = recipe["cost"]
	elif Masteries.QUESTS.has(id):
		if not Masteries.place(director, peer, director.get_tree(), id).is_finite():
			for goal: Dictionary in Masteries.QUESTS[id]["goals"]:
				if goal["type"] == "give":
					need = goal["res"]
					break
	elif id.begins_with("mage"):
		need = Quests.MAGE_QUESTS[id.trim_prefix("mage").to_int()]["need"]
	elif Quests.CONTRACTS.has(id):
		need = Quests.CONTRACTS[id].get("need", {})
	elif id != "axle" or bool(director.get("quests").get("tanned")):
		need = Quests.SIDE_QUESTS.get(id, {}).get("need", {})
	for res: String in need:
		if res != "gold" and int(director.get("stash").get(res, 0)) < int(need[res]):
			return res
	return ""


## `stage`: 0 = falta aceitar, 1 = em andamento, 2 = pronta para entregar.
static func of(director: Node, peer: int, id: String, stage: int, tree: SceneTree) -> Vector3:
	var player: Node3D = director.call("player_for_peer", peer)
	if player == null or id.is_empty():
		return Vector3.INF
	var at := standing(player)
	if id == "main":
		return _objective(director, peer, open_objective(director), at, tree)
	if stage == 1 and Quests.SIDE_QUESTS.get(id, {}).has("taker"):      # recado: já nasce pronto para entregar
		stage = 2
	if stage == 2 or (stage == 0 and id != "echo"):
		return Masteries._contact(tree, taker(id) if stage == 2 else giver(id))
	if id.begins_with(FORGE):
		return _forge(director, id.trim_prefix(FORGE), at, tree)
	if Masteries.QUESTS.has(id):
		var spot: Vector3 = Masteries.place(director, peer, tree, id)
		if spot.is_finite():
			return spot
		for goal: Dictionary in Masteries.QUESTS[id]["goals"]:
			if goal["type"] == "give":
				return _missing(director, goal["res"], at, tree)
		return Vector3.INF
	if id == "first_mount":
		return director.get("pets").call("quest_place")
	if id == "captain":
		return _cages(director, at)
	if id == "echo":
		return _search(tree, id, int(director.get("quests").get("mystery")))
	if id.begins_with("mage"):
		return _missing(director, Quests.MAGE_QUESTS[id.trim_prefix("mage").to_int()]["need"], at, tree)
	if Quests.CONTRACTS.has(id):
		var c: Dictionary = Quests.CONTRACTS[id]
		match c["type"]:
			"hunt":
				return creature(director, [c["kind"]], at)
			"territory":
				return director.get("territories").CAMPS[c["territory"]]["pos"]
		return _missing(director, c["need"], at, tree)
	var side: Dictionary = Quests.SIDE_QUESTS.get(id, {})
	if id == "stripes":
		return creature(director, ["tiger"], at)
	if side.has("slay"):
		if side.has("reads") and int(director.get("quests").get("kills").get(side["slay"], 0)) > 0:
			return preload("res://scripts/world/far_find.gd").spot(Quests.FarQuests.LORE[side["reads"]])
		return _lair(director, side["slay"], at)
	if side.has("finds"):
		# O próximo da fila ou, quando a ordem é livre, o que estiver mais perto.
		var best := Vector3.INF
		for i in (side["finds"] as Array).size():
			if str(director.get("quests").call("far_state", id, i)) in ["open", "unknown"]:
				best = _closer(best, preload("res://scripts/world/far_find.gd").spot(side["finds"][i]), at)
				if side.get("ordered", false):
					break
		return best
	if side.has("search_target"):
		return _search(tree, id, -1)
	if id == "axle" and not bool(director.get("quests").get("tanned")):
		return _missing(director, {"leather": 9999}, at, tree)
	return _missing(director, side.get("need", {}), at, tree)


## Primeiro objetivo aberto da campanha; "sobreviva" e chefe só quando não resta outro.
static func open_objective(director: Node) -> Dictionary:
	var later := {}
	for objective: Dictionary in director.call("evaluate_objectives"):
		if objective["done"]:
			continue
		if not objective["type"] in ["survive", "boss"]:
			return objective
		if later.is_empty():
			later = objective
	return later


## Missão que cumpre este objetivo da campanha ("" quando ele se resolve sozinho).
static func behind(director: Node, objective: Dictionary) -> String:
	match str(objective.get("type", "")):
		"mage":
			var act := int(director.get("quests").get("mage_stage")) / 2
			return "mage%d" % act if act < Quests.MAGE_QUESTS.size() else ""
		"captain":
			return "captain"
		"side":
			return str(objective["quest"])
	return ""


static func _objective(director: Node, peer: int, goal: Dictionary, at: Vector3, tree: SceneTree) -> Vector3:
	var inner := behind(director, goal)
	if not inner.is_empty():
		return of(director, peer, inner, int(director.get("quests").call("stage_of", inner, director, peer)), tree)
	match str(goal.get("type", "")):
		"collect":
			return material(director, str(goal["resource"]), at, tree)
		"campfire":
			return GameData.HEARTH_POS
		"craft", "gear":
			return _bench(tree)
		"waystone":
			return GameData.WAYSTONE_CENTER
		"met":
			return _stranger(director, at, tree)
		"weapon":
			return Masteries._contact(tree, "blacksmith")
		"hunt":
			return creature(director, [], at)
		"kill":
			return creature(director, [goal["kind"]], at)
		"cave":
			return CaveMaps.CAVES[goal["cave"]]["mouth"]
		"territory":
			return director.get("territories").CAMPS[goal["territory"]]["pos"]
		"flag":
			var flag_id := str(goal.get("flag", ""))
			if flag_id == "read_rupture":
				return GameData.WAYSTONE_CENTER
			if flag_id == "north_pass_open":
				return GameData.MAP_LANDMARKS.get("Passagem Gélida / Frost Pass", Vector3(28, 3.6, -206))
			return GameData.VILLAGE_CENTER
		"boss":
			for enemy: Node in tree.get_nodes_in_group("enemies"):
				if enemy is Node3D and bool(enemy.call("is_alive")) and str(enemy.get("kind")) == "troll":
					return (enemy as Node3D).global_position
	return Vector3.INF


## Ponto mais perto onde vive uma destas espécies ([] = qualquer uma, menos o dragão).
static func creature(director: Node, kinds: Array, at: Vector3) -> Vector3:
	var night := str(director.get("phase")) == "night"
	var best := Vector3.INF
	var sleeping := Vector3.INF     # só aparece à noite: serve se não houver outro
	var empty := Vector3.INF        # bando morto há pouco: só se não houver outro de pé
	var resting: Array = director.get("resting")
	for i in GameData.WILD_ENCOUNTERS.size():
		var spot: Dictionary = GameData.WILD_ENCOUNTERS[i]
		var kind := str(spot["kind"])
		if kinds.is_empty():
			if kind == "red_dragon":
				continue
		elif not kinds.has(kind) and not (kind == "goblin_dark" and kinds.has("goblin")):
			continue
		if spot["at_night"] and not night:
			sleeping = _closer(sleeping, spot["pos"], at)
		elif resting.has(i):
			empty = _closer(empty, spot["pos"], at)
		else:
			best = _closer(best, spot["pos"], at)
	return best if best.is_finite() else (empty if empty.is_finite() else sleeping)


static func material(director: Node, res: String, at: Vector3, tree: SceneTree) -> Vector3:
	if res == "leather":
		return _bench(tree) if int(director.get("stash").get("hide", 0)) >= 2 else creature(director, ["wolf", "boar", "frost_bear", "frost_walrus"], at)
	if AT_BENCH.has(res):
		return _bench(tree)
	if IN_CAVE.has(res):
		return CaveMaps.CAVES[IN_CAVE[res]]["mouth"]
	if res == "ancient_core":
		return GameData.WAYSTONE_CENTER
	if res == "stolen_supplies":
		var camps: Node = director.get("territories")
		if str(camps.call("status", "goblin_camp")) == "held":
			return camps.CAMPS["goblin_camp"]["pos"]
	if res == "raw_fish":
		var bank := Vector3.INF
		for node: Node in tree.get_nodes_in_group("fishing_spots"):
			bank = _closer(bank, (node as Node3D).global_position, at)
		return bank
	if DROPPED_BY.has(res):
		return creature(director, DROPPED_BY[res], at)
	var best := Vector3.INF
	var realm := WorldTerrain.realm(at)
	var elsewhere := Vector3.INF
	for node: Node in tree.get_nodes_in_group("resource_nodes"):
		var rn := node as Node3D
		if rn == null or bool(rn.get("depleted")) or str(rn.get("resource")) != res:
			continue
		if (res == "wood" and bool(rn.get("fallen"))) or (res == "stone" and rn.scale.x < 0.5):
			continue
		var spot := CaveMaps.surface_proxy(rn.global_position)
		if WorldTerrain.realm(spot) == realm:
			best = _closer(best, spot, at)
		elif WorldTerrain.realm(spot) == "ermo":
			elsewhere = _closer(elsewhere, spot, at)
	return best if best.is_finite() else elsewhere


static func _missing(director: Node, need: Dictionary, at: Vector3, tree: SceneTree) -> Vector3:
	for res: String in need:
		if int(director.get("stash").get(res, 0)) < int(need[res]):
			var spot := material(director, res, at, tree)
			if spot.is_finite():
				return spot
	return Vector3.INF


static func _forge(director: Node, item: String, at: Vector3, tree: SceneTree) -> Vector3:
	var recipe: Dictionary = GameData.RECIPES[item]
	var set_id := str(recipe.get("set", ""))
	if not str(director.call("set_lock", set_id)).is_empty():
		for kind: String in GameData.SETS.get(set_id, {}).get("unlock", []):
			if int(director.get("quests").get("kills").get(kind, 0)) < 1:
				return _lair(director, kind, at)
	return _missing(director, recipe["cost"], at, tree)


static func _lair(director: Node, kind: String, at: Vector3) -> Vector3:
	var caves := {"cave_troll": "ferro", "cave_queen": "brejo", "cave_lich": "cripta", "frost_commander": "forte", "cave_warden": "altar"}
	if caves.has(kind):
		return CaveMaps.CAVES[caves[kind]]["mouth"]
	return GameData.WAYSTONE_CENTER if kind == "waystone_sentinel" else creature(director, [kind], at)


static func _cages(director: Node, at: Vector3) -> Vector3:
	var camps: Node = director.get("territories")
	var best := Vector3.INF
	for id: String in camps.CAMPS:
		var camp: Dictionary = camps.CAMPS[id]
		for i in (camp.get("cages", []) as Array).size():
			if not bool(camps.call("is_freed", id, i)):
				best = _closer(best, camp["pos"], at)
				break
	return best


static func _search(tree: SceneTree, id: String, clue: int) -> Vector3:
	for node: Node in tree.get_nodes_in_group("interactable"):
		if node is Node3D and "clue_step" in node and str(node.get("quest_id")) == id and int(node.get("clue_step")) == clue:
			return (node as Node3D).global_position
	return Vector3.INF


## Morador com história que o grupo ainda não conhece.
static func _stranger(director: Node, at: Vector3, tree: SceneTree) -> Vector3:
	var known: Dictionary = director.get("quests").get("discovered")
	var best := Vector3.INF
	for node: Node in tree.get_nodes_in_group("journal_contacts"):
		var contact := str(node.get_meta("contact", ""))
		var token := str({"blacksmith": "axle", "mage": "mage0"}.get(contact, contact))
		if contact in ["board", "merchant", "king", "apothecary"] or contact.begins_with("azhar_") or known.has(token):
			continue
		best = _closer(best, (node as Node3D).global_position, at)
	return best


## A bancada é a do ferreiro da vila.
static func _bench(tree: SceneTree) -> Vector3:
	return Masteries._contact(tree, "blacksmith")


static func _closer(best: Vector3, candidate: Vector3, at: Vector3) -> Vector3:
	return candidate if not best.is_finite() or at.distance_squared_to(candidate) < at.distance_squared_to(best) else best
