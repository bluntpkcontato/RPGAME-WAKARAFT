extends "res://scripts/world/lookout_cache.gd"
## Baú dos lugares novos: uma vez por mundo, como o do mirante.

var words := ""

func interaction_info(player: Node) -> Dictionary:
	if depleted or _get_director() == null or not _director.call("is_running"):
		return {}
	return {"kind": "harvest", "priority": 2, "hold": 0.8, "text": words, "ok": _has_tool(player)}
