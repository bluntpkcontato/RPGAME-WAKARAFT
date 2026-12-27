extends SceneTree
## Movement feel in the top-down (isometric) view, in the real game scene:
##  - WASD follows the screen (W = up on screen) even with the mouse aiming;
##  - fast start / stop and turns that keep the speed;
##  - the hero faces the run direction and turns to the aim when attacking;
##  - dodge: impulse + i-frames, slides along a wall it hits at an angle;
##  - walking almost head-on into a box edge eases around it (no sticking).
## Run with a window (the hidden aiming cursor needs one):
##   godot --path . --script res://tests/movement_feel_smoke.gd

const MAIN_SCENE := "res://scenes/world/main.tscn"

var _failures := 0
var _player: CharacterBody3D
var _cam: Node


func _check(cond: bool, msg: String) -> void:
	print(("  OK  " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures += 1


func _initialize() -> void:
	create_timer(120.0).timeout.connect(func(): push_error("movement feel timeout"); quit(1))
	await _run()
	_release_all()
	print("MOVEMENT FEEL ", "PASS" if _failures == 0 else "FAIL")
	quit(0 if _failures == 0 else 1)


func _physics(n: int) -> void:
	for _i in n:
		await physics_frame


func _release_all() -> void:
	for a in ["move_left", "move_right", "move_forward", "move_back", "attack", "dodge"]:
		Input.action_release(a)


func _flat_speed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()


func _facing() -> Vector3:
	return _player.call("_facing")


func _place(x: float, z: float) -> Vector3:
	var y := WorldTerrain.height_at(x, z) + 0.08
	_player.global_position = Vector3(x, y, z)
	_player.velocity = Vector3.ZERO
	_player.set("_walk", Vector3.ZERO)
	_player.set("_knock", Vector3.ZERO)
	return _player.global_position


func _run() -> void:
	root.size = Vector2i(1280, 720)
	if change_scene_to_file(MAIN_SCENE) != OK:
		_check(false, "main scene loads")
		return
	await scene_changed
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	var port_field := hud.find_child("PortInput", true, false) as LineEdit
	if port_field != null:
		port_field.text = str(7710 + (OS.get_process_id() % 200))
	hud.start_host()
	for _i in 20:
		await process_frame
	_player = get_first_node_in_group("players")
	_check(_player != null, "local player spawned")
	if _player == null:
		return
	_cam = get_first_node_in_group("game_camera")
	_cam.call("set_target", _player, true)
	var move_speed: float = _player.get("move_speed")
	var dt := 1.0 / float(Engine.physics_ticks_per_second)

	# --- 1. W = up on the screen, with the mouse aiming somewhere else ---------
	var origin := _place(0.0, 3.0)
	await _physics(4)
	_player.set("mouse_look", true)
	var camera := root.get_viewport().get_camera_3d()
	root.warp_mouse(camera.unproject_position(origin + Vector3(4, 0, 0)))
	await _physics(2)
	for pair: Array in [[Vector2(0, -1), Vector2(0, -1), "W"], [Vector2(0, 1), Vector2(0, 1), "S"],
			[Vector2(-1, 0), Vector2(-1, 0), "A"], [Vector2(1, 0), Vector2(1, 0), "D"]]:
		var dir: Vector3 = _player.call("_get_move_direction", pair[0])
		var a := camera.unproject_position(origin)
		var b := camera.unproject_position(origin + dir * 2.0)
		var on_screen := (b - a).normalized()
		_check(on_screen.dot(pair[1]) > 0.97, "%s moves the hero %s on screen (dot=%.2f)" % [pair[2], str(pair[1]), on_screen.dot(pair[1])])

	# --- 2. Start / stop / turn -------------------------------------------------
	_place(0.0, 3.0)
	await _physics(3)
	Input.action_press("move_right")
	var frames := 0
	while _flat_speed() < move_speed * 0.95 and frames < 60:
		await physics_frame
		frames += 1
	var t_start := frames * dt
	_check(t_start <= 0.16, "Reaches full speed fast (%.3f s)" % t_start)
	await _physics(10)
	# 90-degree turn: the speed should not collapse.
	Input.action_release("move_right")
	Input.action_press("move_forward")
	# Only the turn itself (6 frames): the world around the spawn has props.
	var min_speed := INF
	for _i in 6:
		await physics_frame
		min_speed = minf(min_speed, Vector2(_player.get("_walk").x, _player.get("_walk").z).length())
	_check(min_speed >= move_speed * 0.6, "90° turn keeps the speed (min %.2f of %.2f)" % [min_speed, move_speed])
	Input.action_release("move_forward")
	frames = 0
	while _flat_speed() > 0.2 and frames < 60:
		await physics_frame
		frames += 1
	var t_stop := frames * dt
	_check(t_stop <= 0.13, "Stops fast (%.3f s)" % t_stop)

	# --- 3. Facing: run direction, then the aim when attacking ----------------
	origin = _place(0.0, 3.0)
	await _physics(3)
	_player.set("mouse_look", true)
	root.warp_mouse(camera.unproject_position(origin + Vector3(5, 0, 0)))
	Input.action_press("move_left")
	await _physics(25)
	var run_dir := Vector3(_player.velocity.x, 0, _player.velocity.z).normalized()
	_check(_facing().dot(run_dir) > 0.85, "Running away from the cursor faces the run direction (dot=%.2f)" % _facing().dot(run_dir))
	Input.action_release("move_left")
	await _physics(10)
	origin = _player.global_position
	root.warp_mouse(camera.unproject_position(origin + Vector3(0, 0, 5)))
	await _physics(2)
	_player.set("attack_cooldown", 0.0)
	_player.call("_try_attack")
	await _physics(2)
	_check(_facing().z > 0.8, "Attacking turns the hero to the aim (facing z=%.2f)" % _facing().z)
	await _physics(45)

	# --- 4. Dodge: impulse and i-frames ---------------------------------------
	origin = _place(0.0, 3.0)
	await _physics(3)
	_player.set("dodge_charges", int(_player.get("dodge_charges_max")))
	Input.action_press("move_right")
	await _physics(2)
	var dodged: bool = _player.call("_try_dodge", Vector3.RIGHT)
	var iframes: float = _player.get("_invulnerable")
	_check(dodged and iframes > 0.1, "Dodge starts with i-frames (%.2f s)" % iframes)
	var peak := 0.0
	for _i in 30:
		await physics_frame
		peak = maxf(peak, _flat_speed())
	_check(peak > move_speed * 1.8, "Dodge is a real burst (peak %.1f m/s vs walk %.1f)" % [peak, move_speed])
	_check(_flat_speed() > move_speed * 0.8, "Rolling out keeps the run momentum (%.2f m/s)" % _flat_speed())
	Input.action_release("move_right")
	await _physics(20)

	# --- 5. Corner assist: almost head-on into a box edge ---------------------
	origin = _place(0.0, 3.0)
	var box := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.2, 2.0, 1.2)
	shape.shape = bs
	box.add_child(shape)
	current_scene.add_child(box)
	# Hero at x = 0 runs +x; the box sits 2.5 m ahead with its edge 0.3 m
	# past the hero's centre line (the capsule is 0.45 m wide).
	box.global_position = origin + Vector3(2.5, 1.0, 0.6 + 0.3)
	await _physics(3)
	Input.action_press("move_right")
	var passed := false
	for _i in 90:
		await physics_frame
		if _player.global_position.x > box.global_position.x + 0.9:
			passed = true
			break
	Input.action_release("move_right")
	_check(passed, "Walking into a box edge slides around it (x=%.2f, box at %.2f)" % [_player.global_position.x, box.global_position.x])

	# --- 6. Dodge slides along a wall hit at an angle --------------------------
	origin = _place(0.0, 3.0)
	bs.size = Vector3(8.0, 2.0, 0.6)
	box.global_position = origin + Vector3(0.0, 1.0, -1.2)
	await _physics(4)
	_player.set("dodge_charges", int(_player.get("dodge_charges_max")))
	var diag := Vector3(1, 0, -1).normalized()
	var before := _player.global_position
	_player.call("_try_dodge", diag)
	await _physics(36)
	var along := _player.global_position.x - before.x
	_check(along > 1.6, "Dodge into a wall at 45° slides along it (%.2f m along)" % along)
	box.queue_free()

	await RenderingServer.frame_post_draw
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		DirAccess.make_dir_recursive_absolute(args[0])
		root.get_texture().get_image().save_png(args[0].path_join("movement_feel.png"))
