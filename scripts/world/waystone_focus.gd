extends Node3D
## One physical interaction point of the ruin. The encounter owns its state.

var focus_id := ""
var ruin: Node3D


func _ready() -> void:
	add_to_group("interactable")


func interaction_radius() -> float:
	return 2.05


func distance_to(at: Vector3) -> float:
	return global_position.distance_to(at)


func interaction_info(_player: Node3D) -> Dictionary:
	return ruin.call("interaction_for", focus_id)


@rpc("any_peer", "call_local", "reliable")
func request_use() -> void:
	if multiplayer.is_server():
		ruin.call("use_focus", self, multiplayer.get_remote_sender_id())
