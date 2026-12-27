extends "res://scripts/world/lookout_cache.gd"

func interaction_info(player: Node) -> Dictionary:
	if depleted or _get_director() == null or not _director.call("is_running"):
		return {}
	return {"kind": "harvest", "priority": 2, "hold": 0.8,
		"text": "Abrir tesouro da nascente · 12 essências / Open hidden treasure · 12 essence", "ok": _has_tool(player)}
