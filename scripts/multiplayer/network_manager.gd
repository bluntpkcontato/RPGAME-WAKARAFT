extends Node

const CharacterCatalog = preload("res://scripts/player/character_catalog.gd")
const DEFAULT_PORT: int = 7000
const MAX_PLAYERS: int = 4
## Each computer keeps one random id, so a world can recognize the player
## behind a character even after a rename. Only the host ever sees it.
const PLAYER_ID_PATH := "user://player_id.cfg"

signal session_started(is_host: bool)
## Emitted while the connection is still open, right before leaving: the host
## saves the world here.
signal session_ending
signal session_ended(reason: String)
signal connection_failed(reason: String)
signal player_joined(peer_id: int, info: Dictionary)
signal player_left(peer_id: int)
signal players_changed(players: Dictionary)

var players: Dictionary = {}
var local_player_name: String = "Aventureiro"
var _local_character: Dictionary = {}
var current_port: int = DEFAULT_PORT
var _is_session_active: bool = false
var _player_uids: Dictionary = {} # host only: {peer_id: uid}
var _local_uid := ""


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_session_active() -> bool:
	return _is_session_active


func host_game(
	port: int = DEFAULT_PORT,
	player_name: String = "Host",
	character: Dictionary = {}
) -> Error:
	if _is_session_active:
		leave_game("")

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		var msg := "Não foi possível abrir a porta %d (erro %d)." % [port, err]
		connection_failed.emit(msg)
		return err

	multiplayer.multiplayer_peer = peer
	current_port = port
	local_player_name = _sanitize_name(player_name, "Host")
	_is_session_active = true
	players.clear()
	_player_uids.clear()
	_player_uids[1] = local_uid()

	var host_info := {
		"name": local_player_name,
		"slot": 0,
		"character": CharacterCatalog.normalize(character),
	}
	players[1] = host_info

	session_started.emit(true)
	player_joined.emit(1, host_info)
	players_changed.emit(players.duplicate(true))
	return OK


func join_game(
	address: String = "127.0.0.1",
	port: int = DEFAULT_PORT,
	player_name: String = "Jogador",
	character: Dictionary = {}
) -> Error:
	if _is_session_active:
		leave_game("")

	var clean_address := address.strip_edges()
	if clean_address.is_empty():
		clean_address = "127.0.0.1"

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_address, port)
	if err != OK:
		var msg := "Não foi possível iniciar conexão com %s:%d (erro %d)." % [clean_address, port, err]
		connection_failed.emit(msg)
		return err

	multiplayer.multiplayer_peer = peer
	current_port = port
	local_player_name = _sanitize_name(player_name, "Jogador")
	_local_character = CharacterCatalog.normalize(character)
	players.clear()
	return OK


func leave_game(reason: String = "") -> void:
	var was_active := _is_session_active
	if was_active:
		session_ending.emit()
	_is_session_active = false

	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

	players.clear()
	_player_uids.clear()
	players_changed.emit({})
	if was_active:
		session_ended.emit(reason)


func get_player_info(peer_id: int) -> Dictionary:
	return players.get(peer_id, {})


## The computer id a peer sent when it joined (host only; "" if unknown).
func player_uid(peer_id: int) -> String:
	return _player_uids.get(peer_id, "")


## This computer's id, created on first use and kept in user://.
func local_uid() -> String:
	if not _local_uid.is_empty():
		return _local_uid
	var config := ConfigFile.new()
	if config.load(PLAYER_ID_PATH) == OK:
		_local_uid = _clean_uid(str(config.get_value("player", "id", "")))
	if _local_uid.is_empty():
		_local_uid = Crypto.new().generate_random_bytes(16).hex_encode()
		config.set_value("player", "id", _local_uid)
		config.save(PLAYER_ID_PATH)
	return _local_uid


static func _clean_uid(raw: String) -> String:
	var uid := raw.strip_edges().to_lower()
	if uid.length() < 8 or uid.length() > 64:
		return ""
	for c in uid:
		if not c in "0123456789abcdef":
			return ""
	return uid


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	if players.has(peer_id):
		players.erase(peer_id)
		player_left.emit(peer_id)
		_player_uids.erase(peer_id)
		_sync_after_disconnect.call_deferred()


func _sync_after_disconnect() -> void:
	# ENet can report several disconnects in one poll. Send after the closed peers are removed.
	if not _is_session_active or not multiplayer.is_server():
		return
	if multiplayer.get_peers().is_empty():
		players_changed.emit(players.duplicate(true))
	else:
		_sync_players.rpc(players)


func _on_connected_to_server() -> void:
	_is_session_active = true
	session_started.emit(false)
	_register_player_on_server.rpc_id(1, local_player_name, _local_character, local_uid())


func _on_connection_failed() -> void:
	_is_session_active = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	connection_failed.emit("Falha ao conectar ao host / Connection failed.")


func _on_server_disconnected() -> void:
	leave_game("Host desconectado / Host disconnected.")


@rpc("any_peer", "call_remote", "reliable")
func _register_player_on_server(requested_name: String, requested_character: Dictionary, uid := "") -> void:
	if not multiplayer.is_server():
		return

	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id <= 1 or players.has(sender_id):
		return

	if players.size() >= MAX_PLAYERS:
		multiplayer.multiplayer_peer.disconnect_peer(sender_id)
		return

	var slot := _allocate_free_slot()
	var info := {
		"name": _sanitize_name(requested_name, "Jogador %d" % (slot + 1)),
		"slot": slot,
		"character": CharacterCatalog.normalize(requested_character),
	}
	players[sender_id] = info
	_player_uids[sender_id] = _clean_uid(uid)
	player_joined.emit(sender_id, info)
	_sync_players.rpc(players)


@rpc("authority", "call_local", "reliable")
func _sync_players(synced_players: Dictionary) -> void:
	players = synced_players.duplicate(true)
	players_changed.emit(players.duplicate(true))


func _allocate_free_slot() -> int:
	var used: Dictionary = {}
	for peer_id in players:
		var info: Dictionary = players[peer_id]
		used[int(info.get("slot", 0))] = true

	for slot in range(MAX_PLAYERS):
		if not used.has(slot):
			return slot
	return 0


func _sanitize_name(raw_name: String, fallback: String) -> String:
	var trimmed := raw_name.strip_edges().left(20)
	return fallback if trimmed.is_empty() else trimmed
