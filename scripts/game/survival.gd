extends Node3D
## Poções, curativos e técnica de cada um: o anfitrião guarda, os clientes recebem cópias.

const Data = preload("res://scripts/game/game_data.gd")
const DEFAULT_STATUS := {
	"health_potion": 0, "mana_potion": 0, "strength_potion": 0, "defense_potion": 0,
	"regen_elixir": 0, "fire_ward_potion": 0,
	"bandage": 0, "antidote": 0, "technique": false, "starter_kit": false,
}

var _characters := {}
var _sync_time := 0.0
var _dirty := false
var _potion_uses := {}
var _mana_potion_uses := {}

@onready var _director := get_parent()


func reset() -> void:
	_characters = {}
	_sync_time = 0.0
	_dirty = false
	_potion_uses.clear()
	_mana_potion_uses.clear()


func status(peer: int) -> Dictionary:
	return _characters.get(peer, DEFAULT_STATUS)


func join_peer(peer: int, saved: Variant) -> void:
	var record: Dictionary = saved if saved is Dictionary else {}
	# Mundo antigo: a fruta da bolsa pessoal virou ingrediente do estoque.
	var fruit := int(_number(record.get("fruit"), 0.0))
	if fruit > 0:
		var stash: Dictionary = _director.get("stash")
		stash["fruit"] = int(stash.get("fruit", 0)) + fruit
		record.erase("fruit")
	var data := {"technique": record.get("technique") == true, "starter_kit": true}
	for item: String in Data.CONSUMABLES:
		data[item] = clampi(int(_number(record.get(item), 0.0)), 0, Data.consumable_cap(item))
	if record.get("starter_kit") != true:
		for item: String in Data.STARTER_KIT:
			data[item] = maxi(int(data[item]), int(Data.STARTER_KIT[item]))
	elif not record.has("mana_potion"):
		data["mana_potion"] = maxi(int(data["mana_potion"]), int(Data.STARTER_KIT["mana_potion"]))
	_characters[peer] = data
	_dirty = true


func remove_peer(peer: int) -> void:
	_characters.erase(peer)
	_potion_uses.erase(peer)
	_mana_potion_uses.erase(peer)
	_dirty = true


func send_to(peer: int) -> void:
	_receive_snapshot.rpc_id(peer, _characters)


func store_potion(peer: int, item := "health_potion") -> void:
	if multiplayer.is_server() and _characters.has(peer):
		var data: Dictionary = _characters[peer]
		data[item] = mini(int(data.get(item, 0)) + 1, Data.consumable_cap(item))
		_dirty = true


func receive_loot(peer: int, item: String, count: int) -> int:
	if not multiplayer.is_server() or not _characters.has(peer) or count <= 0 or not item in Data.CONSUMABLES:
		return 0
	var data: Dictionary = _characters[peer]
	var amount := clampi(Data.consumable_cap(item) - int(data.get(item, 0)), 0, count)
	if amount > 0:
		data[item] = int(data.get(item, 0)) + amount
		_dirty = true
	return amount


## Remove até `count` unidades de um item da bolsa pessoal (poções) para venda.
func take_bag_item(peer: int, item: String, count := 1) -> int:
	if not multiplayer.is_server() or not _characters.has(peer) or count < 1:
		return 0
	var data: Dictionary = _characters[peer]
	var have := int(data.get(item, 0))
	var taken := mini(have, count)
	if taken <= 0:
		return 0
	data[item] = have - taken
	_dirty = true
	return taken


## Drinks a strength or defense potion from the bag ("strength" / "defense").
@rpc("any_peer", "call_local", "reliable")
func request_buff_potion(buff: String) -> void:
	if not multiplayer.is_server() or not _director.call("is_running") or not Data.BUFF_POTIONS.has(buff):
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	var data: Dictionary = _characters[peer]
	var item: String = Data.BUFF_POTIONS[buff]
	if int(data.get(item, 0)) < 1:
		return
	data[item] = int(data[item]) - 1
	_director.call("start_buff", peer, buff)
	_director.rpc("_fx_pixel", player.global_position + Vector3(0, 1.4, 0), "snd_drink")
	_dirty = true


## The first-aid item Z would use now: antidote when poisoned, else a bandage
## when hurt and not already bandaged. "" when neither helps.
func aid_choice(peer: int, hurt: bool) -> String:
	var data := status(peer)
	if float(_director.call("buff_left", peer, "poison")) > 0.0 and int(data.get("antidote", 0)) > 0:
		return "antidote"
	if hurt and int(data.get("bandage", 0)) > 0 and float(_director.call("buff_left", peer, "bandage")) <= 0.0:
		return "bandage"
	return ""


## Z: first aid. item "" lets the host choose; the bag can name one.
@rpc("any_peer", "call_local", "reliable")
func request_aid(item := "") -> void:
	if not multiplayer.is_server() or not _director.call("is_running"):
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	var hurt := float(player.get("health")) < float(player.get("max_health")) - 0.5
	if item.is_empty():
		item = aid_choice(peer, hurt)
	var data: Dictionary = _characters[peer]
	if not item in Data.AID_ITEMS or int(data.get(item, 0)) < 1:
		return
	if item == "bandage" and (not hurt or float(_director.call("buff_left", peer, "bandage")) > 0.0):
		return
	data[item] = int(data[item]) - 1
	if item == "antidote":
		_director.call("cure_poison", peer)
	else:
		_director.call("set_status", peer, "bandage", Data.BANDAGE_SECONDS)
	_dirty = true


@rpc("any_peer", "call_local", "reliable")
func request_potion() -> void:
	if not multiplayer.is_server() or not _director.call("is_running"):
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	var data: Dictionary = _characters[peer]
	var now := Time.get_ticks_msec()
	if data["health_potion"] < 1 or float(player.get("health")) >= float(player.get("max_health")) - 0.5 or now < int(_potion_uses.get(peer, 0)):
		return
	_potion_uses[peer] = now + 750
	data["health_potion"] -= 1
	_director.rpc("_fx_pixel", player.global_position + Vector3(0, 1.4, 0), "snd_drink")
	player.call("heal_from_server", Data.HEALTH_POTION_HEAL * (1.0 + float(_director.call("group_stat", "potion_heal_pct"))))
	_dirty = true


@rpc("any_peer", "call_local", "reliable")
func request_mana_potion() -> void:
	if not multiplayer.is_server() or not _director.call("is_running"):
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	var data: Dictionary = _characters[peer]
	var now := Time.get_ticks_msec()
	if int(data.get("mana_potion", 0)) < 1 or float(player.get("mana")) >= float(player.get("max_mana")) - 0.5 or now < int(_mana_potion_uses.get(peer, 0)):
		return
	_mana_potion_uses[peer] = now + 750
	data["mana_potion"] = int(data["mana_potion"]) - 1
	_director.rpc("_fx_pixel", player.global_position + Vector3(0, 1.4, 0), "snd_drink")
	player.call("restore_mana_from_server", Data.MANA_POTION_RESTORE)
	_dirty = true


@rpc("any_peer", "call_local", "reliable")
func request_learn_technique() -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", peer)
	if player == null or not player.call("is_alive") or not _characters.has(peer):
		return
	if not str(_director.call("technique_learning_problem", peer, player.global_position)).is_empty():
		return
	_characters[peer]["technique"] = true
	_dirty = true


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or not _director.call("is_running"):
		return
	_sync_time += delta
	if _dirty and _sync_time >= 0.16:
		_sync_time = 0.0
		_dirty = false
		if not multiplayer.get_peers().is_empty():
			_receive_snapshot.rpc(_characters)


@rpc("authority", "call_remote", "reliable")
func _receive_snapshot(people: Dictionary) -> void:
	_characters = people


func _number(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) and is_finite(float(value)) else fallback
