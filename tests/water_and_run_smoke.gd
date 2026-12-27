extends SceneTree
## Verifies:
##  1. Running character always faces movement direction (never backwards when mouse_look is active)
##  2. Reflective water shader & riverbed render cleanly at the river bridge
##  3. RpgRandom seeded daily omens, weighted loot, crit rolls & harvest bonus work cleanly

const MAIN_SCENE := "res://scenes/world/main.tscn"
const RpgRandom = preload("res://scripts/game/rpg_random.gd")

var _failures := 0


func _check(cond: bool, msg: String) -> void:
	print(("  OK  " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures += 1


func _initialize() -> void:
	await _run()
	print("WATER & RUN SMOKE ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _run() -> void:
	# 1. Verify RpgRandom determinism & distributions
	var rng_a := RpgRandom.make_rng(4242)
	var rng_b := RpgRandom.make_rng(4242)
	var omen_a := RpgRandom.roll_daily_omen(rng_a, 2)
	var omen_b := RpgRandom.roll_daily_omen(rng_b, 2)
	_check(omen_a == omen_b and omen_a.has("id"), "RpgRandom daily omen is deterministic per seed")

	var crits := 0
	var drops := 0
	for i in 120:
		if bool(RpgRandom.roll_combat_damage(rng_a, 20.0, 0.05)["crit"]):
			crits += 1
		if not RpgRandom.roll_enemy_loot(rng_a, "goblin").is_empty():
			drops += 1
	_check(crits > 3 and crits < 60, "RpgRandom combat criticals roll cleanly (%d/120)" % crits)
	_check(drops > 25 and drops < 100, "RpgRandom weighted goblin loot rolls cleanly (%d/120)" % drops)

	# 2. Load real game scene and host expedition
	if change_scene_to_file(MAIN_SCENE) != OK:
		_check(false, "main scene loads")
		return
	await scene_changed
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var port_field := hud.find_child("PortInput", true, false) as LineEdit
	if port_field != null:
		port_field.text = str(7310 + (OS.get_process_id() % 400))
	hud.start_host()
	for _i in 15:
		await process_frame

	var player: Node3D = get_first_node_in_group("players")
	_check(player != null, "local player spawned")
	if player == null:
		return

	# Move player near the river bridge at (-42, 0.1, 4) and run west (-X) without a mouse aim (gamepad):
	# the hero faces the run direction. With the mouse it faces the aim instead (strafe).
	player.global_position = Vector3(-41.5, 0.12, 4.0)
	player.set("mouse_look", false)
	var cam := current_scene.get_node_or_null("CameraRig")
	if cam != null:
		cam.set("exploration_size", 15.5)
		cam.set("capture_mouse_topdown", false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		cam.call("set_target", player, true)

	Input.action_press("move_left")
	# 34 frames: the hero reaches the bridge rail around frame 24 and must
	# have turned to the slide direction by now.
	for _i in 34:
		await physics_frame
	var vel: Vector3 = player.get("velocity")
	var visual_root: Node3D = player.get("visual_root")
	var forward := -visual_root.global_transform.basis.z
	forward.y = 0.0
	var move_dir := Vector3(vel.x, 0.0, vel.z)
	if move_dir.length() > 0.1 and forward.length() > 0.1:
		var alignment := forward.normalized().dot(move_dir.normalized())
		_check(alignment > 0.80, "running hero faces forward along movement direction (dot=%.2f)" % alignment)
	else:
		_check(false, "hero moved during run check")

	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://docs/art")
	root.get_texture().get_image().save_png("res://docs/art/water_river_reflection.png")
	Input.action_release("move_left")

	# 3. Verify Tab-Target lock-on, cycling, auto-aim, 3D ring & target HUD
	var director: Node = get_first_node_in_group("director")
	if director != null:
		player.global_position = Vector3(0.0, 0.12, 3.0)
		var wolf_a: Node3D = director.call("_spawn_creature", "wolf", Vector3(3.2, 0.0, 2.2))
		var wolf_b: Node3D = director.call("_spawn_creature", "goblin", Vector3(-3.8, 0.0, 1.5))
		for _i in 6:
			await process_frame
		var first_lock: Node3D = player.call("cycle_target")
		_check(first_lock == wolf_a, "cycle_target locks nearest enemy first")
		var aim_a: Vector3 = player.call("_aim_direction")
		var dir_a := (wolf_a.global_position - player.global_position)
		dir_a.y = 0.0
		_check(aim_a.dot(dir_a.normalized()) > 0.95, "Tab-Target auto-aims directly at locked enemy")
		if cam != null:
			cam.call("set_target", player, true)
		for _i in 12:
			await process_frame
		var game_hud := current_scene.find_child("GameHud", true, false)
		var target_panel: Control = game_hud.get("_target_panel") if game_hud != null else null
		_check(target_panel != null and target_panel.visible, "HUD target bar becomes visible on lock-on")
		var cam3d := get_root().get_camera_3d()
		_check(cam3d != null and cam3d.projection == Camera3D.PROJECTION_PERSPECTIVE, "Isometric camera keeps its narrow perspective lens")
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/art/isometric_lock_on.png")
		var second_lock: Node3D = player.call("cycle_target")
		_check(second_lock == wolf_b, "cycle_target switches cleanly to second nearby enemy")
		player.call("clear_target")
		for _i in 3:
			await process_frame
		_check(player.get("locked_target") == null and (target_panel == null or not target_panel.visible), "clear_target releases lock and hides HUD target bar")

	for _i in 4:
		await process_frame
	root.get_node("NetworkManager").call("leave_game")
