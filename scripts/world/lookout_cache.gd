extends "res://scripts/world/resource_node.gd"
## Uses the existing host-authoritative resource snapshot/save path.

func interaction_info(player: Node) -> Dictionary:
	if depleted or _get_director() == null or not _director.call("is_running"):
		return {}
	return {"kind": "harvest", "priority": 2, "hold": 0.8,
		"text": "Abrir baú do mirante · 6 essências / Open lookout cache · 6 essence", "ok": _has_tool(player)}


func _has_tool(player: Node) -> bool:
	# Use replicated position: remote player replicas do not simulate the floor
	# on the host. A ground jump is far below this height, even at its apex.
	return player is Node3D and absf(player.global_position.y - global_position.y) < 0.5


func regrow() -> void:
	# This exploration reward is collected once per world, including after dawn.
	pass
