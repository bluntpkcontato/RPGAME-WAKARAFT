extends Node3D
## Mestre Aldren, o Mago da Vila do Ermo: fica na praça e conduz a trama
## "O Selo das Fendas" em 4 atos ligados aos itens dos monstros (Quests.MAGE_QUESTS).

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const HeroAppearance = preload("res://scripts/player/hero_appearance.gd")
const NpcUniform = preload("res://scripts/player/npc_uniform.gd")

const TALK_RADIUS := 3.0

@export var rest_yaw := 0.55

var _label: Label3D
var _mark: Label3D
var _director: Node
var _clock := 0.0
var activity := "study"
var _motion := preload("res://scripts/world/resident_motion.gd").new()
var _practice := 4.0


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("village_npcs")
	add_to_group("journal_contacts")
	set_meta("contact", "mage")
	rotation.y = rest_yaw
	_motion.setup(self)

	var hero := preload("res://scripts/world/tripo_npc_visual.gd").new()
	hero.name = "Model"
	hero.model_id = "mage"
	add_child(hero)

	_label = Label3D.new()
	_label.text = "Mestre Aldren"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.00082
	_label.font_size = 22
	_label.outline_size = 6
	_label.modulate = Color("#9fd8ff")
	_label.position.y = 2.55
	_label.visible = false
	add_child(_label)

	_mark = Label3D.new()
	_mark.text = "!"
	_mark.font_size = 96
	_mark.outline_size = 24
	_mark.modulate = Color("#ffd24a")
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.position.y = 3.0
	add_child(_mark)


func _process(delta: float) -> void:
	_clock += delta
	var nearest: Node3D = null
	var best_d := 6.0
	for p: Node in get_tree().get_nodes_in_group("players"):
		var d := distance_to((p as Node3D).global_position)
		if d < best_d:
			best_d = d
			nearest = p as Node3D
	_label.visible = nearest != null
	var in_talk := _motion.talking(self, delta)
	activity = "study"
	if in_talk:
		activity = "talk"
	elif _director != null and _director.get("phase") == "night":
		activity = "rest"
	else:
		_practice -= delta
		if _practice < 0.8:
			activity = "practice"
		if _practice <= 0.0:
			_practice = 8.0
			$Model.action("cast", 0, 0.75)
			preload("res://scripts/combat/organic_fx.gd").converge(self, global_position - global_basis.z * 0.65 + Vector3.UP * 1.4, Color("#77bdff"), 8, 0.45, 0.7)
	if in_talk:
		pass
	elif nearest != null:
		var to_p := nearest.global_position - global_position
		var target_yaw := atan2(-to_p.x, -to_p.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, minf(delta * 5.0, 1.0))
	else:
		rotation.y = lerp_angle(rotation.y, rest_yaw, minf(delta * 2.5, 1.0))

	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	if _director != null and _director.get("quests") != null:
		var state := str(_director.get("quests").call("mage_marker_state", _director))
		_mark.visible = state != "done"
		if state == "ready":
			_mark.text = "!"
			_mark.modulate = Color("#7cf29c")
		elif state == "new":
			_mark.text = "!"
			_mark.modulate = Color("#ffd24a")
		else:
			_mark.text = "?"
			_mark.modulate = Color("#c8d6e8")
		_mark.position.y = 3.0 + sin(_clock * 3.0) * 0.08


func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func interaction_radius() -> float:
	return TALK_RADIUS


func interaction_info(_player: Node) -> Dictionary:
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	if _director == null or not bool(_director.call("is_running")):
		return {}
	return {"kind": "mage", "priority": 2, "hold": 0.3, "text": "Falar com Aldren / Talk to Aldren", "ok": true}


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
	director.get("quests").call("mage_talk", director, global_position)
