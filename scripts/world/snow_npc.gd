extends "res://scripts/world/field_quest_npc.gd"
## Morador das Terras Nevadas. Fala com quem chega perto; dados em scripts/game/snow_people.gd.

var person: Dictionary = {}


func _ready() -> void:
	lines = person["lines"]
	model_id = str(person["model"])
	rest_yaw = float(person["yaw"])
	super()
	display_name = str(person["name"])
	_label.text = display_name.get_slice(" / ", 0)
	var size := float(person.get("size", 1.0))
	get_node("Model").scale = Vector3.ONE * size
	_info["height"] = 1.95 * size
	_label.position.y = 2.5 * size
