extends Node3D
## A roasting spit over a small fire: a cooking station (the "cooking" recipes
## in the craft menu). Purely a world prop on every peer; the director counts
## it as a station through the "npc_station" group, like the village smith.

const LowPoly = preload("res://scripts/core/low_poly.gd")

## Station kinds this prop provides (read by GameDirector.near_craft_station).
var stations: Array = ["cooking"]
## Draw its own little fire (false when it sits by an existing campfire).
@export var with_fire := true


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("npc_station")
	var wood := LowPoly.material("#6b4a30")
	var dark := LowPoly.material("#3f2c1d")
	for side: float in [-1.0, 1.0]:
		LowPoly.limb(self, wood, Vector3(side * 0.55, 0, 0), Vector3(side * 0.5, 0.95, 0), 0.05, 0.04, 5)
		LowPoly.limb(self, wood, Vector3(side * 0.5, 0.82, 0), Vector3(side * 0.62, 1.05, 0.06), 0.035, 0.025, 4)
		LowPoly.limb(self, wood, Vector3(side * 0.5, 0.82, 0), Vector3(side * 0.4, 1.05, -0.06), 0.035, 0.025, 4)
	LowPoly.limb(self, dark, Vector3(-0.68, 0.9, 0), Vector3(0.68, 0.9, 0), 0.025, 0.025, 5)
	# A fish and a haunch on the spit.
	LowPoly.loft(LowPoly.group("Fish", self, Vector3(-0.2, 0.9, 0)), LowPoly.material("#c98a4e"),
		[Vector4(-0.02, 0.02, 0.05, 0), Vector4(0.1, 0.06, 0.09, 0), Vector4(0.22, 0.02, 0.05, 0)], 6).rotation_degrees = Vector3(0, 0, 90)
	LowPoly.box(self, LowPoly.material("#9c4a2e"), Vector3(0.2, 0.16, 0.16), Vector3(0.22, 0.9, 0))
	if with_fire:
		var stone := LowPoly.material("#77736a")
		for i in 7:
			var a := TAU * float(i) / 7.0
			LowPoly.box(self, stone, Vector3(0.2, 0.14, 0.16), Vector3(cos(a) * 0.42, 0.07, sin(a) * 0.36), Vector3(0, -rad_to_deg(a), 0))
		for i in 3:
			LowPoly.limb(self, dark, Vector3(cos(i * 2.1) * 0.25, 0.05, sin(i * 2.1) * 0.25), Vector3(0, 0.2, 0), 0.04, 0.03, 5)
		LowPoly.box(self, LowPoly.material("#ff8a33", 0.0, 2.2), Vector3(0.22, 0.26, 0.22), Vector3(0, 0.25, 0), Vector3(0, 45, 0))
		var light := OmniLight3D.new()
		light.light_color = Color("#ff9a4a")
		light.light_energy = 1.2
		light.omni_range = 4.5
		light.position = Vector3(0, 0.7, 0)
		add_child(light)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.3, 1.0, 0.7)
	shape.shape = box
	shape.position = Vector3(0, 0.5, 0)
	body.add_child(shape)
	add_child(body)


func interaction_radius() -> float:
	return 2.2


func distance_to(at: Vector3) -> float:
	return Vector2(global_position.x - at.x, global_position.z - at.z).length()


func interaction_info(_player: Node) -> Dictionary:
	var director := get_tree().get_first_node_in_group("director")
	if director == null or not bool(director.call("is_running")):
		return {}
	return {"kind": "craft", "priority": 2, "hold": 0.25, "text": "Cozinhar no espeto / Cook on the spit", "ok": true, "station": "cooking"}
