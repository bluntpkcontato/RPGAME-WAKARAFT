extends SceneTree
## Verifies the 3D terrain relief, mountains, climbing-ready stepped mesas,
## waterbeds, HeightMapShape3D alignment, entity grounding, and slope building rules.

var _failures := 0


func _initialize() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Freya"
	hud.port_input.text = "57477"
	hud.start_host()
	await _frames(10)

	var ground := current_scene.get_node_or_null("Ground") as StaticBody3D
	var mesh_node := ground.get_node_or_null("MeshInstance3D") as MeshInstance3D if ground != null else null
	var col_node := ground.get_node_or_null("CollisionShape3D") as CollisionShape3D if ground != null else null
	_check(mesh_node != null and mesh_node.mesh is ArrayMesh, "Ground uses sculpted ArrayMesh")
	_check(col_node != null and col_node.shape is ConcavePolygonShape3D, "Ground collider is the drawn terrain mesh (trimesh)")

	var space := ground.get_world_3d().direct_space_state
	var spots := [
		["Clearing valley", Vector2(0.0, 0.0), -0.05, 0.05, true],
		["Riverbed basin", Vector2(-45.0, 0.0), -0.30, -0.10, false],
		["Bridge west bank", Vector2(-51.5, 4.0), -0.05, 0.08, true],
		["Pond basin", Vector2(105.0, 52.0), -0.30, -0.10, false],
		["Village terrace", Vector2(-196.0, 4.0), 2.50, 2.70, true],
		["Waystone courtyard", Vector2(28.0, 113.0), 2.70, 2.90, true],
		["Ridge Lookout plateau", Vector2(101.0, -90.0), 4.40, 4.60, true],
		["Serra da Caverna ridge", Vector2(42.0, -74.0), 6.0, 15.0, true],
		["Outer Cordillera NW", Vector2(-248.0, -148.0), 11.0, 32.0, true],
	]
	for entry: Array in spots:
		var p2: Vector2 = entry[1]
		var qh := WorldTerrain.height_at(p2.x, p2.y)
		_check(qh >= float(entry[2]) and qh <= float(entry[3]), "%s height (%.2f m) in expected range [%.2f, %.2f]" % [entry[0], qh, entry[2], entry[3]])
		if bool(entry[4]):
			var ray := PhysicsRayQueryParameters3D.create(Vector3(p2.x, 45.0, p2.y), Vector3(p2.x, -10.0, p2.y), 1)
			var hit := space.intersect_ray(ray)
			_check(not hit.is_empty() and absf(float(hit["position"].y) - qh) < 0.18, "%s HeightMap raycast agrees with WorldTerrain.height_at" % entry[0])

	# Verify all 4 climbing mesas have mid rest ledge + summit + steep climbable flanks.
	for form: Dictionary in WorldTerrain.CLIMB_FORMATIONS:
		var c: Vector2 = form["center"]
		var summit_y := WorldTerrain.height_at(c.x, c.y)
		var ledge_r := (float(form["summit_base"]) + float(form["shelf_top"])) * 0.5
		var ledge_y := WorldTerrain.height_at(c.x + ledge_r, c.y)
		var slope_wall_r := (float(form["summit_top"]) + float(form["summit_base"])) * 0.5
		var climbable := WorldTerrain.is_climbable_cliff(c.x + slope_wall_r, c.y)
		_check(summit_y >= float(form["summit_h"]) - 0.15, "%s summit reaches %.1f m (got %.2f)" % [form["id"], form["summit_h"], summit_y])
		_check(absf(ledge_y - float(form["shelf_h"])) < 0.35, "%s rest ledge sits around %.1f m" % [form["id"], form["shelf_h"]])
		_check(climbable, "%s cliff face registers as climbable" % form["id"])

	# Dog & Frontier village must stand on Village Terrace (~2.6 m).
	var dog := current_scene.find_child("Dog", true, false) as Node3D
	_check(dog != null and absf(dog.global_position.y - WorldTerrain.VILLAGE_H) < 0.25, "Village dog grounded on elevated Village terrace")

	# Slope rejection on steep cliff vs allowing flat plateau build.
	var director := current_scene.get_node("GameDirector")
	var player := current_scene.get_node("Players/1") as CharacterBody3D
	director.set("autosave", false)
	var spire: Vector2 = WorldTerrain.CLIMB_FORMATIONS[0]["center"]
	var wall_spot := Vector3(spire.x + 5.5, WorldTerrain.height_at(spire.x + 5.5, spire.y), spire.y)
	player.global_position = wall_spot + Vector3(2.0, 0.5, 0.0)
	var steep_err := str(director.call("placement_problem", "workbench", wall_spot, 0.0, player.global_position))
	_check("inclina" in steep_err.to_lower() or "steep" in steep_err.to_lower(), "Building rejected on steep cliff face (%s)" % steep_err)

	var stash: Dictionary = director.get("stash")
	stash["wood"] = int(stash.get("wood", 0)) + 20
	stash["stone"] = int(stash.get("stone", 0)) + 20
	var plateau_spot := WorldTerrain.snap(Vector3(101.0, 0.0, -90.0))
	player.global_position = plateau_spot + Vector3(0.0, 0.1, 2.0)
	await _frames(4)
	var ok_err := str(director.call("placement_problem", "workbench", plateau_spot, 0.0, player.global_position))
	_check(ok_err.is_empty(), "Building allowed on flat Lookout plateau (got: '%s')" % ok_err)
	director.rpc_id(1, "request_place", "workbench", plateau_spot, 0.0)
	await _frames(4)
	var built_pos := Vector3.ZERO
	for id: String in director.get("structures"):
		if director.get("structures")[id].get("kind") == "workbench":
			built_pos = director.get("structures")[id]["pos"]
	_check(absf(built_pos.y - WorldTerrain.LOOKOUT_H) < 0.25, "Workbench built on Lookout plateau snaps to %.1f m (got %.2f)" % [WorldTerrain.LOOKOUT_H, built_pos.y])

	hud.leave_button.pressed.emit()
	await _frames(2)
	print("TERRAIN: %d failures" % _failures)
	print("TERRAIN PASS" if _failures == 0 else "TERRAIN FAIL")
	quit(1 if _failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(condition: bool, detail: String) -> void:
	print("  OK  " if condition else "  FAIL  ", detail)
	if not condition:
		_failures += 1
