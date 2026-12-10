extends Node3D
## One structure of the camp. Players place these freely in build mode (B); the
## GameDirector creates the node with the same name on every peer once the host
## accepts the placement. The stone hearth is the only fixed site: it upgrades
## the starting campfire in place. Nothing here is drawn until it exists, so the
## map has no holograms, rings or floating labels outside build mode.

const GameData = preload("res://scripts/game/game_data.gd")
const Models = preload("res://scripts/world/structure_models.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const Fx = preload("res://scripts/combat/fx.gd")

const BUILD_TIME := 2.0

var id := ""
var data: Dictionary = {}
var built := false
var hp := 0.0
var max_hp := 1.0

var _built_root: Node3D
var _body: StaticBody3D
var _collider: CollisionShape3D
var _roof: Node3D
var _door: Node3D
var _door_collision: CollisionShape3D
var _door_closed := false
var _bar: ShaderMaterial
var _light: OmniLight3D
var _light_energy := 1.0
var _director: Node
var _time := 0.0


func setup(structure_id: String, structure: Dictionary, director: Node) -> void:
	id = structure_id
	data = structure
	_director = director
	name = "Build_" + id
	position = structure["pos"]
	rotation_degrees.y = float(structure.get("yaw", 0.0))
	max_hp = float(structure.get("health", 100.0))
	add_to_group("interactable")
	add_to_group("camp_structures")
	var kind: String = structure["kind"]
	# Decorative wild plants and rocks under the footprint step aside.
	var footprint: Vector2 = GameData.BUILDABLES.get(kind, {}).get("footprint", Vector2(2, 2))
	var wilds: Node = director.get_tree().get_first_node_in_group("wilds") if director != null and director.is_inside_tree() else null
	if wilds != null:
		wilds.call("clear_area", position, footprint.length() * 0.5 + 0.6)

	_built_root = LowPoly.group("Built", self)
	var info := Models.build(kind, _built_root, data, false)
	_roof = info.get("roof")
	_door = info.get("door")
	_light = info.get("light")
	if _light != null:
		_light_energy = _light.light_energy
	if info.get("shape") != null:
		_body = StaticBody3D.new()
		_body.name = "Body"
		_body.collision_layer = 1
		_body.collision_mask = 0
		_body.set_meta("structure_id", id)
		_collider = CollisionShape3D.new()
		_collider.shape = info["shape"]
		_collider.position = info["offset"]
		_body.add_child(_collider)
		_built_root.add_child(_body)
	if info.has("walls"):
		var cabin_body := StaticBody3D.new()
		cabin_body.collision_mask = 0
		cabin_body.set_meta("structure_id", id)
		for wall: Array in info["walls"]:
			var box := BoxShape3D.new()
			box.size = wall[1]
			var collision := CollisionShape3D.new()
			collision.shape = box
			collision.position = wall[0]
			cabin_body.add_child(collision)
		_built_root.add_child(cabin_body)
		var door_body := StaticBody3D.new()
		door_body.collision_mask = 0
		door_body.set_meta("structure_id", id)
		var door_shape := BoxShape3D.new()
		door_shape.size = Vector3(1.07, 1.78, 0.15)
		_door_collision = CollisionShape3D.new()
		_door_collision.shape = door_shape
		_door_collision.position = Vector3(0.505, 0.89, 0)
		_door_collision.disabled = true
		door_body.add_child(_door_collision)
		_door.add_child(door_body)
	var bar_height: float = {"tower": 5.1, "tent": 2.5}.get(kind, 2.15)
	_bar = LowPoly.health_bar(self, bar_height, Color(0.95, 0.7, 0.25), 1.1)
	_bar.set_shader_parameter("visible_alpha", 0.0)
	apply_state({"built": kind != "hearth", "hp": max_hp})


func apply_state(state: Dictionary) -> void:
	var was_built := built
	built = bool(state.get("built", false))
	hp = float(state.get("hp", 0.0))
	_built_root.visible = built
	if _door != null:
		_door_closed = bool(state.get("door_closed", false))
		_door.rotation.y = 0.0 if _door_closed else PI * 0.5
		_door_collision.set_deferred("disabled", not built or not _door_closed)
	if _collider != null:
		_collider.disabled = not built
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	if data["kind"] != "hearth":
		_bar.set_shader_parameter("visible_alpha", 1.0 if built and ratio < 0.995 else 0.0)
		_bar.set_shader_parameter("ratio", ratio)
	if built and not was_built and is_inside_tree():
		Fx.burst(get_parent(), global_position + Vector3(0, 0.6, 0), Color(0.95, 0.85, 0.5), 18, 3.0, 0.1)
		_built_root.scale = Vector3(1, 0.05, 1)
		var tween := create_tween()
		tween.tween_property(_built_root, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func cost_text() -> String:
	return cost_string(data.get("cost", {}))


static func cost_string(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for res: String in cost:
		var label: String = GameData.RESOURCES.get(res, {}).get("name", res)
		parts.append("%d %s" % [int(cost[res]), label.get_slice(" / ", 0).to_lower()])
	return " · ".join(parts)


func _process(delta: float) -> void:
	_time += delta
	if _light != null and built:
		_light.light_energy = _light_energy * (0.88 + 0.12 * sin(_time * 13.0 + id.hash() % 7) * sin(_time * 7.3))
	if _roof != null:
		var player: Node3D = _director.call("player_for_peer", multiplayer.get_unique_id())
		var here := to_local(player.global_position) if player != null else Vector3.INF
		_roof.visible = absf(here.x) > 1.83 or absf(here.z) > 1.85


## Distance from a point to this structure (segment for walls).
func distance_to(point: Vector3) -> float:
	if absf(point.y - global_position.y) > 3.5:
		return 999.0
	var flat := point
	flat.y = 0.0
	if data["kind"] == "wall":
		var seg := segment()
		var ab: Vector3 = seg[1] - seg[0]
		var t := clampf((flat - seg[0]).dot(ab) / ab.length_squared(), 0.0, 1.0)
		return flat.distance_to(seg[0] + ab * t)
	var here := global_position
	here.y = 0.0
	return flat.distance_to(here)


func segment() -> Array[Vector3]:
	var half := float(data.get("length", 0.0)) * 0.5
	var axis := global_basis.x.normalized()
	var center := global_position
	center.y = 0.0
	return [center - axis * half, center + axis * half]


func interaction_radius() -> float:
	match data["kind"]:
		"wall":
			return 1.4
		"tower", "tent":
			return 2.0
		"cabin":
			return 2.8
		"workbench", "forge", "chest", "alchemy":
			return 1.6
		"hearth":
			return 2.2
	return 1.3


## What holding Interact does here for this player. Empty when nothing.
func interaction_info(player: Node) -> Dictionary:
	if _director == null or not _director.call("is_running"):
		return {}
	var guardian := player != null and str(player.get("class_id")) == "guardian"
	if data["kind"] == "hearth":
		if not built:
			return {"kind": "build", "priority": 2, "hold": BUILD_TIME, "text": "Reforçar a fogueira com pedra — %s" % cost_text(), "ok": _director.call("can_afford", data["cost"])}
		if _director.call("hearth_needs_repair"):
			return {"kind": "repair", "priority": 1, "hold": 0.6, "text": "Alimentar a fogueira (1 madeira) / Feed the fire", "ok": _director.call("can_afford", {"wood": 1})}
		if _director.call("can_call_night"):
			return {"kind": "call_night", "priority": 0, "hold": 1.6, "text": "Chamar a noite agora / Call the night now", "ok": true}
		return {}
	if built and data["kind"] == "cabin" and player is Node3D and by_door(player.global_position):
		var label := "Abrir porta / Open door" if _door_closed else "Fechar porta / Close door"
		return {"kind": "door", "priority": 2, "hold": 0.3, "text": label, "ok": true}
	if built and hp < max_hp - 0.5:
		var label := "Reforçar" if guardian else "Reparar"
		return {"kind": "repair", "priority": 1, "hold": 0.45 if guardian else 0.6, "text": "%s %s (1 madeira) / Repair" % [label, str(data["name"]).split(" / ")[0]], "ok": _director.call("can_afford", {"wood": 1})}
	if built and data["kind"] in ["workbench", "forge", "alchemy"]:
		var verb := "Preparar poções / Brew potions" if data["kind"] == "alchemy" else "Fabricar / Craft"
		return {"kind": "craft", "priority": 1, "hold": 0.25, "text": verb, "ok": true}
	if built and data["kind"] == "beacon" and _director.call("can_start_raid"):
		return {"kind": "call_night", "priority": 1, "hold": 1.6, "text": "Invocar incursão / Summon raid", "ok": true}
	return {}


func by_door(pos: Vector3) -> bool:
	var local := to_local(pos)
	return Vector2(local.x, local.z).distance_to(Vector2(0, 1.7)) <= 1.28


func door_is_clear() -> bool:
	for player: Node3D in get_tree().get_nodes_in_group("players"):
		var local := to_local(player.global_position)
		if absf(local.x) < 0.86 and absf(local.z - 1.7) < 0.4:
			return false
	return true


@rpc("any_peer", "call_local", "reliable")
func request(action: String) -> void:
	if not multiplayer.is_server() or _director == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	_director.call("handle_site_request", id, action, sender)
