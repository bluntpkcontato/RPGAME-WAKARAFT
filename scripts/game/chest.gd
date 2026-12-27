extends Node
## O baú do Ivo: cada personagem tem o seu, o mesmo na vila, no porto e na neve. Guarda materiais,
## poções, armas e armaduras que não estão em uso. O que está nele não ocupa a mochila, mas também
## não entra na forja nem nas entregas: é preciso retirar antes.
## Mora em progress[peer]["chest"], então vai para a conta e para o mundo junto com o personagem.

const GameData = preload("res://scripts/game/game_data.gd")
const SLOTS := 60
const STACK := 999
const REACH := 5.0
const EMPTY := {"mats": {}, "cons": {}, "gear": []}

@onready var director: Node = get_parent()


## O que está guardado: {"mats": {material: n}, "cons": {poção: n}, "gear": [peças]}.
func of(peer: int) -> Dictionary:
	var saved: Variant = (director.get("progress") as Dictionary).get(peer, {}).get("chest")
	return saved if saved is Dictionary else EMPTY


func holds(peer: int, item: String) -> bool:
	return (of(peer)["gear"] as Array).has(item)


static func used(chest: Dictionary) -> int:
	return (chest["mats"] as Dictionary).size() + (chest["cons"] as Dictionary).size() + (chest["gear"] as Array).size()


## Confere o que veio do arquivo. Peça que também está na mochila fica só na mochila.
static func clean(saved: Variant, owned: Array) -> Dictionary:
	var out := EMPTY.duplicate(true)
	if not saved is Dictionary:
		return out
	for pair: Array in [["mats", GameData.RESOURCES.keys()], ["cons", GameData.CONSUMABLES]]:
		var part: Variant = (saved as Dictionary).get(pair[0])
		if part is Dictionary:
			for id: Variant in part:
				var n: Variant = part[id]
				if id is String and id in pair[1] and (n is int or n is float) and int(n) > 0:
					out[pair[0]][id] = mini(int(n), STACK)
	var pieces: Variant = (saved as Dictionary).get("gear")
	if pieces is Array:
		for item: Variant in pieces:
			if item is String and GameData.RECIPES.has(item) and not owned.has(item) and not (out["gear"] as Array).has(item):
				out["gear"].append(item)
	return out


func near(at: Vector3) -> bool:
	for npc: Node in get_tree().get_nodes_in_group("journal_contacts"):
		if str(npc.get_meta("contact", "")) == "keeper" and (npc as Node3D).global_position.distance_to(at) <= REACH:
			return true
	return false


## Por que este item não vai para o baú ("" = vai).
func store_problem(peer: int, item: String) -> String:
	var chest := of(peer)
	var full := used(chest) >= SLOTS
	if GameData.RESOURCES.has(item):
		if item in GameData.BAG_FREE:
			return "Não ocupa espaço na mochila / Takes no bag space"
		if int(chest["mats"].get(item, 0)) >= STACK:
			return "Já tem %d no baú / Already %d in the chest" % [STACK, STACK]
		return "Baú cheio / Chest full" if full and not chest["mats"].has(item) else ""
	if item in GameData.CONSUMABLES:
		return "Baú cheio / Chest full" if full and not chest["cons"].has(item) else ""
	var slot := str(GameData.RECIPES.get(item, {}).get("slot", ""))
	if slot != "weapon" and slot != "shield" and not GameData.ARMOR_FIELDS.has(slot):
		return "Ferramenta fica com você / Tools stay with you"
	if director.call("equipped_item", peer, slot) == item or director.call("equipped_item", peer, "shield") == item:
		return "Em uso: troque antes de guardar / In use: swap it before storing"
	return "Baú cheio / Chest full" if full else ""


## Por que não dá para retirar agora ("" = dá).
func take_problem(peer: int, item: String) -> String:
	if GameData.RESOURCES.has(item):
		if int(director.call("room_for", item)) > 0:
			return ""
		return "Mochila cheia / Backpack full" if int(director.get("stash").get(item, 0)) <= 0 else "Mochila já tem o máximo / Backpack already holds the maximum"
	if item in GameData.CONSUMABLES:
		return "Bolsa de poções cheia / Potion pouch full" if int(director.get("survival").call("status", peer).get(item, 0)) >= GameData.consumable_cap(item) else ""
	return "Você já tem uma destas / You already have one of these" if director.call("has_gear", peer, item) else ""


func _customer() -> int:
	if not multiplayer.is_server() or not director.call("is_running"):
		return 0
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = multiplayer.get_unique_id()
	var player: Node3D = director.call("player_for_peer", peer)
	if player == null or bool(player.get("downed")) or not player.call("is_alive") or not near(player.global_position):
		return 0
	return peer


## Pedido do jogador: `into` = da mochila para o baú; senão, do baú para a mochila.
@rpc("any_peer", "call_local", "reliable")
func request_move(item: String, amount: int, into: bool) -> void:
	var peer := _customer()
	if peer > 0 and amount > 0 and move(peer, item, amount, into) > 0:
		_saved()


## Todos os materiais de uma vez.
@rpc("any_peer", "call_local", "reliable")
func request_store_materials() -> void:
	var peer := _customer()
	if peer == 0:
		return
	var moved := 0
	for res: String in GameData.RESOURCES:
		moved += move(peer, res, STACK, true)
	if moved > 0:
		_saved()


## Todas as armas e armaduras que não estão em uso.
@rpc("any_peer", "call_local", "reliable")
func request_store_gear() -> void:
	var peer := _customer()
	if peer == 0:
		return
	var moved := 0
	for item: String in (director.get("gear").get(peer, []) as Array).duplicate():
		moved += move(peer, item, 1, true)
	if moved > 0:
		_saved()


## Só no anfitrião. Devolve quantos mudaram de lugar.
func move(peer: int, item: String, amount: int, into: bool) -> int:
	if not (director.get("progress") as Dictionary).has(peer):
		return 0
	if not (store_problem(peer, item) if into else take_problem(peer, item)).is_empty():
		return 0
	var chest := of(peer).duplicate(true)
	var count := 0
	if GameData.RESOURCES.has(item):
		var stash: Dictionary = director.get("stash")
		var kept := int(chest["mats"].get(item, 0))
		count = mini(amount, mini(int(stash.get(item, 0)), STACK - kept) if into else mini(kept, int(director.call("room_for", item))))
		if count <= 0:
			return 0
		stash[item] = int(stash.get(item, 0)) + (-count if into else count)
		_put(chest["mats"], item, kept + (count if into else -count))
	elif item in GameData.CONSUMABLES:
		var survival: Node = director.get("survival")
		var kept := int(chest["cons"].get(item, 0))
		count = int(survival.call("take_bag_item", peer, item, mini(amount, STACK - kept))) if into \
				else int(survival.call("receive_loot", peer, item, mini(amount, kept)))
		if count <= 0:
			return 0
		_put(chest["cons"], item, kept + (count if into else -count))
	else:
		var gear: Dictionary = director.get("gear")
		var owned: Array = (gear.get(peer, []) as Array).duplicate()
		var from: Array = owned if into else chest["gear"]
		if not from.has(item):
			return 0
		pin_worn(peer, str(GameData.RECIPES[item].get("slot", "")))
		from.erase(item)
		(chest["gear"] if into else owned).append(item)
		gear[peer] = owned
		count = 1
	(director.get("progress") as Dictionary)[peer]["chest"] = chest
	director.set("_dirty", true)
	return count


## Tirar ou pôr uma peça na mochila não troca o que está vestido: fixa a escolha atual da vaga.
func pin_worn(peer: int, slot: String) -> void:
	var worn: Dictionary = director.get("equipped_gear")
	if (worn.get(peer, {}) as Dictionary).has(slot):
		return
	var now := str(director.call("equipped_item", peer, slot))
	if not now.is_empty():
		var choice: Dictionary = (worn.get(peer, {}) as Dictionary).duplicate()
		choice[slot] = now
		worn[peer] = choice


func _put(part: Dictionary, item: String, n: int) -> void:
	if n > 0:
		part[item] = n
	else:
		part.erase(item)


## Mundo e personagem gravam juntos logo depois, para nada sumir nem dobrar se o jogo fechar.
func _saved() -> void:
	if bool(director.get("autosave")):
		director.set("_autosave_left", minf(float(director.get("_autosave_left")), 1.0))
