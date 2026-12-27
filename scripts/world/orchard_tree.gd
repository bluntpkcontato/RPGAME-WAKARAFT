extends Node3D

var fruit_id := "apple"
var _ready_at := 0

func _ready() -> void:
	add_to_group("interactable")
	var model := (load("res://assets/world/incoming_tripo/%s_tree.glb" % fruit_id) as PackedScene).instantiate()
	add_child(model)

func distance_to(at: Vector3) -> float:
	return Vector2(at.x - global_position.x, at.z - global_position.z).length()

func interaction_radius() -> float:
	return 3.2

func interaction_info(_player: Node) -> Dictionary:
	var available := Time.get_ticks_msec() >= _ready_at
	return {"kind": "orchard_fruit", "priority": 1, "hold": 0.7, "text": "Colher %s / Pick fruit" % {"apple": "maçãs", "orange": "laranjas", "pear": "peras"}.get(fruit_id, "frutas"), "ok": available}

@rpc("any_peer", "call_local", "reliable")
func request_pick() -> void:
	if not multiplayer.is_server() or Time.get_ticks_msec() < _ready_at:
		return
	var director := get_tree().get_first_node_in_group("director")
	var player: Node3D = director.call("player_for_peer", maxi(multiplayer.get_remote_sender_id(), 1))
	if player == null or distance_to(player.global_position) > 3.6:
		return
	_ready_at = Time.get_ticks_msec() + 90000
	director.call("add_resource", "fruit", 2, global_position + Vector3(0, 2.4, 0))
