extends Node3D
const LowPoly = preload("res://scripts/core/low_poly.gd")
const Patrol = preload("res://scripts/world/watch_patrol.gd")
var _reserves: Node3D
var _quests: Node

func _ready() -> void:
	var wood := LowPoly.material("#644b36")
	# Open frontage; posts sit outside the patrol lane.
	for x: float in [-5.0, 5.0]:
		for z: float in [-4.0, 4.0]:
			LowPoly.box(self, wood, Vector3(0.35, 2.4, 0.35), _local_ground(Vector3(x, 0, z)) + Vector3(0, 1.2, 0))
	var shelter := preload("res://scripts/world/camp_shelter.gd").new()
	shelter.name = "WatchShelter"
	shelter.position = _local_ground(Vector3(0, 0, -3))
	add_child(shelter)
	var npc := preload("res://scripts/world/field_quest_npc.gd").new()
	npc.name = "Rovan"
	npc.quest_id = "watch_supplies"
	npc.position = _local_ground(Vector3(-2, 0, 2))
	add_child(npc)
	for i in 2:
		var guard := Patrol.new()
		guard.name = "WatchGuard%d" % i
		guard.title = "Patrulha da Vigia / Watch Patrol"
		guard.model_id = "royal_guard" if i == 0 else "royal_halberd"
		var side := -1.0 if i == 0 else 1.0
		guard.day_route = [_local_ground(Vector3(side * 4, 0, 3)), _local_ground(Vector3(side * 4, 0, 8)), _local_ground(Vector3(side * 2, 0, 8))]
		guard.night_route = [_local_ground(Vector3(side * 4, 0, 3)), _local_ground(Vector3(side * 4, 0, 1))]
		add_child(guard)
	_reserves = LowPoly.group("RestoredSupplies", self)
	for i in 3:
		LowPoly.box(_reserves, wood, Vector3(0.8, 0.7, 0.8), _local_ground(Vector3(2.5, 0, -1.0 + i)) + Vector3(0, 0.35, 0))
	_reserves.visible = false
	var sign := Label3D.new()
	sign.text = "Posto da Vigia / Watch Post"
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0, 3, 0)
	sign.font_size = 40
	add_child(sign)
	call_deferred("_connect_quests")

func _local_ground(offset: Vector3) -> Vector3:
	return to_local(WorldTerrain.snap(to_global(offset)))

func _connect_quests() -> void:
	var wilds := get_tree().get_first_node_in_group("wilds")
	if wilds != null:
		wilds.call("clear_area", global_position + Vector3(0, 0, 2), 9.0)
	var director := get_tree().get_first_node_in_group("director")
	if director == null:
		return
	_quests = director.get("quests")
	_quests.connect("changed", _refresh)
	_refresh()

func _refresh() -> void:
	_reserves.visible = int(_quests.get("side_quest_stage").get("watch_supplies", 0)) == 3
