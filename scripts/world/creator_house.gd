extends "res://scripts/world/village.gd"
## Casas inteiras para o Modo Criador, com a mesma receita das casas da vila.


func _ready() -> void:
	pass


## A casa pronta, já fora daqui. Este nó precisa estar na árvore.
func make(w: int, d: int, style: String, floors: int) -> Node3D:
	_rng.seed = w * 31 + d * 7 + floors
	_house(Vector3.ZERO, w, d, 0.0, style, floors, "Casa")
	var house := get_child(get_child_count() - 1) as Node3D
	remove_child(house)
	return house
