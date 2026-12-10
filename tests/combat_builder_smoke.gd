extends SceneTree

const Data = preload("res://scripts/game/game_data.gd")
const Save = preload("res://scripts/game/world_save.gd")
var failures := 0
var player: PlayerController
var director: Node


func _initialize() -> void:
	await process_frame
	create_timer(80.0).timeout.connect(func(): push_error("Combat/builder timeout"); quit(1))
	if await run_checks() != true:
		failures += 1
	print("COMBAT BUILDER ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func check(ok: bool, label: String) -> void:
	print("  OK  " if ok else "  FAIL  ", label)
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func walk_world(direction: Vector3) -> void:
	for action: String in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(action)
	if direction.is_zero_approx():
		return
	var camera := root.get_camera_3d()
	var right := camera.global_basis.x
	var forward := -camera.global_basis.z
	right.y = 0
	forward.y = 0
	var x := direction.dot(right.normalized())
	var y := direction.dot(forward.normalized())
	Input.action_press("move_right" if x > 0 else "move_left", absf(x))
	Input.action_press("move_forward" if y > 0 else "move_back", absf(y))


func run_checks() -> bool:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	director = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-builder-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.name_input.text = "Construtor"
	hud.port_input.text = "57483"
	hud.start_host()
	await frames(12)
	player = current_scene.get_node("Players/1")
	var rig := current_scene.get_node("CameraRig")
	rig.set("capture_mouse_topdown", false)
	rig.set_process_input(false)
	rig.set_process_unhandled_input(false)
	var at := Data.BUILDER_LOOKOUT
	var cache: Node3D = current_scene.get_node("Frontier/BuilderLookoutCache")
	player.global_position = at + Vector3(0, 0.08, 3.2)
	player.reset_physics_interpolation()
	await frames(10)
	cache.rpc_id(1, "request_harvest")
	check(not cache.get("depleted"), "Cache rejects collection from the ground")
	var remote_replica := Node3D.new()
	current_scene.add_child(remote_replica)
	remote_replica.global_position = at + Vector3(0, Data.RAMP_HEIGHT, 0)
	check(cache.call("_has_tool", remote_replica), "Host accepts a remote replica at the platform height without local floor simulation")
	remote_replica.queue_free()
	Input.action_press("jump")
	walk_world(Vector3.FORWARD)
	await frames(65)
	Input.action_release("jump")
	walk_world(Vector3.ZERO)
	check(player.global_position.y < 0.3 and player.global_position.z > at.z + 2.5, "Jumping alone cannot climb the lookout")
	player.global_position = at + Vector3(0, 0.08, 9.5)
	player.velocity = Vector3.ZERO
	player.set("_walk", Vector3.ZERO)
	await frames(10)
	var ramp_pos := at + Vector3(0, 0, 5.5)
	var build_ui := get_first_node_in_group("build_mode")
	build_ui.call("select", Data.BUILD_ORDER.find("ramp"))
	build_ui.call("set_active", true)
	player.call("_face", Vector3.FORWARD, 0.0, true)
	build_ui.set("yaw", 0.0)
	build_ui.set("_mouse_time", -100.0)
	build_ui.call("_update_placement")
	check(str(build_ui.get("problem")).is_empty(), "Keyboard/gamepad ramp preview stays clear of its builder (%s at %s)" % [build_ui.get("problem"), build_ui.get("place_position")])
	director.get("stash")["wood"] = 6
	director.get("stash")["stone"] = 2
	if DisplayServer.get_name() != "headless":
		await frames(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/art/builder-menu.png")
	build_ui.call("set_active", false)
	var problem: String = director.call("placement_problem", "ramp", ramp_pos, 0.0, player.global_position)
	check(problem.is_empty(), "Ramp fits the ledge: " + problem)
	director.get("stash")["wood"] = 6
	director.get("stash")["stone"] = 2
	director.rpc_id(1, "request_place", "ramp", ramp_pos, 0.0)
	await frames(40)
	check(director.call("count_built", "ramp") == 1 and director.get("stash")["wood"] == 0, "Host builds and pays for a ramp without a workbench")
	walk_world(Vector3.FORWARD)
	for i in 160:
		walk_world(Vector3.FORWARD)
		await physics_frame
		if player.global_position.z <= at.z + 0.8:
			break
	walk_world(Vector3.ZERO)
	await frames(10)
	check(player.is_on_floor() and absf(player.global_position.y - Data.RAMP_HEIGHT) < 0.12, "Real player controller walks up the ramp onto the lookout (%s)" % player.global_position)
	if DisplayServer.get_name() != "headless":
		current_scene.get_node("CameraRig").call("set_target", player, true)
		await create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/art/builder-lookout.png")
	var essence: int = director.get("stash")["essence"]
	cache.rpc_id(1, "request_harvest")
	check(cache.get("depleted") and director.get("stash")["essence"] == essence + 6, "Reaching the cache grants six essence")
	cache.rpc_id(1, "request_harvest")
	cache.call("regrow")
	check(cache.get("depleted") and director.get("stash")["essence"] == essence + 6, "Cache cannot be farmed by repeated use or dawn")
	check(director.call("save_world") == OK, "World saves successfully")
	var saved := Save.read(director.get("save_path"))
	cache.call("apply_state", [1, false])
	director.call("_restore_world", saved)
	check(cache.get("depleted") and director.call("count_built", "ramp") == 1, "Reload restores the ramp and collected cache")
	var tree := current_scene.get_node("StarterClearing/Woodland/Harvest_Tree_00") as Node3D
	var mesh := tree.get_node("Visual").get_child(0) as MeshInstance3D
	check(mesh.mesh.get_aabb().size.y * tree.scale.y > 4.8, "Mature trees tower over the hero")
	# Isolated combat at the clear starting camp, using the real damage RPC.
	player.global_position = Vector3(2, 0.08, 2)
	player.velocity = Vector3.ZERO
	await frames(10)
	player.set_physics_process(false)
	player.set("_invulnerable", 0.0)
	player.set("_guard", 0.0)
	var enemy: Node3D = director.call("_spawn_creature", "wolf", Vector3(2, 0.08, 5))
	enemy.set_physics_process(false)
	var attack: Dictionary = Data.ENEMIES["wolf"]["attacks"][1]
	enemy.call("_begin_attack", attack, Vector3.FORWARD)
	var health := player.health
	enemy.call("_hit_lunge_segment", Vector3(2, 0.08, 4), Vector3(2, 0.08, 1))
	check(player.health < health, "Standing in a charge takes damage during its path")
	var after_hit := player.health
	enemy.call("_hit_lunge_segment", Vector3(2, 0.08, 3), Vector3(2, 0.08, 1))
	enemy.call("_strike")
	check(is_equal_approx(player.health, after_hit), "A charge hits each player only once and has no delayed path damage")
	player.set("_knock", Vector3.ZERO)
	player.call("_try_dodge", Vector3.RIGHT)
	enemy.call("_begin_attack", attack, Vector3.FORWARD)
	enemy.call("_hit_lunge_segment", Vector3(2, 0.08, 4), Vector3(2, 0.08, 1))
	check(is_equal_approx(player.health, after_hit), "A well-timed dodge avoids charge damage")
	player.set("_invulnerable", 0.0)
	enemy.call("_begin_attack", attack, Vector3.FORWARD)
	enemy.call("_hit_lunge_segment", Vector3(2, 0.08, 4), Vector3(2, 0.08, 1))
	check(player.health < after_hit, "Dodging too early does not protect after invulnerability expires")
	after_hit = player.health
	player.global_position.x = 5
	enemy.call("_begin_attack", attack, Vector3.FORWARD)
	enemy.call("_hit_lunge_segment", Vector3(2, 0.08, 4), Vector3(2, 0.08, 1))
	check(is_equal_approx(player.health, after_hit), "Stepping outside the charge corridor is safe")
	enemy.set("state", "chase")
	var enemy_hp: float = enemy.get("health")
	enemy.call("take_damage", 8.0, player)
	check(is_equal_approx(enemy.get("health"), enemy_hp - 8.0), "Chasing enemy takes normal damage")
	enemy_hp = enemy.get("health")
	enemy.set("state", "strike")
	enemy.call("take_damage", 8.0, player)
	check(is_equal_approx(enemy.get("health"), enemy_hp - 10.0), "Punishing recovery deals 25 percent more damage")
	# A real physics wall must stop both the moving enemy and its damage sweep.
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 2.5, 0.3)
	collision.shape = box
	wall.add_child(collision)
	current_scene.add_child(wall)
	wall.global_position = Vector3(2, 1.25, 3.5)
	enemy.global_position = Vector3(2, 0.08, 6)
	player.global_position = Vector3(2, 0.08, 2)
	await frames(3)
	enemy.call("_begin_attack", attack, Vector3.FORWARD)
	enemy.set("state", "lunge")
	for i in 15:
		await physics_frame
		enemy.call("_physics_process", 1.0 / 60.0)
	check(enemy.global_position.z > 3.7 and is_equal_approx(player.health, after_hit), "Physics wall stops a charge and protects the player behind it")
	player.set_physics_process(true)
	return true
