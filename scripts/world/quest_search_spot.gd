extends Node3D
## Ponto de investigação ligado a uma quest de busca. A decoração permanece no
## mapa, mas só vira interação quando o jogador aceitou a missão certa.

const LowPoly = preload("res://scripts/core/low_poly.gd")
const FarQuests = preload("res://scripts/game/far_quests.gd")

@export var quest_id := "ridge_scout"

var clue_step := -1
var _label: Label3D
var _key_visual: Node3D


func _ready() -> void:
	add_to_group("interactable")
	_label = Label3D.new()
	_label.text = "?"
	_label.font_size = 58
	_label.outline_size = 14
	_label.modulate = Color("#ffd96a")
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position = Vector3(0, 1.05, 0)
	_label.visible = false
	add_child(_label)
	var gold := LowPoly.material("#f1c75b", 0.0, 1.1)
	_key_visual = LowPoly.group("LostKey", self)
	if clue_step >= 0:
		var leather := LowPoly.material("#743921")
		var paper := LowPoly.material("#ffedc4")
		if clue_step == 2:
			LowPoly.box(_key_visual, leather, Vector3(0.84, 0.46, 0.56), Vector3(0, 0.23, 0))
			for x in [-0.26, 0.26]:
				LowPoly.box(_key_visual, gold, Vector3(0.06, 0.49, 0.59), Vector3(x, 0.245, 0))
			LowPoly.box(_key_visual, gold, Vector3(0.13, 0.14, 0.06), Vector3(0, 0.29, 0.29))
		else:
			if clue_step == 1:
				LowPoly.box(_key_visual, leather, Vector3(0.68, 0.09, 0.46), Vector3(0, 0.05, 0))
			LowPoly.box(_key_visual, paper, Vector3(0.54, 0.04, 0.36), Vector3(0, 0.04 + 0.09 * clue_step, 0))
			LowPoly.box(_key_visual, leather, Vector3(0.10, 0.03, 0.10 + 0.26 * clue_step), Vector3(0, 0.07 + 0.09 * clue_step, 0))
		return
	LowPoly.box(_key_visual, gold, Vector3(0.12, 0.48, 0.05), Vector3(0, 0.24, 0))
	LowPoly.box(_key_visual, gold, Vector3(0.32, 0.08, 0.05), Vector3(0.12, 0.46, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.07
	ring.outer_radius = 0.13
	ring.rings = 8
	ring.ring_segments = 6
	var ring_mesh := MeshInstance3D.new()
	ring_mesh.mesh = ring
	ring_mesh.material_override = gold
	ring_mesh.position = Vector3(-0.03, 0.58, 0)
	ring_mesh.rotation_degrees.x = 90.0
	_key_visual.add_child(ring_mesh)
	if quest_id == "caravan_goods":
		for child in _key_visual.get_children():
			child.queue_free()
		LowPoly.box(_key_visual, LowPoly.material("#987345"), Vector3(0.65, 0.45, 0.5), Vector3(0, 0.225, 0))
		LowPoly.box(_key_visual, gold, Vector3(0.68, 0.06, 0.53), Vector3(0, 0.3, 0))
	_key_visual.visible = false


func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func interaction_radius() -> float:
	return 2.2


func interaction_info(_player: Node) -> Dictionary:
	var director := get_tree().get_first_node_in_group("director")
	if director == null or not bool(director.call("is_running")):
		return {}
	if clue_step >= 0:
		var mystery := int(director.get("quests").get("mystery"))
		if clue_step == 2 and mystery < 2:
			return {"kind": "side_quest_search", "priority": 3, "hold": 0.45, "text": "Examinar cofre trancado / Examine locked chest", "ok": true}
		if mystery != clue_step:
			return {}
		var unlocked: bool = clue_step != 2 or director.get("phase") == "night"
		var words := ["Ler carta lacrada / Read sealed letter", "Ler livro de vigílias / Read vigil book", "Abrir cofre / Unlock chest"]
		return {"kind": "side_quest_search", "priority": 3, "hold": 0.45, "text": words[clue_step] if unlocked else "A fechadura espera a noite / Wait for night", "ok": unlocked}
	var prompt: Array = director.get("quests").call("side_quest_search_prompt", quest_id, director)
	if not bool(prompt[1]):
		return {}
	return {"kind": "side_quest_search", "priority": 3, "hold": 0.55, "text": str(prompt[0]), "ok": true}


func _process(_delta: float) -> void:
	var director := get_tree().get_first_node_in_group("director")
	if director == null or director.get("quests") == null:
		return
	if clue_step >= 0:
		var quests: Node = director.get("quests")
		_key_visual.visible = int(quests.get("mystery")) <= clue_step
		_label.visible = int(quests.get("mystery")) == clue_step and (quests.get("discovered") as Dictionary).has("echo") and FarQuests.close_by(self)
		return
	var state := str(director.get("quests").call("side_quest_marker_state", quest_id, director))
	var active := state == "active"
	_key_visual.visible = active or state == "new"
	_label.visible = active and FarQuests.close_by(self)


@rpc("any_peer", "call_local", "reliable")
func request_search() -> void:
	if not multiplayer.is_server():
		return
	var director := get_tree().get_first_node_in_group("director")
	if director == null:
		return
	var sender := maxi(multiplayer.get_remote_sender_id(), 1)
	var player: Node3D = director.call("player_for_peer", sender)
	if player == null or player.get("downed") or not director.call("is_running") or player.global_position.distance_to(global_position) > 3.0:
		return
	if clue_step == 2 and int(director.get("quests").get("mystery")) < 2:
		director.get("quests").call("examine_locked_chest", director)
		return
	if clue_step >= 0:
		director.get("quests").call("investigate", clue_step, director, global_position)
		return
	director.get("quests").call("side_quest_search", quest_id, director, global_position)
