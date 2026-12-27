extends RefCounted
## Porta de entrada de acertos, bloqueios, esquivas, passos, coleta e mortes. Poeira, lascas e
## faíscas vêm do OrganicFx (iluminadas pela cena); o clarão e as peças que brilham, do GameVfx.
## Cada máquina cria os seus a partir de eventos pequenos: nenhuma partícula passa pela rede.

const GameVfx = preload("res://scripts/combat/game_vfx.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const MAX_ALIVE := 48


static func has_kind(kind: String) -> bool:
	return GameVfx.has_kind(kind) or kind in OrganicFx.REPLACES


static func emit(parent: Node, at: Vector3, kind: String, facing := Vector3.ZERO) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var alive := parent.get_tree().get_nodes_in_group("pixel_fx").size()
	# Passos nunca tomam o lugar de um acerto ou de um poder.
	if alive >= MAX_ALIVE or (kind == "step_dust" and alive >= MAX_ALIVE / 2):
		return
	var handled := OrganicFx.companion(parent, at, kind, facing)
	if GameVfx.has_kind(kind):
		GameVfx.emit(parent, at, kind, facing)
	elif not handled:
		GameVfx.emit(parent, at, "impact", facing)
