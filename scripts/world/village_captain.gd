extends "res://scripts/world/village_guard.gd"
## Capitão Tarlon: comanda a guarda e entrega a missão de resgatar os aldeões das
## jaulas goblin (estado em Quests.captain). Também luta se um monstro entrar na vila.


func _ready() -> void:
	role = "captain"
	knight = true
	title = "Capitão Tarlon"
	damage_mult = 1.7
	super()
	add_to_group("interactable")
	add_to_group("journal_contacts")
	set_meta("contact", "captain")


func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func interaction_radius() -> float:
	return 3.0


func interaction_info(_player: Node) -> Dictionary:
	var director := get_tree().get_first_node_in_group("director")
	if director == null or not bool(director.call("is_running")):
		return {}
	var prompt: Array = director.get("quests").call("captain_prompt", director)
	return {"kind": "captain", "priority": 2, "hold": 0.3, "text": str(prompt[0]), "ok": bool(prompt[1])}


@rpc("any_peer", "call_local", "reliable")
func request_talk() -> void:
	if not multiplayer.is_server():
		return
	var director := get_tree().get_first_node_in_group("director")
	if director == null:
		return
	var player: Node3D = director.call("player_for_peer", maxi(multiplayer.get_remote_sender_id(), 1))
	if player == null or player.global_position.distance_to(global_position) > 5.0:
		return
	director.get("quests").call("captain_talk", director, global_position)
