extends Node3D
## Harvestable tree or boulder. Players hold Interact next to it; the server
## counts the swings, pays the group stash and syncs the state to every peer.
## Depleted nodes come back at dawn.

const Fx = preload("res://scripts/combat/fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const GameData = preload("res://scripts/game/game_data.gd")

var resource := "wood"
var max_hits := 4
var hits_left := 4
var depleted := false

var _visual: Node3D
var _stump: Node3D
var _collider: CollisionShape3D
var _director: Node


## mesh: the tree/rock mesh; collider_shape positioned at offset.
func setup(kind_resource: String, mesh: Mesh, material: Material, collider_shape: Shape3D, offset: Vector3, hits: int) -> void:
	resource = kind_resource
	max_hits = hits
	hits_left = hits
	add_to_group("interactable")
	add_to_group("resource_nodes")
	_visual = LowPoly.group("Visual", self)
	if mesh != null:
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = mesh
		mesh_instance.material_override = material
		_visual.add_child(mesh_instance)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	_collider = CollisionShape3D.new()
	_collider.shape = collider_shape
	_collider.position = offset
	body.add_child(_collider)
	add_child(body)
	_stump = LowPoly.group("Remains", self)
	if resource == "wood":
		var bark := LowPoly.material("#5e422e")
		var ring := LowPoly.material("#c9a77a")
		LowPoly.loft(_stump, bark, [Vector4(0.0, 0.26, 0.26, 0), Vector4(0.28, 0.22, 0.22, 0)], 7)
		LowPoly.loft(_stump, ring, [Vector4(0.28, 0.2, 0.2, 0), Vector4(0.3, 0.19, 0.19, 0)], 7)
	elif resource != "fiber":
		var gravel := LowPoly.material("#7d8187")
		for i in 4:
			LowPoly.box(_stump, gravel, Vector3(0.22, 0.12, 0.2), Vector3(cos(i * 1.7) * 0.3, 0.05, sin(i * 1.7) * 0.3), Vector3(0, i * 37.0, 8.0))
	_stump.visible = false


func _get_director() -> Node:
	if _director == null and is_inside_tree():
		_director = get_tree().get_first_node_in_group("director")
	return _director


func interaction_radius() -> float:
	return 1.5 if resource == "wood" else 1.8


func distance_to(point: Vector3) -> float:
	var a := point
	a.y = 0.0
	var b := global_position
	b.y = 0.0
	return a.distance_to(b)


func interaction_info(player: Node) -> Dictionary:
	if depleted or _get_director() == null or not _director.call("is_running"):
		return {}
	var label := "Cortar árvore / Chop tree" if resource == "wood" else "Quebrar rocha / Mine rock"
	if resource == "fiber":
		label = "Recolher fibra de junco / Gather reed fiber"
	var tool: String = GameData.RESOURCES[resource].get("tool", "")
	if not tool.is_empty():
		var ore_name: String = GameData.RESOURCES[resource]["name"]
		if not _has_tool(player):
			var tool_name: String = GameData.RECIPES[tool]["name"]
			return {"kind": "harvest", "priority": 0, "hold": 0.55, "text": "%s · requer %s / %s · requires %s" % [ore_name.get_slice(" / ", 0), tool_name.get_slice(" / ", 0), ore_name.get_slice(" / ", 1), tool_name.get_slice(" / ", 1)], "ok": false}
		label = "Extrair %s / Mine %s" % [ore_name.get_slice(" / ", 0), ore_name.get_slice(" / ", 1)]
	return {"kind": "harvest", "priority": 0, "hold": 0.55, "text": label, "ok": true}


func _has_tool(player: Node) -> bool:
	var tool: String = GameData.RESOURCES[resource].get("tool", "")
	return tool.is_empty() or (player != null and _director.call("has_gear", player.call("peer_id"), tool))


@rpc("any_peer", "call_local", "reliable")
func request_harvest() -> void:
	if not multiplayer.is_server() or depleted or _get_director() == null or not _director.call("is_running"):
		return
	var sender := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", sender)
	if player == null or not player.call("is_alive") or distance_to(player.global_position) > interaction_radius() + 1.0 or not _has_tool(player):
		return
	hits_left -= 1
	var amount := 1 + int(_director.call("harvest_bonus", player, resource))
	if hits_left <= 0:
		amount += 2
	_director.call("add_resource", resource, amount, global_position + Vector3(0, 1.6, 0))
	_sync.rpc(hits_left, hits_left <= 0, true)


@rpc("authority", "call_local", "reliable")
func _sync(hits: int, now_depleted: bool, with_fx: bool) -> void:
	var was_depleted := depleted
	hits_left = hits
	depleted = now_depleted
	_visual.visible = not depleted
	_stump.visible = depleted
	_collider.set_deferred("disabled", depleted and resource != "wood")
	if with_fx:
		# Pixel chips at the strike; trees also shed leaves from the canopy.
		var PixelFx = preload("res://scripts/combat/pixel_fx.gd")
		var fx_kind := "wood" if resource in ["wood", "fiber"] else "ore" if resource in ["copper", "iron", "crystal"] else "stone"
		PixelFx.emit(get_parent(), global_position + Vector3(0, 0.9, 0), fx_kind)
		if resource == "wood" and not depleted:
			PixelFx.emit(get_parent(), global_position + Vector3(0, 2.2, 0), "wood")
		var chip: Color = GameData.RESOURCES[resource]["color"]
		if not depleted:
			var tween := create_tween()
			var dir := randf_range(-1.0, 1.0)
			tween.tween_property(_visual, "rotation:z", 0.08 * dir, 0.06)
			tween.tween_property(_visual, "rotation:z", -0.05 * dir, 0.08)
			tween.tween_property(_visual, "rotation:z", 0.0, 0.1)
		elif not was_depleted:
			Fx.burst(get_parent(), global_position + Vector3(0, 1.5, 0), Color(0.35, 0.55, 0.3) if resource == "wood" else chip, 24, 4.0, 0.16)


## Server: restore at dawn.
func regrow() -> void:
	if multiplayer.is_server() and (depleted or hits_left < max_hits):
		_sync.rpc(max_hits, false, false)


func state() -> Array:
	return [hits_left, depleted]


## Regional resource names are established by their owning generator.
func state_key() -> String:
	return "%s/%s" % [get_parent().name, name]


func apply_state(values: Array) -> void:
	_sync(int(values[0]), bool(values[1]), false)
