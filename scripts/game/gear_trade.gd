extends Node
## Peças que sobram: vender ao Elfo, recomprar, desmanchar no ferreiro e proteger com cadeado.
## Vale para armas, escudos e armaduras da mochila; ferramenta e peça em uso ficam de fora.
## Mora em progress[peer]["trade"] = {"locked": [peças], "back": [{item, up, enc, price}]}, junto do personagem.

const GameData = preload("res://scripts/game/game_data.gd")
## O Elfo guarda as últimas vendas e devolve pelo mesmo preço.
const BACK_MAX := 12
## Parte do que a peça custou que volta em ouro. Abaixo de 1 sempre: forjar para vender dá prejuízo.
const SELL_GOLD := 0.25
const SELL_MATERIALS := 0.5
## Peça só de missão ou de saque, sem custo na receita: ouro por nível.
const SELL_FOUND := 8
## Parte dos materiais (da peça e das melhorias) que o desmanche devolve.
const SCRAP_SHARE := 0.5
const EMPTY := {"locked": [], "back": []}

@onready var director: Node = get_parent()


func of(peer: int) -> Dictionary:
	var saved: Variant = (director.get("progress") as Dictionary).get(peer, {}).get("trade")
	return saved if saved is Dictionary else EMPTY


static func is_piece(item: String) -> bool:
	var slot := str(GameData.RECIPES.get(item, {}).get("slot", ""))
	return slot in ["weapon", "shield"] or GameData.ARMOR_FIELDS.has(slot)


## Confere o que veio do arquivo.
static func clean(saved: Variant) -> Dictionary:
	var out := EMPTY.duplicate(true)
	if not saved is Dictionary:
		return out
	var locked: Variant = (saved as Dictionary).get("locked")
	if locked is Array:
		for item: Variant in locked:
			if item is String and is_piece(item) and not (out["locked"] as Array).has(item):
				out["locked"].append(item)
	var back: Variant = (saved as Dictionary).get("back")
	if back is Array:
		for sale: Variant in back:
			if out["back"].size() < BACK_MAX and sale is Dictionary and sale.get("item") is String and is_piece(sale["item"]):
				var up: Variant = sale.get("up", 0)
				var enc := str(sale.get("enc", ""))
				var fixed := {"item": sale["item"], "up": clampi(int(up), 0, GameData.UPGRADE_MAX) if up is int or up is float else 0,
						"enc": enc if GameData.ENCHANTS.has(enc) else ""}
				fixed["price"] = sell_value(fixed["item"], fixed["up"], fixed["enc"])
				out["back"].append(fixed)
	return out


## Tudo que foi gasto em melhoria e encanto na peça.
static func _spent(item: String, up: int, enc: String) -> Dictionary:
	var total := {}
	var bills: Array = range(up).map(func(step: int) -> Dictionary: return GameData.upgrade_cost(item, step))
	if GameData.ENCHANTS.has(enc):
		bills.append(GameData.ENCHANTS[enc]["cost"])
	for bill: Dictionary in bills:
		for res: String in bill:
			total[res] = int(total.get(res, 0)) + int(bill[res])
	return total


static func _recipe_value(item: String) -> float:
	var value := 0.0
	var bill: Dictionary = GameData.RECIPES.get(item, {}).get("cost", {})
	for res: String in bill:
		value += int(bill[res]) * (SELL_GOLD if res == "gold" else SELL_MATERIALS * GameData.elf_sell_price(res))
	return value


static func sell_value(item: String, up := 0, enc := "") -> int:
	var value := _recipe_value(item)
	var spent := _spent(item, up, enc)
	for res: String in spent:
		value += int(spent[res]) * (SELL_GOLD if res == "gold" else SELL_MATERIALS * GameData.elf_sell_price(res))
	if (GameData.RECIPES.get(item, {}).get("cost", {}) as Dictionary).is_empty() or GameData.SETS.get(GameData.RECIPES[item].get("set", ""), {}).get("quest_only", false):
		value = maxf(value, SELL_FOUND * GameData.gear_level(item) + value - _recipe_value(item))
	return maxi(1, floori(value))


## O que o ferreiro devolve: metade dos materiais e essência pelo nível da peça. Ouro não volta.
static func scrap_yield(item: String, up := 0, enc := "") -> Dictionary:
	var total := _spent(item, up, enc)
	var cost: Dictionary = GameData.RECIPES.get(item, {}).get("cost", {})
	for res: String in cost:
		total[res] = int(total.get(res, 0)) + int(cost[res])
	var out := {}
	for res: String in total:
		var back := floori(int(total[res]) * SCRAP_SHARE)
		if res != "gold" and back > 0:
			out[res] = back
	out["essence"] = int(out.get("essence", 0)) + maxi(1, ceili(GameData.gear_level(item) / 2.0))
	return out


func locked(peer: int, item: String) -> bool:
	return (of(peer)["locked"] as Array).has(item)


func value_of(peer: int, item: String) -> int:
	return sell_value(item, int(director.call("item_upgrade", peer, item)), str(director.call("item_enchant", peer, item)))


func yield_of(peer: int, item: String) -> Dictionary:
	return scrap_yield(item, int(director.call("item_upgrade", peer, item)), str(director.call("item_enchant", peer, item)))


## Por que não dá para se desfazer desta peça ("" = dá).
func part_problem(peer: int, item: String) -> String:
	if not is_piece(item):
		return "Ferramenta fica com você / Tools stay with you"
	if not director.call("has_gear", peer, item):
		return "Não está na mochila / Not in the backpack"
	var slot := str(GameData.RECIPES[item]["slot"])
	if director.call("equipped_item", peer, slot) == item or director.call("equipped_item", peer, "shield") == item:
		return "Em uso: troque antes / In use: swap it first"
	var other: Variant = (director.get("progress") as Dictionary).get(peer, {}).get("swap_gear")
	if other is Dictionary and (other as Dictionary).values().has(item):
		return "É a arma do seu outro estilo / It is your other style's weapon"
	if locked(peer, item):
		return "Protegida pelo cadeado / Protected by the lock"
	return ""


## Por que o desmanche não sai agora ("" = sai).
func scrap_problem(peer: int, item: String, at: Vector3) -> String:
	if not director.call("_near_smith_or_mage", at):
		return "Vá até Bruno na vila / Visit Bruno in the village"
	var problem := part_problem(peer, item)
	if not problem.is_empty():
		return problem
	var gains := yield_of(peer, item)
	for res: String in gains:
		if int(director.call("room_for", res)) < int(gains[res]):
			return "Sem espaço na mochila para o material / No room in the backpack for the materials"
	return ""


func rebuy_problem(peer: int, item: String) -> String:
	for sale: Dictionary in of(peer)["back"]:
		if sale["item"] == item:
			if director.call("owns_gear", peer, item):
				return "Você já tem uma destas / You already have one of these"
			if int(director.get("stash").get("gold", 0)) < int(sale["price"]):
				return "Ouro insuficiente / Not enough gold"
			return ""
	return "O Elfo não tem mais esta peça / The Elf no longer has this piece"


func _customer(at_elf := true) -> int:
	if not multiplayer.is_server() or not director.call("is_running"):
		return 0
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = multiplayer.get_unique_id()
	var player: Node3D = director.call("player_for_peer", peer)
	if player == null or bool(player.get("downed")) or not player.call("is_alive") \
			or (at_elf and not director.call("near_traveling_elf", player.global_position)):
		return 0
	return peer


@rpc("any_peer", "call_local", "reliable")
func request_sell(item: String) -> void:
	var peer := _customer()
	if peer == 0 or not part_problem(peer, item).is_empty():
		return
	var sale := {"item": item, "up": int(director.call("item_upgrade", peer, item)), "enc": str(director.call("item_enchant", peer, item)), "price": value_of(peer, item)}
	_remove(peer, item)
	var mine := of(peer).duplicate(true)
	mine["back"] = ([sale] + (mine["back"] as Array).filter(func(old: Dictionary) -> bool: return old["item"] != item)).slice(0, BACK_MAX)
	_store(peer, mine)
	var stash: Dictionary = director.get("stash")
	stash["gold"] = int(stash.get("gold", 0)) + int(sale["price"])
	_done(peer, "+%d ouro / gold" % int(sale["price"]), "gold")


@rpc("any_peer", "call_local", "reliable")
func request_rebuy(item: String) -> void:
	var peer := _customer()
	if peer == 0 or not rebuy_problem(peer, item).is_empty():
		return
	var mine := of(peer).duplicate(true)
	var sale: Dictionary = (mine["back"] as Array).filter(func(old: Dictionary) -> bool: return old["item"] == item)[0]
	mine["back"].erase(sale)
	_store(peer, mine)
	var stash: Dictionary = director.get("stash")
	stash["gold"] = int(stash["gold"]) - int(sale["price"])
	director.get("chest").call("pin_worn", peer, str(GameData.RECIPES[item]["slot"]))
	var gear: Dictionary = director.get("gear")
	gear[peer] = (gear.get(peer, []) as Array) + [item]
	_note(peer, "gear_upgrades", item, int(sale["up"]))
	_note(peer, "gear_enchants", item, str(sale["enc"]))
	_done(peer, "-%d ouro / gold" % int(sale["price"]), "gold")


@rpc("any_peer", "call_local", "reliable")
func request_scrap(item: String) -> void:
	var peer := _customer(false)
	if peer == 0 or not scrap_problem(peer, item, (director.call("player_for_peer", peer) as Node3D).global_position).is_empty():
		return
	var gains := yield_of(peer, item)
	_remove(peer, item)
	var stash: Dictionary = director.get("stash")
	for res: String in gains:
		stash[res] = int(stash.get(res, 0)) + int(gains[res])
	_done(peer, "+%d essência / essence" % int(gains["essence"]), "essence")


@rpc("any_peer", "call_local", "reliable")
func request_lock(item: String, on: bool) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = multiplayer.get_unique_id()
	if not is_piece(item) or not director.call("owns_gear", peer, item):
		return
	var mine := of(peer).duplicate(true)
	mine["locked"].erase(item)
	if on:
		mine["locked"].append(item)
	_store(peer, mine)
	director.set("_dirty", true)


## A peça sai da mochila sem mexer no que está vestido, e leva melhoria e encanto embora.
func _remove(peer: int, item: String) -> void:
	director.get("chest").call("pin_worn", peer, str(GameData.RECIPES[item]["slot"]))
	var gear: Dictionary = director.get("gear")
	var owned: Array = (gear.get(peer, []) as Array).duplicate()
	owned.erase(item)
	gear[peer] = owned
	_note(peer, "gear_upgrades", item, 0)
	_note(peer, "gear_enchants", item, "")


func _note(peer: int, book: String, item: String, value: Variant) -> void:
	var all: Dictionary = director.get(book)
	var mine: Dictionary = (all.get(peer, {}) as Dictionary).duplicate()
	if value:
		mine[item] = value
	else:
		mine.erase(item)
	all[peer] = mine


func _store(peer: int, mine: Dictionary) -> void:
	(director.get("progress") as Dictionary)[peer]["trade"] = mine


## Conta e mundo gravam juntos já: senão a peça vendida voltava de um dos dois ao reabrir.
func _done(peer: int, text: String, style: String) -> void:
	var player: Node3D = director.call("player_for_peer", peer)
	director.call("float_text", player.global_position + Vector3(0, 1.65, 0), text, style)
	director.set("_dirty", true)
	if bool(director.get("autosave")):
		director.call("save_character", peer)
		director.set("_autosave_left", minf(float(director.get("_autosave_left")), 1.0))
