extends Node3D
## One build slot of the camp. Shows a glowing blueprint with its cost until
## the group builds it, then the real structure with collision and health.
## Created by the GameDirector with the same name on every peer.

const GameData = preload("res://scripts/game/game_data.gd")
const Models = preload("res://scripts/world/structure_models.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const Fx = preload("res://scripts/combat/fx.gd")

const BUILD_TIME := 2.0
const RESOURCE_NAMES := {"wood": "madeira", "stone": "pedra", "essence": "essência"}

var id := ""
var data: Dictionary = {}
var built := false
var hp := 0.0
var max_hp := 1.0

var _built_root: Node3D
var _ghost_root: Node3D
var _body: StaticBody3D
var _collider: CollisionShape3D
var _label: Label3D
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
	var kind: String = structure["kind"]

	_built_root = LowPoly.group("Built", self)
	var info := Models.build(kind, _built_root, data, false)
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

	_ghost_root = LowPoly.group("Blueprint", self)
	Models.build(kind, _ghost_root, data, true)
	var ghost := LowPoly.unshaded(Color(0.95, 0.84, 0.54, 0.15))
	ghost.no_depth_test = false
	_apply_ghost(_ghost_root, ghost)
	var marker := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.93
	ring.outer_radius = 1.0
	ring.rings = 28
	ring.ring_segments = 3
	marker.mesh = ring
	marker.material_override = LowPoly.unshaded(Color(0.95, 0.82, 0.42, 0.42))
	var span := float(data.get("length", 1.2))
	marker.scale = Vector3(span * 0.55 + 0.4, 0.02, 0.7 if kind == "wall" else span * 0.55 + 0.4)
	marker.position.y = 0.03
	_ghost_root.add_child(marker)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 30
	_label.outline_size = 10
	_label.pixel_size = 0.0075
	_label.modulate = Color(1.0, 0.93, 0.7)
	_label.position = Vector3(0, 2.4 if kind != "tower" else 5.3, 0)
	add_child(_label)
	_bar = LowPoly.health_bar(self, 2.15 if kind != "tower" else 5.1, Color(0.95, 0.7, 0.25), 1.1)
	if kind == "hearth":
		_label.position.y = 1.8
		_bar.set_shader_parameter("visible_alpha", 0.0)
	apply_state({"built": false, "hp": 0.0})


func _apply_ghost(node: Node, mat: Material) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).material_override = mat
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_ghost(child, mat)


func apply_state(state: Dictionary) -> void:
	var was_built := built
	built = bool(state.get("built", false))
	hp = float(state.get("hp", 0.0))
	_built_root.visible = built
	_ghost_root.visible = not built
	if _collider != null:
		_collider.disabled = not built
	_label.text = "" if built else "%s\n%s" % [data["name"], cost_text()]
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	if data["kind"] != "hearth":
		_bar.set_shader_parameter("visible_alpha", 1.0 if built and ratio < 0.995 else 0.0)
		_bar.set_shader_parameter("ratio", ratio)
	if built and not was_built and is_inside_tree():
		Fx.burst(get_parent(), global_position + Vector3(0, 0.6, 0), Color(0.95, 0.85, 0.5), 22, 3.5, 0.1)
		Fx.ring(get_parent(), global_position, 2.2, Color(1.0, 0.9, 0.5, 0.9))
		_built_root.scale = Vector3(1, 0.05, 1)
		var tween := create_tween()
		tween.tween_property(_built_root, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func cost_text() -> String:
	var parts: PackedStringArray = []
	var cost: Dictionary = data.get("cost", {})
	for res: String in cost:
		parts.append("%d %s" % [int(cost[res]), RESOURCE_NAMES.get(res, res)])
	return " · ".join(parts)


func _process(delta: float) -> void:
	_time += delta
	if _ghost_root.visible:
		_ghost_root.position.y = sin(_time * 2.0) * 0.03
		_update_label_proximity()
	if _light != null and built:
		_light.light_energy = _light_energy * (0.88 + 0.12 * sin(_time * 13.0 + id.hash() % 7) * sin(_time * 7.3))


func _update_label_proximity() -> void:
	if _label == null:
		return
	var local_player: Node3D = null
	for p: Node in get_tree().get_nodes_in_group("players"):
		if p.is_multiplayer_authority():
			local_player = p as Node3D
			break
	if local_player == null:
		_label.visible = false
		return
	var dist := distance_to(local_player.global_position)
	var alpha := clampf(1.0 - (dist - 2.4) / 1.8, 0.0, 1.0)
	_label.visible = alpha > 0.02
	if _label.visible:
		_label.modulate.a = alpha
		_label.outline_modulate.a = alpha * 0.95


## Distance from a point to this structure (segment for walls).
func distance_to(point: Vector3) -> float:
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
		"tower":
			return 2.0
		"hearth":
			return 2.2
	return 1.3


## What holding Interact does here for this player. Empty when nothing.
func interaction_info(_player: Node) -> Dictionary:
	if _director == null or not _director.call("is_running"):
		return {}
	if data["kind"] == "hearth":
		if not built:
			return {"kind": "build", "priority": 2, "hold": BUILD_TIME, "text": "Construir %s — %s" % [data["name"], cost_text()], "ok": _director.call("can_afford", data["cost"])}
		if _director.call("hearth_needs_repair"):
			return {"kind": "repair", "priority": 1, "hold": 0.6, "text": "Alimentar a fogueira (1 madeira) / Feed the fire", "ok": _director.call("can_afford", {"wood": 1})}
		if _director.call("can_call_night"):
			return {"kind": "call_night", "priority": 0, "hold": 1.6, "text": "Chamar a noite agora / Call the night now", "ok": true}
		return {}
	if not built:
		return {"kind": "build", "priority": 2, "hold": BUILD_TIME, "text": "Construir %s — %s" % [data["name"], cost_text()], "ok": _director.call("can_afford", data["cost"])}
	if hp < max_hp - 0.5:
		return {"kind": "repair", "priority": 1, "hold": 0.6, "text": "Reparar %s (1 madeira) / Repair" % data["name"], "ok": _director.call("can_afford", {"wood": 1})}
	return {}


@rpc("any_peer", "call_local", "reliable")
func request(action: String) -> void:
	if not multiplayer.is_server() or _director == null:
		return
	var sender := multiplayer.get_remote_sender_id()
	_director.call("handle_site_request", id, action, sender)
