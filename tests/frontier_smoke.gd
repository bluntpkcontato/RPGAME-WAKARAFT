extends SceneTree

const GameData = preload("res://scripts/game/game_data.gd")
const MAIN_SCENE := "res://scenes/world/main.tscn"
const CABIN := Vector3(13.2, 0, 33.7)
const BENCH := Vector3(17, 0, 35.6)
const FORGE := Vector3(19, 0, 39.6)
const BEACON := Vector3(14, 0, 40)

var _failures := 0
var _screen_path := ""


func _initialize() -> void:
	_screen_path = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else ""
	await _run()
	print("FRONTIER ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var export_folder := OS.get_environment("TEMP")
	var save := export_folder.path_join("ecos-frontier-test-%d.save" % OS.get_process_id()) if not export_folder.is_empty() else "user://frontier-test.save"
	director.set("save_path", save)
	hud.name_input.text = "Explorador"
	hud.port_input.text = "57423"
	hud.start_host()
	await _settle()
	var players := current_scene.get_node("Players")
	var player := players.get_node_or_null("1") as PlayerController
	_check(player != null, "Host creates the expedition")
	if player == null:
		return
	_check(_routes_reachable(player), "World collisions leave paths to the cave, orchard, lookout, pond and distant ruins")
	_check(director.call("armor_tier", 1) == 0, "The character starts in clothing")
	var old_edge := Vector3(13, 0.05, 25)
	player.global_position = old_edge
	await _settle()
	_check(player.is_on_floor(), "Ground is walkable beyond the original clearing")
	var camera := current_scene.get_node("CameraRig")
	var focus: Vector3 = camera.call("_get_desired_focus_position", false)
	_check(focus.z > 20, "Camera follows beyond the previous clamp")
	var stash: Dictionary = director.get("stash")
	stash["wood"] = 95
	stash["stone"] = 35
	stash["hide"] = 6
	stash["leather"] = 3
	stash["plank"] = 6
	stash["block"] = 3
	stash["essence"] = 12
	player.global_position = BENCH + Vector3(0, 0.05, 2)
	await _settle()
	director.rpc_id(1, "request_place", "workbench", BENCH, 0.0)
	player.global_position = CABIN + Vector3(0, 0.05, 3)
	await _settle()
	director.rpc_id(1, "request_place", "cabin", CABIN, 0.0)
	await _settle()
	player.global_position = CABIN + Vector3(0, 0.05, 2.5)
	await _settle()
	Input.action_press("interact")
	await create_timer(0.95).timeout
	Input.action_release("interact")
	await _settle()
	var cabin: Dictionary = _first_of(director, "cabin")
	_check(cabin.get("door_closed", false), "Holding interact closes the cabin door once")
	player.global_position = FORGE + Vector3(0, 0.05, 1.65)
	await _settle()
	director.rpc_id(1, "request_place", "forge", FORGE, 0.0)
	await _settle()
	_check(director.call("count_built", "cabin") == 1 and director.call("count_built", "workbench") == 1 and director.call("count_built", "forge") == 1, "Cabin, workbench and forge can be built out in the grove")
	_check(director.call("shelter_healing", CABIN) > 0.0 and Vector3(director.call("respawn_point", CABIN)).distance_to(CABIN) < 3.0, "The cabin heals and becomes a respawn point")
	var copper := current_scene.get_node("Frontier/Copper_00") as Node3D
	var iron := current_scene.get_node("Frontier/Iron_00") as Node3D
	var crystal := current_scene.get_node("Frontier/Crystal_00") as Node3D
	_mine(player, current_scene.get_node("Frontier/Reeds_06"))
	_check(int(director.get("stash")["fiber"]) >= 3, "River reeds supply fiber for leather armor")
	player.global_position = copper.global_position + Vector3(0, 0.05, 1.4)
	copper.rpc_id(1, "request_harvest")
	_check(int(director.get("stash")["copper"]) == 0, "Host rejects mining copper with bare hands")
	player.global_position = BENCH + Vector3(0, 0.05, 2)
	director.rpc_id(1, "request_craft", "stone_pick")
	director.rpc_id(1, "request_craft", "leather_armor")
	await _settle()
	_check(director.call("armor_tier", 1) == 1 and player.avatar.get_node("Body/Torso/LeatherArmor").visible, "Leather armor is visible on the live avatar")
	_mine(player, copper)
	player.global_position = BENCH + Vector3(0, 0.05, 2)
	_check(not str(director.call("craft_problem", 1, "copper_pick", player.global_position)).is_empty(), "Metal tooling requires the forge")
	player.global_position = FORGE + Vector3(0, 0.05, 1.65)
	director.rpc_id(1, "request_craft", "copper_pick")
	_mine(player, iron)
	_mine(player, current_scene.get_node("Frontier/Iron_01"))
	player.global_position = FORGE + Vector3(0, 0.05, 1.65)
	director.rpc_id(1, "request_craft", "iron_pick")
	director.rpc_id(1, "request_craft", "iron_armor")
	await _settle()
	_check(director.call("armor_tier", 1) == 2 and player.avatar.get_node("Body/Torso/IronArmor").visible, "Copper opens iron, and iron replaces visible leather")
	_mine(player, current_scene.get_node("Frontier/Iron_02"))
	_mine(player, crystal)
	player.global_position = FORGE + Vector3(0, 0.05, 1.65)
	director.rpc_id(1, "request_craft", "runic_armor")
	await _settle()
	_check(director.call("armor_tier", 1) == 3 and player.avatar.get_node("Body/Torso/RunicArmor").visible and not player.avatar.get_node("Body/Torso/IronArmor").visible, "Crystal yields the third armor model, with one active tier")
	_check(is_equal_approx(player.max_health, float(player.get("_base_max_health")) + 60.0), "Armor health bonuses do not stack across tiers")
	director.call("_enter_phase", "night")
	_check(director.get("_spawn_queue").is_empty(), "Ordinary nights do not trigger a fixed defense wave")
	director.call("_enter_phase", "day")
	player.global_position = BEACON + Vector3(0, 0.05, 1.6)
	director.rpc_id(1, "request_place", "beacon", BEACON, 0.0)
	var beacon_key := ""
	for key: String in director.get("structures"):
		if key.begins_with("beacon_"):
			beacon_key = key
	director.call("handle_site_request", beacon_key, "call_night", 1)
	_check(not beacon_key.is_empty() and director.get("raid_target") == beacon_key and director.get("phase") == "dusk", "The placed beacon starts an optional raid at the base")
	_check(Vector3(director.call("rift_positions")[0]).distance_to(BEACON) < 12.0, "The raid portals move to the selected base")
	director.call("_enter_phase", "night")
	_check(not director.get("_spawn_queue").is_empty(), "A beacon raid schedules enemies")
	director.call("_enter_phase", "dawn")
	director.call("_enter_phase", "day")
	_mine(player, crystal)
	var saved_crystal: int = director.get("stash")["crystal"]
	var saved_pos := player.global_position
	if not _screen_path.is_empty():
		player.global_position = Vector3(37.8, 0.1, -33.9)
		player.reset_physics_interpolation()
		await create_timer(2.0).timeout
		director.call("_enter_phase", "night")
		director.set("phase_time", 34.0)
		current_scene.get_node("CameraRig").call("set_target", player, true)
		await create_timer(3.4).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_screen_path)
		player.global_position = saved_pos
		director.set("phase", "day")
	var game_hud := current_scene.get_node("Interface/GameHud")
	game_hud.call("set_menu_open", true)
	game_hud.get("_save_button").pressed.emit()
	game_hud.get("_save_button").pressed.emit()
	game_hud.call("set_menu_open", false)
	_check(FileAccess.file_exists(save) and FileAccess.file_exists(save + ".bak"), "Host saves through the room menu and rotates a backup")
	var primary := FileAccess.open(save, FileAccess.WRITE)
	if primary != null:
		primary.store_8(0)
		primary.close()
	hud.leave_button.pressed.emit()
	await _settle()
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("save_path", save)
	hud = current_scene.find_child("MultiplayerHud", true, false)
	hud.port_input.text = "57423"
	hud.start_resume()
	await _settle()
	player = current_scene.get_node_or_null("Players/1") as PlayerController
	_check(player != null and player.display_name == "Explorador", "Continue falls back to the backup and restores the host identity")
	_check(player != null and player.global_position.distance_to(saved_pos) < 0.5, "Continue restores the host position")
	_check(director.call("count_built", "cabin") == 1 and director.call("armor_tier", 1) == 3 and int(director.get("stash")["crystal"]) == saved_crystal, "Continue restores structures, crafted equipment and resources")
	_check(_first_of(director, "cabin").get("door_closed", false), "Continue restores the cabin door position")
	_check(current_scene.get_node("Frontier/Crystal_00").get("depleted"), "Depleted veins are restored with the save")
	hud.leave_button.pressed.emit()
	DirAccess.remove_absolute(save)
	DirAccess.remove_absolute(save + ".bak")


func _mine(player: Node3D, node: Node3D) -> void:
	player.global_position = node.global_position + Vector3(0, 0.05, 1.4)
	for i in int(node.get("max_hits")):
		node.rpc_id(1, "request_harvest")


## Sample traversable cells using the actual collision world, including bridges.
func _routes_reachable(player: Node3D) -> bool:
	var targets := {Vector2i(6, 17): true, Vector2i(-51, 2): true, Vector2i(19, -15): true,
		Vector2i(49, -46): true, Vector2i(47, 28): true, Vector2i(14, 53): true}
	var walkable := player.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = 0.43
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collision_mask = 1
	var start := Vector2i(roundi(player.position.x / 2.0), roundi(player.position.z / 2.0))
	var queue: Array[Vector2i] = [start]
	var visited := {start: true}
	var cursor := 0
	while cursor < queue.size() and not targets.is_empty():
		var cell := queue[cursor]
		cursor += 1
		targets.erase(cell)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var adjacent := cell + step
			if visited.has(adjacent) or absi(adjacent.x) > 78 or absi(adjacent.y) > 73:
				continue
			var from_x := float(cell.x) * 2.0
			var from_z := float(cell.y) * 2.0
			var to_x := float(adjacent.x) * 2.0
			var to_z := float(adjacent.y) * 2.0
			var h_from := WorldTerrain.height_at(from_x, from_z)
			var h_to := WorldTerrain.height_at(to_x, to_z)
			if absf(h_to - h_from) > 1.7:
				continue
			var from := Vector3(from_x, h_from + 0.74, from_z)
			var to := Vector3(to_x, h_to + 0.74, to_z)
			probe.transform = Transform3D(Basis.IDENTITY, from)
			probe.motion = to - from
			var travel := walkable.cast_motion(probe)
			if travel.size() > 0 and travel[0] >= 0.999:
				visited[adjacent] = true
				queue.append(adjacent)
	return targets.is_empty()


func _settle() -> void:
	for i in 8:
		await physics_frame


func _check(condition: bool, detail: String) -> void:
	print("  OK  " if condition else "  FAIL  ", detail)
	if not condition:
		_failures += 1


func _first_of(director: Node, kind: String) -> Dictionary:
	var structures: Dictionary = director.get("structures")
	for id: String in structures:
		if structures[id]["kind"] == kind:
			return structures[id]
	return {}
