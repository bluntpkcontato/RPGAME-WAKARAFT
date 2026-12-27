extends Node
## Sacolinhas de saque. O anfitrião guarda o que cada uma tem; todos desenham o
## mesmo; no mundo online, cada um vê só as suas. E pega tudo, F abre a escolha
## (scripts/ui/loot_menu.gd).

const Online := preload("res://scripts/multiplayer/online_state.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const LootBag = preload("res://scripts/world/loot_bag.gd")

## Segundos no chão. Sacolinha com item raro espera bem mais.
const LIFE := 120.0
const RARE_LIFE := 600.0
const RESEND := 2.0
const REACH := 3.0
## Largar perto de uma sacolinha que alguém largou junta tudo nela.
const DROP_MERGE := 1.6
const RARE := [
	"dragon_scale", "dragon_fang", "dragon_heart", "troll_skull", "yeti_tusk", "slime_core",
	"cursed_page", "energy_condenser", "eyeball_lens", "obsidian_scale", "soul_ember",
	"alpha_fang", "goblin_badge", "brute_totem", "venom_fang", "marsh_amber",
	"runic_geode", "rift_shard", "ancient_core", "queen_chitin", "lich_phylactery",
	"miner_hammer", "crypt_seal",
]

## id -> {"pos": Vector3, "loot": {res: n}, "items": {id: n}, "rare": bool, "left": float}
var bags := {}
var _nodes := {}
var _counter := 0
var _resend := 0.0
var _open := {}

@onready var director: Node = get_parent()


## Começa a juntar o que o bicho morto vai soltar.
func begin() -> void:
	_open = {"loot": {}, "items": {}, "rare": false}


func add(res: String, amount: int) -> void:
	if amount <= 0 or _open.is_empty() or not GameData.RESOURCES.has(res):
		return
	_open["loot"][res] = int(_open["loot"].get(res, 0)) + amount
	if res in RARE:
		_open["rare"] = true


func add_item(item: String, amount: int) -> void:
	if amount > 0 and not _open.is_empty():
		_open["items"][item] = int(_open["items"].get(item, 0)) + amount
		if GameData.RECIPES.get(item, {}).get("slot", "") == "weapon":
			_open["rare"] = true


## No mundo online cada sacolinha tem dono (a chave do personagem, que resiste a sair e voltar): só
## ele a vê e a pega. A que alguém larga da mochila não tem dono, para poder dar algo a um amigo.
func _is_for(bag: Dictionary, peer: int) -> bool:
	var owner_key := str(bag.get("owner", ""))
	return owner_key.is_empty() or owner_key == str((director.get("_player_keys") as Dictionary).get(peer, ""))


func bags_of(peer: int) -> Dictionary:
	var mine := {}
	for id: int in bags:
		if _is_for(bags[id], peer):
			mine[id] = bags[id]
	return mine


## Teto de coisas na sacolinha aberta (ouro, essência e arma não contam). Sai primeiro o que há de
## sobra; raro só sai por último. Chefe: o teto vale para cada item.
func trim(most: int, each := false) -> void:
	if _open.is_empty():
		return
	var loot: Dictionary = _open["loot"]
	var items: Dictionary = _open["items"]
	if each:
		for part: Dictionary in [loot, items]:
			for key: String in part:
				if not key in GameData.BAG_FREE:
					part[key] = mini(int(part[key]), most)
		return
	while true:
		var total := 0
		var excess := ""
		var weight := -1.0
		for key: String in loot:
			if key in GameData.BAG_FREE:
				continue
			total += int(loot[key])
			var heavy := float(loot[key]) - (100.0 if key in RARE else 0.0)
			if excess.is_empty() or heavy > weight:
				excess = key
				weight = heavy
		for item: String in items:
			total += int(items[item])
		if total <= most or excess.is_empty():
			return
		loot[excess] = int(loot[excess]) - 1
		if loot[excess] <= 0:
			loot.erase(excess)


func _ground(at: Vector3) -> Vector3:
	var ground := WorldTerrain.snap(at, 0.025)
	if absf(at.x + 45.0) < 5.7:
		for z: float in [-76.0, 4.0, 32.0, 96.0, 200.0]:
			if absf(at.z - z) < 1.75:
				ground.y = 0.1
				ground.z = clampf(at.z, z - 1.23, z + 1.23)
				break
	return ground


func end(at: Vector3, boss := false) -> void:
	var bag := _open
	_open = {}
	if bag.is_empty() or (bag["loot"].is_empty() and bag["items"].is_empty()):
		return
	bag["pos"] = _ground(at)
	bag["rare"] = bag["rare"] or boss
	bag["left"] = RARE_LIFE if bag["rare"] else LIFE
	if Online.serving:
		bag["owner"] = str((director.get("_player_keys") as Dictionary).get(int(director.call("actor")), ""))
	_counter += 1
	bags[_counter] = bag
	_broadcast()


## Por que este item não pode ser largado ("" = pode). A tela usa a mesma regra.
func drop_problem(peer: int, item: String) -> String:
	if GameData.RESOURCES.has(item):
		return "Não ocupa espaço / Takes no space" if item in GameData.BAG_FREE else ""
	if item in GameData.CONSUMABLES:
		return ""
	var slot := str(GameData.RECIPES.get(item, {}).get("slot", ""))
	if slot != "weapon":
		return "Armadura, escudo e ferramenta ficam com você / Armor, shields and tools stay with you"
	if director.call("equipped_item", peer, "weapon") == item or director.call("equipped_item", peer, "shield") == item:
		return "Em uso: equipe outra antes / In use: equip another first"
	if director.get("gear_trade").call("locked", peer, item):
		return "Protegida pelo cadeado / Protected by the lock"
	return ""


## Do jogador local: larga `amount` de um item aos pés dele.
func drop(item: String, amount: int) -> void:
	request_drop.rpc_id(1, item, amount)


@rpc("any_peer", "call_local", "reliable")
func request_drop(item: String, amount: int) -> void:
	if not multiplayer.is_server() or not director.call("is_running") or amount < 1:
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = multiplayer.get_unique_id()
	var player := _player_of(peer)
	if player == null or not player.call("is_alive") or not drop_problem(peer, item).is_empty():
		return
	if bool(player.get("swimming")):
		director.call("float_text", player.global_position + Vector3(0, 1.8, 0), "Saia da água para largar / Leave the water first", "hurt")
		return
	var is_material := GameData.RESOURCES.has(item)
	var count := 0
	if is_material:
		var stash: Dictionary = director.get("stash")
		var have := int(stash.get(item, 0))
		count = mini(have, amount)
		if count > 0:
			stash[item] = have - count
	elif item in GameData.CONSUMABLES:
		count = int(director.get("survival").call("take_bag_item", peer, item, amount))
	elif director.call("has_gear", peer, item):
		var gear: Dictionary = director.get("gear")
		var owned: Array = (gear[peer] as Array).duplicate()
		owned.erase(item)
		gear[peer] = owned
		count = 1
	if count <= 0:
		return
	director.set("_dirty", true)
	var ahead: Vector3 = player.call("_facing")
	ahead.y = 0.0
	var at := _ground(player.global_position + ahead.normalized() * 0.8)
	if absf(at.y - player.global_position.y) > 1.2:   # em cima de ponte ou torre
		at.y = player.global_position.y
	var bag := _dropped_near(at)
	if bag.is_empty():
		bag = {"loot": {}, "items": {}, "rare": false, "dropped": true, "pos": at}
		_counter += 1
		bags[_counter] = bag
	var part: Dictionary = bag["loot"] if is_material else bag["items"]
	part[item] = int(part.get(item, 0)) + count
	bag["left"] = RARE_LIFE
	_broadcast()
	if not is_material and bool(director.get("autosave")):
		director.call("save_character", peer)


func _dropped_near(at: Vector3) -> Dictionary:
	for bag: Dictionary in bags.values():
		if bag.get("dropped", false) and (bag["pos"] as Vector3).distance_to(at) < DROP_MERGE:
			return bag
	return {}


func reset() -> void:
	bags.clear()
	_open = {}
	if is_inside_tree() and multiplayer.has_multiplayer_peer():
		_broadcast()
	else:
		_draw(bags)


func snapshot() -> Array:
	return bags.values().duplicate(true)


func restore(saved: Variant) -> void:
	bags.clear()
	if saved is Array:
		for bag: Dictionary in saved:
			_counter += 1
			bags[_counter] = bag.duplicate(true)
			var loot: Dictionary = bags[_counter]["loot"]
			var items: Dictionary = bags[_counter]["items"]
			GameData.convert_retired(loot)
			if items.has("fruit"):   # antes a fruta ia para a bolsa pessoal
				loot["fruit"] = int(loot.get("fruit", 0)) + int(items["fruit"])
				items.erase("fruit")
			bags[_counter]["pos"] = _ground(bag["pos"])
	_broadcast()


## Do jogador local: pede a sacolinha toda (key "") ou só um item dela.
func take(id: int, key := "") -> void:
	request_take.rpc_id(1, id, key)


@rpc("any_peer", "call_local", "reliable")
func request_take(id: int, key: String) -> void:
	if not multiplayer.is_server() or not director.call("is_running") or not bags.has(id):
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = multiplayer.get_unique_id()
	var player := _player_of(peer)
	var bag: Dictionary = bags[id]
	if player == null or bool(player.get("downed")) or not _is_for(bag, peer) \
			or player.global_position.distance_to(bag["pos"]) > REACH:
		return
	var at: Vector3 = bag["pos"]
	var line := 0
	var loot: Dictionary = bag["loot"]
	for res: String in loot.keys():
		if not key.is_empty() and key != res:
			continue
		var amount := int(loot[res])
		if amount <= 0 or not GameData.RESOURCES.has(res):
			continue
		var taken: int = mini(amount, director.call("room_for", res))
		if taken <= 0:
			director.call("float_text", at + Vector3(0, 1.4 + 0.4 * line, 0),
					"Sem espaço: %s ficou na sacolinha" % str(GameData.RESOURCES[res]["name"]).get_slice(" / ", 0).to_lower(), "hurt")
		else:
			director.call("add_resource", res, taken, at + Vector3(0, 1.4 + 0.4 * line, 0))
			if bag.get("dropped", false):   # pegar de volta não é coletar de novo
				var collected: Dictionary = director.get("collected")
				collected[res] = maxi(int(collected.get(res, 0)) - taken, 0)
			director.call("show_loot", at + Vector3(0, 0.5, 0), res)
			if taken == amount:
				loot.erase(res)
			else:
				loot[res] = amount - taken
		line += 1
	var items: Dictionary = bag["items"]
	for item: String in items.keys():
		if not key.is_empty() and key != item:
			continue
		if GameData.RECIPES.get(item, {}).get("slot", "") == "weapon":
			var problem := _dropped_weapon_problem(peer, item) if bag.get("dropped", false) else ""
			if not problem.is_empty():
				director.call("float_text", at + Vector3(0, 1.4 + 0.4 * line, 0), problem, "hurt")
			elif director.call("take_weapon", peer, item, at + Vector3(0, 1.4 + 0.4 * line, 0)):
				director.call("show_loot", at + Vector3(0, 0.5, 0), item)
				items.erase(item)
			line += 1
			continue
		if not item in GameData.CONSUMABLES or int(items[item]) <= 0:
			continue
		var taken_item: int = director.call("give_item", peer, item, int(items[item]))
		if taken_item > 0:
			director.call("show_loot", at + Vector3(0, 0.5, 0), item)
			items[item] = int(items[item]) - taken_item
			if int(items[item]) <= 0:
				items.erase(item)
		else:
			director.call("float_text", at + Vector3(0, 1.4 + 0.4 * line, 0), "Bolsa cheia", "hurt")
		line += 1
	if loot.is_empty() and items.is_empty():
		bags.erase(id)
	_broadcast()


## Arma largada não vira ouro para quem já tem, nem pula o nível de fabricar.
func _dropped_weapon_problem(peer: int, item: String) -> String:
	if director.call("owns_gear", peer, item):
		return "Você já tem esta arma / You already have this weapon"
	var level := int(GameData.RECIPES[item].get("level", 1))
	if int(director.call("level_of", peer)) < level:
		return "Precisa de nível %d / Needs level %d" % [level, level]
	return ""


func _player_of(peer: int) -> Node3D:
	for player: Node in get_tree().get_nodes_in_group("players"):
		if int(player.call("peer_id")) == peer:
			return player
	return null


func _physics_process(delta: float) -> void:
	if bags.is_empty() or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var expired := false
	for id: int in bags.keys():
		bags[id]["left"] = float(bags[id]["left"]) - delta
		if float(bags[id]["left"]) <= 0.0:
			bags.erase(id)
			expired = true
	_resend -= delta
	if expired or _resend <= 0.0:   # o reenvio alcança quem entrou depois
		_broadcast()


func _broadcast() -> void:
	_resend = RESEND
	if not Online.serving:
		_sync_bags.rpc(bags)
		return
	for peer in multiplayer.get_peers():
		_sync_bags.rpc_id(peer, bags_of(peer))


@rpc("authority", "call_local", "reliable")
func _sync_bags(state: Dictionary) -> void:
	if not multiplayer.is_server():
		bags = state
	_draw(state)


func _draw(state: Dictionary) -> void:
	for id: int in _nodes.keys():
		if not state.has(id):
			(_nodes[id] as Node).queue_free()
			_nodes.erase(id)
	for id: int in state:
		if not _nodes.has(id):
			var node: Node3D = LootBag.new()
			node.set("id", id)
			node.set("rare", state[id]["rare"])
			add_child(node)
			node.global_position = state[id]["pos"]
			_nodes[id] = node
