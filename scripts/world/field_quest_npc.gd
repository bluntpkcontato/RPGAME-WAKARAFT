extends "res://scripts/world/village_npc.gd"
## NPC de missão secundária encontrado fora da vila. O estado é compartilhado
## pelo sistema de quests, então a conversa funciona igual para todos os peers.

@export var quest_id := "ridge_scout"

## Falas soltas de quem passa perto; vazio = as da batedora.
var lines: Array = []

var _quest_mark: Label3D


func _ready() -> void:
	role = "scout"
	super()
	set_meta("contact", quest_id)
	if not lines.is_empty():
		_info = _info.duplicate()
		_info["lines"] = lines
	var definition: Dictionary = preload("res://scripts/game/quests.gd").SIDE_QUESTS.get(quest_id, {})
	display_name = str(definition.get("npc", display_name))
	_label.text = display_name.get_slice(" / ", 0)
	add_to_group("field_quest_npcs")
	_quest_mark = Label3D.new()
	_quest_mark.text = "!"
	_quest_mark.font_size = 96
	_quest_mark.outline_size = 24
	_quest_mark.modulate = Color("#ffd24a")
	_quest_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_quest_mark.no_depth_test = true
	_quest_mark.position.y = 2.75
	add_child(_quest_mark)


func _offered(director: Node) -> String:
	var quests: Node = director.get("quests")
	if (quests.call("contact_ids", quest_id) as Array).size() < 2:
		return quest_id
	var best := quest_id
	var rank := -1
	for id: String in quests.call("contact_ids", quest_id):
		if int(quests.call("stage_of", id, director)) == 0 and not str(quests.call("level_problem", id, director)).is_empty():
			continue   # sem nível ainda: não chama nem oferece
		var priority := ["done", "active", "new", "ready"].find(quests.call("side_quest_marker_state", id, director))
		if priority > rank:
			best = id
			rank = priority
	return best


func interaction_info(_player: Node) -> Dictionary:
	var director := get_tree().get_first_node_in_group("director")
	if director == null or not bool(director.call("is_running")):
		return {}
	var prompt: Array = director.get("quests").call("side_quest_prompt", _offered(director), director)
	return {"kind": "side_quest", "priority": 2, "hold": 0.3, "text": str(prompt[0]), "ok": true}


func _process(delta: float) -> void:
	super(delta)
	var director := get_tree().get_first_node_in_group("director")
	if director == null or director.get("quests") == null:
		return
	var state := str(director.get("quests").call("side_quest_marker_state", _offered(director), director))
	_quest_mark.visible = state != "done"
	_quest_mark.text = "!" if state == "new" or state == "ready" else "?"
	_quest_mark.modulate = Color("#7cf29c") if state == "ready" else Color("#ffd24a")
	_quest_mark.position.y = 2.75 + sin(Time.get_ticks_msec() * 0.003) * 0.08


@rpc("any_peer", "call_local", "reliable")
func request_talk() -> void:
	if not multiplayer.is_server():
		return
	var director := get_tree().get_first_node_in_group("director")
	if director == null:
		return
	var sender := maxi(multiplayer.get_remote_sender_id(), 1)
	var player: Node3D = director.call("player_for_peer", sender)
	if player == null or player.global_position.distance_to(global_position) > 5.0:
		return
	director.get("quests").call("side_quest_talk", _offered(director), director, global_position)
