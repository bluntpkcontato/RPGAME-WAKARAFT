extends "res://scripts/world/resource_node.gd"
## Uses the existing host-authoritative resource snapshot/save path.

const Props = preload("res://scripts/world/prop_models.gd")

func interaction_info(player: Node) -> Dictionary:
	if depleted or _get_director() == null or not _director.call("is_running"):
		return {}
	return {"kind": "harvest", "priority": 2, "hold": 0.8,
		"text": "Abrir baú do mirante · 6 essências / Open lookout cache · 6 essence", "ok": _has_tool(player)}


func _has_tool(player: Node) -> bool:
	# Use replicated position: remote player replicas do not simulate the floor
	# on the host. A ground jump is far below this height, even at its apex.
	return player is Node3D and absf(player.global_position.y - global_position.y) < 0.5


## Baú pego não some: fica no lugar, de tampa aberta.
func _show_state(animate: bool) -> void:
	Props.set_chest_open(_visual, depleted, animate)
	var glow := _visual.get_node_or_null("Glow") as Node3D
	if glow != null:
		glow.visible = not depleted


func regrow() -> void:
	# This exploration reward is collected once per world, including after dawn.
	pass
