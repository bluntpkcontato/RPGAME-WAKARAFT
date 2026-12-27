extends Node
## Shared discovered waystones. Server validates both ends of every journey.

const Online := preload("res://scripts/multiplayer/online_state.gd")
const POINTS := {
	"village": {"name": "Vila / Village", "pos": Vector3(-188, 0, 8)},
	"caravan": {"name": "Pomar / Orchard", "pos": Vector3(-98, 0, 18)},
	"watch": {"name": "Posto da Vigia / Watch Post", "pos": Vector3(93, 0, -76)},
	"ruins": {"name": "Clareira Antiga / Ancient Clearing", "pos": Vector3(21, 0, 114)},
	"harbor": {"name": "Porto da Foz / Rivermouth Harbor", "pos": Vector3(16, 0, 302)},
	"falls": {"name": "Cachoeira da Nascente / Headwater Falls", "pos": Vector3(-28, 0, -168)},
	"tower": {"name": "Torre dos Cristais / Crystal Tower", "pos": Vector3(116, 0, -158)},
	"snow": {"name": "Vila Galhada / Antler Village", "pos": Vector3(-61, 0, -845)},
	"mill": {"name": "Moinho dos Ventos / Windmill Hamlet", "pos": Vector3(-171, 0, 211)},
}

## No mundo online cada personagem descobre os seus marcos.
var _solo := {"unlocked": {}}
var unlocked: Dictionary:
	get: return _me()["unlocked"]
	set(value): _me()["unlocked"] = value


func _me() -> Dictionary:
	var director := get_parent()
	return director.call("own", "travel", _solo, {"unlocked": {}}) if director != null and director.has_method("own") else _solo


func _publish() -> void:
	if not Online.serving:
		_sync.rpc(snapshot())
	elif int(get_parent().call("actor")) in multiplayer.get_peers():
		_sync.rpc_id(int(get_parent().call("actor")), snapshot())


func _ready() -> void:
	add_to_group("fast_travel")

func snapshot() -> Array:
	return unlocked.keys()

func restore(data: Variant) -> void:
	unlocked.clear()
	if data is Array:
		for id: Variant in data:
			if POINTS.has(str(id)):
				unlocked[str(id)] = true

func send_to(peer_id: int) -> void:
	_sync.rpc_id(peer_id, snapshot())

func unlock_all() -> void:
	for id: String in POINTS:
		unlocked[id] = true
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_publish()

@rpc("authority", "call_local", "reliable")
func _sync(ids: Array) -> void:
	restore(ids)

func activate(id: String, peer_id: int) -> void:
	if not multiplayer.is_server() or not POINTS.has(id):
		return
	var director := get_parent()
	var player: Node3D = director.call("player_for_peer", peer_id)
	var stone := get_tree().get_first_node_in_group("travel_" + id) as Node3D
	if player == null or stone == null or player.global_position.distance_to(stone.global_position) > 4.0:
		return
	if not unlocked.has(id):
		unlocked[id] = true
		_publish()
		director.set("_dirty", true)
		director.call("tell", "built", "Marco descoberto: %s" % POINTS[id]["name"])
	_open_menu.rpc_id(peer_id, id)

@rpc("authority", "call_local", "reliable")
func _open_menu(id: String) -> void:
	get_tree().call_group("fast_travel_menu", "open_for", id)

@rpc("any_peer", "call_local", "reliable")
func request_travel(source_id: String, target_id: String) -> void:
	var peer_id := maxi(multiplayer.get_remote_sender_id(), 1)
	var is_gm := bool(get_parent().call("is_gm_account", peer_id))
	if not multiplayer.is_server() or not POINTS.has(source_id) or not POINTS.has(target_id) or source_id == target_id:
		return
	if not is_gm and (not unlocked.has(source_id) or not unlocked.has(target_id)):
		return
	var player: Node3D = get_parent().call("player_for_peer", peer_id)
	var source := get_tree().get_first_node_in_group("travel_" + source_id) as Node3D
	var target := get_tree().get_first_node_in_group("travel_" + target_id) as Node3D
	if player == null or source == null or target == null or player.global_position.distance_to(source.global_position) > 4.0:
		return
	if not is_gm:
		for enemy: Node in get_tree().get_nodes_in_group("enemies"):
			if enemy.call("is_alive") and ((enemy as Node3D).global_position.distance_to(source.global_position) < 14.0 or (enemy as Node3D).global_position.distance_to(target.global_position) < 12.0):
				get_parent().rpc_id(peer_id, "_rpc_event", "warning", "Inimigos próximos impedem a viagem / Nearby enemies block travel")
				return
	var arrival := WorldTerrain.snap(target.global_position + Vector3(0, 0, 2.6)) + Vector3.UP * 0.1
	carry(player, peer_id, arrival)


## Leva um jogador já conferido pelo servidor (marcos e Passagem Gélida).
func carry(player: Node3D, peer_id: int, at: Vector3) -> void:
	player.global_position = at
	_arrive.rpc_id(peer_id, at)
	get_parent().set("_dirty", true)

@rpc("authority", "call_local", "reliable")
func _arrive(at: Vector3) -> void:
	for player: Node in get_tree().get_nodes_in_group("players"):
		if player.is_multiplayer_authority():
			(player as Node3D).global_position = at
			break
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_2d", "teleport")
