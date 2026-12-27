extends Node3D
## Um fogo do jogo: a fogueira da clareira (fixa, chama e aguenta a onda da noite) ou a
## fogueira de acampamento que cada jogador acende com B. O GameDirector cria o nó com o
## mesmo nome em todos os jogadores a partir do estado sincronizado.

const GameData = preload("res://scripts/game/game_data.gd")
const Models = preload("res://scripts/world/structure_models.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")

var id := ""
var data: Dictionary = {}

var _light: OmniLight3D
var _light_energy := 1.0
var _director: Node
var _time := 0.0


func setup(structure_id: String, structure: Dictionary, director: Node) -> void:
	id = structure_id
	data = structure
	_director = director
	name = "Fire_%s_%d" % [id, int(structure.get("lit", 0))]
	position = structure["pos"]
	add_to_group("interactable")
	var kind: String = structure["kind"]
	# Mato e pedrinhas de enfeite saem de baixo do fogo.
	var footprint: Vector2 = structure.get("footprint", Vector2(2, 2))
	var wilds: Node = director.get_tree().get_first_node_in_group("wilds") if director != null and director.is_inside_tree() else null
	if wilds != null:
		wilds.call("clear_area", position, footprint.length() * 0.5 + 0.6)
	var root := LowPoly.group("Built", self)
	_light = Models.build(kind, root, data, false).get("light")
	if _light != null:
		_light_energy = _light.light_energy
	if kind == "campfire" and is_inside_tree():
		PixelFx.emit(get_parent(), global_position + Vector3(0, 0.6, 0), "collect")
		root.scale = Vector3(1, 0.05, 1)
		create_tween().tween_property(root, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _light == null:
		return
	_time += delta
	_light.light_energy = _light_energy * (0.88 + 0.12 * sin(_time * 13.0 + id.hash() % 7) * sin(_time * 7.3))


func distance_to(point: Vector3) -> float:
	if absf(point.y - global_position.y) > 3.5:
		return 999.0
	return Vector2(point.x - global_position.x, point.z - global_position.z).length()


func interaction_radius() -> float:
	return 2.2


## What holding Interact does here for this player. Empty when nothing.
func interaction_info(_player: Node) -> Dictionary:
	if _director == null or not _director.call("is_running"):
		return {}
	if data["kind"] == "campfire":
		return {"kind": "craft", "priority": 2, "hold": 0.25, "text": "Cozinhar poções / Brew potions", "ok": true, "station": "alchemy"}
	if _director.call("hearth_needs_repair"):
		return {"kind": "repair", "priority": 1, "hold": 0.6, "text": "Alimentar a fogueira (1 madeira) / Feed the fire", "ok": _director.call("can_afford", {"wood": 1})}
	if _director.call("can_call_night") or _director.call("can_start_raid"):
		return {"kind": "call_night", "priority": 0, "hold": 1.6, "text": "Chamar a noite e as criaturas / Call the night raid", "ok": true}
	return {}


@rpc("any_peer", "call_local", "reliable")
func request(action: String) -> void:
	if not multiplayer.is_server() or _director == null:
		return
	_director.call("handle_site_request", id, action, multiplayer.get_remote_sender_id())
