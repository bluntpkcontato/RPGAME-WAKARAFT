extends Node3D
## Harvestable tree, stone, mineral vein or plant. Players hold Interact; the host
## counts the swings, pays the group stash and syncs the state to every peer.
## Depleted nodes come back at dawn.

const Fx = preload("res://scripts/combat/fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const OreVisuals = preload("res://scripts/world/ore_visuals.gd")

## Raio (m) dos juncos decorativos que contam como parte da moita de fibra.
const REED_PATCH := 1.8

var resource := "wood"
var max_hits := 4
var hits_left := 4
## Golpes de arma que o objeto ainda aguenta (só no anfitrião): separado da colheita.
var attack_left := 4
var depleted := false
var harvest_yield := 1
var interaction_label := ""

var _visual: Node3D
var _stump: Node3D
var _collider: CollisionShape3D
var _director: Node
var _mesh: Mesh
var _material: Material
var fallen := false
## Tamanho do que sobra em pé (land_harvest.gd aumenta e diminui o visual, não o nó).
var remains_scale := 1.0


static func wrap_visual(visual: Node3D, kind: String, node_name: String, shape: Shape3D, offset: Vector3, hits: int, is_fallen := false) -> Node3D:
	var node := (load("res://scripts/world/resource_node.gd") as GDScript).new() as Node3D
	node.name = node_name
	node.transform = visual.transform
	visual.get_parent().add_child(node)
	node.set("fallen", is_fallen)
	node.call("setup", kind, null, null, shape, offset, hits)
	visual.reparent(node.get_node("Visual"), false)
	visual.transform = Transform3D.IDENTITY
	return node


## mesh: the tree/rock mesh; collider_shape positioned at offset.
func setup(kind_resource: String, mesh: Mesh, material: Material, collider_shape: Shape3D, offset: Vector3, hits: int) -> void:
	resource = kind_resource
	max_hits = hits
	hits_left = hits
	attack_left = hits
	add_to_group("resource_nodes")
	_mesh = mesh
	_material = material
	_visual = LowPoly.group("Visual", self)
	if mesh != null:
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = mesh
		mesh_instance.material_override = material
		_visual.add_child(mesh_instance)
	if collider_shape != null:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.set_meta("resource_node", self)
		_collider = CollisionShape3D.new()
		_collider.shape = collider_shape
		_collider.position = offset
		body.add_child(_collider)
		add_child(body)


func _build_remains() -> void:
	_stump = LowPoly.group("Remains", self)
	_stump.scale = Vector3.ONE * remains_scale
	if resource == "wood" and not fallen:
		var bark := LowPoly.material("#5e422e")
		var ring := LowPoly.material("#c9a77a")
		LowPoly.loft(_stump, bark, [Vector4(0.0, 0.26, 0.26, 0), Vector4(0.28, 0.22, 0.22, 0)], 7)
		LowPoly.loft(_stump, ring, [Vector4(0.28, 0.2, 0.2, 0), Vector4(0.3, 0.19, 0.19, 0)], 7)
	elif resource == "fruit" and _mesh != null:
		var bare_bush := MeshInstance3D.new()
		bare_bush.mesh = _mesh
		bare_bush.material_override = _material
		_stump.add_child(bare_bush)
	elif resource in ["copper", "iron", "crystal"] and scale.x >= 0.48:
		OreVisuals.build_remains(_stump, resource)
	elif resource == "stone" and scale.x >= 0.48:
		var gravel := LowPoly.material("#7d8187")
		for i in 4:
			LowPoly.box(_stump, gravel, Vector3(0.22, 0.12, 0.2), Vector3(cos(i * 1.7) * 0.3, 0.05, sin(i * 1.7) * 0.3), Vector3(0, i * 37.0, 8.0))


func _get_director() -> Node:
	if _director == null and is_inside_tree():
		_director = get_tree().get_first_node_in_group("director")
	return _director


func interaction_radius() -> float:
	if resource == "stone" and scale.x < 0.46:
		return 1.05
	return 1.5 if resource == "wood" else 1.8


func distance_to(point: Vector3) -> float:
	return point.distance_to(global_position)


func interaction_info(player: Node) -> Dictionary:
	if depleted or _get_director() == null or not _director.call("is_running"):
		return {}
	var label := "Cortar árvore / Chop tree" if resource == "wood" else "Quebrar rocha / Mine rock"
	match resource:
		"wood":
			if fallen:
				label = "Recolher madeira do tronco / Gather wood from log"
		"fiber":
			label = "Recolher fibra de junco / Gather reed fiber"
		"mushroom":
			return {"kind": "harvest", "priority": 1, "hold": 0.4, "text": "Colher cogumelos / Pick mushrooms", "ok": true}
		"honey":
			return {"kind": "harvest", "priority": 1, "hold": 0.6, "text": "Tirar favo de mel / Take honeycomb", "ok": true}
		"fruit":
			return {"kind": "harvest", "priority": 1, "hold": 0.42, "text": "Colher frutas / Pick fruit" if interaction_label.is_empty() else interaction_label, "ok": true}
	var tool: String = GameData.RESOURCES.get(resource, {}).get("tool", "")
	if not tool.is_empty():
		var ore_name: String = GameData.RESOURCES[resource]["name"]
		if not _has_tool(player):
			var tool_name: String = GameData.RECIPES[tool]["name"]
			return {"kind": "harvest", "priority": 0, "hold": 0.55, "text": "%s · requer %s / %s · requires %s" % [ore_name.get_slice(" / ", 0), tool_name.get_slice(" / ", 0), ore_name.get_slice(" / ", 1), tool_name.get_slice(" / ", 1)], "ok": false}
		label = "Extrair %s / Mine %s" % [ore_name.get_slice(" / ", 0), ore_name.get_slice(" / ", 1)]
	return {"kind": "harvest", "priority": 0, "hold": 0.55, "text": label if interaction_label.is_empty() else interaction_label, "ok": true}


func _has_tool(player: Node) -> bool:
	var tool: String = GameData.RESOURCES.get(resource, {}).get("tool", "")
	if tool.is_empty():
		return true
	# The pick worn in the equipment slot must be at least the tool's tier.
	return player != null and int(_director.call("equipped_tier", player.call("peer_id"), "pick")) >= int(GameData.RECIPES[tool].get("tier", 1))


@rpc("any_peer", "call_local", "reliable")
func request_harvest() -> void:
	if not multiplayer.is_server() or depleted or _get_director() == null or not _director.call("is_running"):
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	var player: Node3D = _director.call("player_for_peer", sender)
	if player == null or not player.call("is_alive") or distance_to(player.global_position) > interaction_radius() + 1.0 or not _has_tool(player):
		return
	_on_harvest(sender, player)


func _on_harvest(_sender: int, player: Node3D) -> void:
	hits_left -= 1
	if resource == "fruit":
		var picked := 2 + int(GameData.class_perks(str(player.get("class_id"))).get("fruit_bonus", 0))
		_director.call("add_resource", "fruit", picked, global_position + Vector3(0, 1.4, 0))
		_sync.rpc(0, true, true)
		return
	var amount := harvest_yield + int(_director.call("harvest_bonus", player, resource))
	if hits_left <= 0 and max_hits > 1:
		amount += 1
	if resource != "essence":   # os baús do mundo guardam essência e abrem uma vez só
		amount = mini(amount, GameData.DROP_MAX)
	_director.call("add_resource", resource, amount, global_position + Vector3(0, 1.6, 0))
	_sync.rpc(hits_left, hits_left <= 0, true)


## Server: weapon swings and projectiles can break trees and rocks. That only
## destroys them: resources come from request_harvest (Interact) alone.
func hit_from_attack(player: Node3D) -> bool:
	if not multiplayer.is_server() or depleted or _get_director() == null or not _director.call("is_running"):
		return false
	if resource not in ["wood", "stone", "copper", "iron", "crystal"]:
		return false
	if not _has_tool(player):
		return false
	attack_left -= 1
	_sync.rpc(hits_left, attack_left <= 0, true, false)
	return true


@rpc("authority", "call_local", "reliable")
func _sync(hits: int, now_depleted: bool, with_fx: bool, gathered := true) -> void:
	var was_depleted := depleted
	hits_left = hits
	depleted = now_depleted
	_show_state(with_fx)
	if depleted and _stump == null:
		_build_remains()
	if _stump != null:
		_stump.visible = depleted
	if _collider != null:
		_collider.set_deferred("disabled", depleted)
	if resource == "fiber":
		# Os juncos decorativos em volta são iguais aos da moita: somem e voltam com ela.
		get_tree().call_group("wilds", "hide_reeds", global_position, REED_PATCH, depleted)
	if with_fx:
		# Chips at the strike, in the colour of what is being worked.
		var PixelFx = preload("res://scripts/combat/pixel_fx.gd")
		if resource != "essence":
			var fx_kind := "food" if resource in ["fruit", "mushroom", "honey"] else "wood" if resource in ["wood", "fiber"] else "ore" if resource in ["copper", "iron", "crystal"] else "stone"
			PixelFx.emit(get_parent(), global_position + Vector3(0, 0.9, 0), fx_kind)
			var sm := get_node_or_null("/root/SoundManager")
			if sm != null:
				sm.call("harvest", resource, global_position + Vector3(0, 0.9, 0), depleted and not was_depleted)
		if not depleted:
			var tween := create_tween()
			var dir := randf_range(-1.0, 1.0)
			tween.tween_property(_visual, "rotation:z", 0.08 * dir, 0.06)
			tween.tween_property(_visual, "rotation:z", -0.05 * dir, 0.08)
			tween.tween_property(_visual, "rotation:z", 0.0, 0.1)
		elif gathered and not was_depleted:
			PixelFx.emit(get_parent(), global_position + Vector3(0, 1.1, 0), "collect")


## Como o objeto aparece esgotado ou cheio; os baús mudam isto para abrir a tampa.
func _show_state(_animate: bool) -> void:
	_visual.visible = not depleted


## Server: restore at dawn.
func regrow() -> void:
	attack_left = max_hits
	if multiplayer.is_server() and (depleted or hits_left < max_hits):
		_sync.rpc(max_hits, false, false)


func state() -> Array:
	return [hits_left, depleted]


## Regional resource names are established by their owning generator.
func state_key() -> String:
	return "%s/%s" % [get_parent().name, name]


func apply_state(values: Array) -> void:
	_sync(mini(int(values[0]), max_hits), bool(values[1]), false)
