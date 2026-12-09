extends Node3D
class_name WorldManager

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

@onready var players_root: Node3D = $Players
@onready var player_spawner: MultiplayerSpawner = $PlayerSpawner
@onready var spawn_points_root: Node3D = $SpawnPoints
@onready var camera_rig: IsometricCamera = $CameraRig


func _ready() -> void:
	player_spawner.spawn_function = _spawn_player_from_data
	players_root.child_entered_tree.connect(_on_player_node_entered_tree)

	NetworkManager.player_joined.connect(_on_network_player_joined)
	NetworkManager.player_left.connect(_on_network_player_left)
	NetworkManager.session_ended.connect(_on_session_ended)


func _on_network_player_joined(peer_id: int, info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	if players_root.has_node(str(peer_id)):
		return

	var slot: int = int(info.get("slot", 0))
	var spawn_data := {
		"peer_id": peer_id,
		"name": str(info.get("name", "Jogador %d" % (slot + 1))),
		"slot": slot,
		"character": info.get("character", {}),
		"spawn_position": $GameDirector.saved_position(peer_id, _get_spawn_position(slot)),
	}
	player_spawner.spawn(spawn_data)


func _on_network_player_left(peer_id: int) -> void:
	if not multiplayer.is_server():
		return

	var player_node := players_root.get_node_or_null(str(peer_id))
	if player_node != null:
		player_node.queue_free()


func _on_session_ended(_reason: String) -> void:
	camera_rig.set_target(null, false)
	for child in players_root.get_children():
		child.queue_free()


func _spawn_player_from_data(data: Variant) -> Node:
	var payload: Dictionary = data if data is Dictionary else {}
	var peer_id: int = int(payload.get("peer_id", 1))
	var slot: int = int(payload.get("slot", 0))
	var player_name: String = str(payload.get("name", "Jogador"))
	var spawn_pos: Vector3 = payload.get("spawn_position", Vector3(0.0, 0.05, 0.0))

	var player := PLAYER_SCENE.instantiate() as PlayerController
	player.name = str(peer_id)
	player.position = spawn_pos
	player.player_slot = slot
	player.display_name = player_name
	player.character_profile = payload.get("character", {})
	return player


func _on_player_node_entered_tree(node: Node) -> void:
	var player := node as PlayerController
	if player == null:
		return

	if player.name.is_valid_int() and player.name.to_int() == multiplayer.get_unique_id():
		camera_rig.call_deferred("set_target", player, true)


func _get_spawn_position(slot: int) -> Vector3:
	var markers := spawn_points_root.get_children()
	if markers.is_empty():
		return Vector3(0.0, 0.05, 0.0)

	var marker := markers[slot % markers.size()] as Node3D
	if marker == null:
		return Vector3(0.0, 0.05, 0.0)
	return marker.global_position
