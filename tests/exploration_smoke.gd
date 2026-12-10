extends SceneTree

const SCENE := "res://scenes/world/main.tscn"
const Data = preload("res://scripts/game/game_data.gd")

var _failures := 0
var _capture := ""


func _initialize() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_capture = OS.get_cmdline_user_args()[0]
	await _run()
	print("EXPLORATION ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	change_scene_to_file(SCENE)
	await scene_changed
	var director := current_scene.get_node("GameDirector")
	var survival := director.get_node("Survival")
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	var folder := OS.get_environment("TEMP")
	var save := folder.path_join("ecos-exploration-%s.save" % OS.get_process_id()) if not folder.is_empty() else "user://exploration-smoke.save"
	director.set("save_path", save)
	hud.name_input.text = "Viajante"
	hud.port_input.text = "57429"
	hud.start_host()
	await _frames(8)
	var player := current_scene.get_node_or_null("Players/1") as PlayerController
	_expect(player != null, "Lobby starts the wider world")
	if player == null:
		return
	_expect(InputMap.action_get_events("jump").any(func(event: InputEvent) -> bool: return event is InputEventKey and event.physical_keycode == KEY_SPACE), "Space is mapped to jump")
	_expect(get_nodes_in_group("resource_nodes").size() > 280, "The world contains harvestable vegetation and stone across its regions")
	var edge_tree := current_scene.get_node_or_null("StarterClearing/Woodland/Harvest_Tree_20")
	var loose_stone := current_scene.get_node_or_null("StarterClearing/Undergrowth/GatherPebbles1")
	_expect(edge_tree != null and loose_stone != null, "Former background trees and loose stones are real resource nodes")
	if loose_stone != null:
		var stash: Dictionary = director.get("stash")
		player.global_position = loose_stone.global_position + Vector3(0.1, 0.1, 0.6)
		var initial := int(stash["stone"])
		loose_stone.rpc_id(1, "request_harvest")
		_expect(int(stash["stone"]) == initial + 1 and loose_stone.get("depleted"), "Loose stones go into the shared stash and disappear")
	var berry := current_scene.get_node("Frontier/TrailFruit0") as Node3D
	player.global_position = berry.global_position + Vector3(0, 0.06, 1.6)
	berry.rpc_id(1, "request_harvest")
	_expect(berry.get("depleted") and survival.call("retained_drops").size() == 1, "Harvesting a berry bush produces a visible ground drop")
	var drop: Dictionary = survival.call("retained_drops").values()[0] if not survival.call("retained_drops").is_empty() else {}
	player.global_position = Vector3(drop.get("pos", berry.global_position)) + Vector3.UP * 0.08
	await _frames(20)
	_expect(survival.call("status", 1)["fruit"] == 3 and survival.call("retained_drops").is_empty(), "Only the collecting character receives the fruit")
	var hunger: Dictionary = survival.call("status", 1)
	hunger["hunger"] = 41.0
	Input.action_press("eat")
	await _frames(4)
	Input.action_release("eat")
	_expect(int(hunger["fruit"]) == 2 and float(hunger["hunger"]) > 65.0, "G consumes a fruit and restores hunger")
	var before := player.health
	hunger["hunger"] = 0.0
	survival.call("_tick_hunger", 1.0, true)
	_expect(is_equal_approx(player.health, before - 3.0), "Starvation reduces health through host authority")
	hunger["hunger"] = 48.0

	var clearing := Vector3(84, 0.08, -8)
	player.global_position = clearing
	player.reset_physics_interpolation()
	await _frames(15)
	Input.action_press("jump")
	var peak := player.global_position.y
	for i in 26:
		await physics_frame
		peak = maxf(peak, player.global_position.y)
	Input.action_release("jump")
	await _frames(35)
	_expect(peak > 1.12 and peak < 1.75 and player.is_on_floor(), "Holding Space produces a real jump and a grounded landing")
	player.call("_face", Vector3.RIGHT, 0.0, true)
	var start := player.global_position
	Input.action_press("dodge")
	await _frames(2)
	Input.action_release("dodge")
	await _frames(26)
	var travel := player.global_position.x - start.x
	var nominal := float(player.kit["dodge"]["distance"])
	_expect(absf(travel - nominal) < 0.18, "The eased dash covers the configured distance")
	await _frames(50)
	var wall_pos := player.global_position + Vector3(1.9, 1.0, 0)
	_spawn_wall(wall_pos)
	await _frames(6)
	Input.action_press("dodge")
	await _frames(2)
	Input.action_release("dodge")
	await _frames(15)
	_expect(player.global_position.x < wall_pos.x - 0.44 and player.get("_dodge_time") == 0.0, "A head-on wall ends a dash without traversing the collider")
	var lookout_base_y := WorldTerrain.height_at(102.8, -92.0)
	player.global_position = Vector3(102.8, lookout_base_y + 0.08, -92.0)
	player.reset_physics_interpolation()
	await _frames(8)
	Input.action_press("jump")
	Input.action_press("move_right")
	Input.action_press("move_back")
	await _frames(37)
	Input.action_release("jump")
	Input.action_release("move_right")
	Input.action_release("move_back")
	await _frames(14)
	_expect(player.is_on_floor() and absf(player.global_position.y - (lookout_base_y + 0.68)) < 0.10, "A running jump reaches the lookout's first stone shelf")
	if not _capture.is_empty():
		await _capture_orchard(player, director)

	player.global_position = Vector3(-105, 0.08, 4)
	await _frames(5)
	survival.call("drop_fruit", Vector3(-109, 0, 8), 2)
	var saved_hunger := float(survival.call("status", 1)["hunger"])
	_expect(director.call("save_world") == OK, "A save records the extended world")
	hud.leave_button.pressed.emit()
	await _frames(8)
	hud.start_resume()
	await _frames(10)
	player = current_scene.get_node_or_null("Players/1") as PlayerController
	var restored: Dictionary = survival.call("status", 1)
	_expect(player != null and player.global_position.x < -100.0, "Continue restores a position beyond the old world boundary")
	_expect(int(restored["fruit"]) == 2 and is_equal_approx(float(restored["hunger"]), saved_hunger), "Hunger and personal fruit survive save and resume")
	_expect(survival.call("retained_drops").size() == 1, "Uncollected fruit also persists")
	hud.leave_button.pressed.emit()
	DirAccess.remove_absolute(save)
	await _frames(2)


func _capture_orchard(player: PlayerController, director: Node) -> void:
	player.global_position = Vector3(-102.0, 0.1, 4.0)
	player.reset_physics_interpolation()
	director.set("phase_time", float(director.get("phase_length")) * 0.60)
	current_scene.get_node("CameraRig").call("set_target", player, true)
	await create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_capture)
	player.global_position = Vector3(-44, 0.1, 4)
	player.reset_physics_interpolation()
	director.set("phase_time", float(director.get("phase_length")) * 0.81)
	current_scene.get_node("CameraRig").call("set_target", player, true)
	await create_timer(2.4).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_capture.get_basename() + "-rio.png")
	player.global_position = WorldTerrain.snap(Vector3(31.5, 0.0, 111.0), 0.1)
	player.reset_physics_interpolation()
	director.call("_enter_phase", "night")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	current_scene.get_node("CameraRig").call("set_target", player, true)
	await create_timer(4.1).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_capture.get_basename() + "-noite.png")
	director.call("_enter_phase", "day")


func _spawn_wall(at: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.position = WorldTerrain.snap(at) if absf(at.y) < 0.01 else at
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.22, 2.0, 4.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	wall.add_child(collision)
	current_scene.add_child(wall)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(condition: bool, detail: String) -> void:
	print("  OK  " if condition else "  FAIL  ", detail)
	if not condition:
		_failures += 1
