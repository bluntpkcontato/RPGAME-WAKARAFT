extends Node3D
## Mural de contratos na praça (abre scripts/ui/quest_board_menu.gd).

const LowPoly = preload("res://scripts/core/low_poly.gd")


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("journal_contacts")
	set_meta("contact", "board")
	add_to_group("quest_board_site")
	var wood := LowPoly.material("#6b4a30")
	var board := LowPoly.material("#a5845a")
	for x: float in [-0.95, 0.95]:
		LowPoly.box(self, wood, Vector3(0.14, 2.3, 0.14), Vector3(x, 1.15, 0))
	LowPoly.box(self, board, Vector3(1.9, 1.15, 0.08), Vector3(0, 1.45, 0))
	LowPoly.box(self, wood, Vector3(2.2, 0.1, 0.4), Vector3(0, 2.15, 0.02), Vector3(-15, 0, 0))
	# Papéis pregados.
	var paper := LowPoly.material("#efe4c8")
	for p: Vector3 in [Vector3(-0.55, 1.65, 0.05), Vector3(0.05, 1.55, 0.05), Vector3(0.6, 1.7, 0.05), Vector3(-0.3, 1.15, 0.05), Vector3(0.45, 1.15, 0.05)]:
		LowPoly.box(self, paper, Vector3(0.42, 0.5, 0.01), p, Vector3(0, 0, randf_range(-6, 6)))
	var sign := Label3D.new()
	sign.text = "Contratos"
	sign.font_size = 48
	sign.outline_size = 10
	sign.pixel_size = 0.006
	sign.position = Vector3(0, 2.55, 0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(sign)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.1, 2.2, 0.3)
	col.shape = shape
	col.position = Vector3(0, 1.1, 0)
	body.add_child(col)
	add_child(body)


func distance_to(point: Vector3) -> float:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func interaction_radius() -> float:
	return 2.6


func interaction_info(_player: Node) -> Dictionary:
	return {"kind": "board", "priority": 2, "hold": 0.25, "text": "Ver contratos do mural", "ok": true}
