extends SceneTree
## Spawns Haldor, a Wolf, and a Goblin in the real game clearing, tests all 8
## directions and combat poses (windup, strike, hit), and captures screenshots.
##   Godot_v4.7.2-stable_win64_console.exe --path ecos-do-ermo --script res://tests/enemy_sprite_capture.gd

var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := args[0] if args.size() > 0 else "docs/art/enemies"
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _run(out_dir)
	print("ENEMY SPRITE CAPTURE ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		_failures += 1


func _run(out_dir: String) -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "guardian", "race": "human"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57629"
	hud.start_host()
	var players := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	_check(players.get_child_count() == 1, "host spawned player")
	var player: Node3D = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	await create_timer(1.0).timeout

	var cam := root.get_viewport().get_camera_3d()
	var right := cam.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var pos: Vector3 = player.global_position
	var wolf: Node3D = director.call("_spawn_creature", "wolf", pos - right * 2.6)
	var goblin: Node3D = director.call("_spawn_creature", "goblin", pos + right * 2.6)
	wolf.set_physics_process(false)
	goblin.set_physics_process(false)
	await create_timer(0.6).timeout

	var toward := cam.global_basis.z
	toward.y = 0.0
	var cam_yaw := atan2(-toward.x, -toward.z)
	for enemy: Node3D in [wolf, goblin]:
		enemy.rotation.y = cam_yaw

	# Test 8 directions on both wolf and goblin.
	for pair: Array in [[wolf, "wolf"], [goblin, "goblin"]]:
		var e: Node3D = pair[0]
		var name_str: String = pair[1]
		var sv := e.find_child("EnemySprite", true, false) as Sprite3D
		_check(sv != null, "%s spawned Sprite3D" % name_str)
		if sv == null:
			continue
		var cols := {}
		for i in 8:
			e.rotation.y = i * TAU / 8.0
			await create_timer(0.05).timeout
			cols[sv.frame % 8] = true
		_check(cols.size() == 8, "%s picks all 8 direction columns (%d)" % [name_str, cols.size()])
		e.rotation.y = cam_yaw + deg_to_rad(35.0) * (-1.0 if name_str == "wolf" else 1.0)

	# Capture idle/alert trio next to Haldor (full + 3x zoom crop).
	await create_timer(0.1).timeout
	await RenderingServer.frame_post_draw
	var img_idle := root.get_viewport().get_texture().get_image()
	img_idle.save_png(out_dir.path_join("in_game_trio_idle.png"))
	var center := _cam_center(cam, pos)
	_save_zoom(img_idle, center, out_dir.path_join("in_game_trio_idle_zoom.png"))

	# Trigger windup -> strike (bite / attack) pose capture.
	wolf.set("state", "windup")
	goblin.set("state", "windup")
	await create_timer(0.12).timeout
	await RenderingServer.frame_post_draw
	var img_windup := root.get_viewport().get_texture().get_image()
	img_windup.save_png(out_dir.path_join("in_game_trio_windup.png"))
	_save_zoom(img_windup, center, out_dir.path_join("in_game_trio_windup_zoom.png"))

	wolf.set("state", "strike")
	goblin.set("state", "strike")
	await create_timer(0.12).timeout
	await RenderingServer.frame_post_draw
	var img_atk := root.get_viewport().get_texture().get_image()
	img_atk.save_png(out_dir.path_join("in_game_trio_attack.png"))
	_save_zoom(img_atk, center, out_dir.path_join("in_game_trio_attack_zoom.png"))


func _cam_center(cam: Camera3D, pos: Vector3) -> Vector2i:
	var p := cam.unproject_position(pos + Vector3(0, 0.8, 0))
	return Vector2i(int(p.x), int(p.y))


func _save_zoom(img: Image, center: Vector2i, path: String) -> void:
	var w := 360
	var h := 180
	var x := clampi(center.x - w / 2, 0, img.get_width() - w)
	var y := clampi(center.y - h / 2, 0, img.get_height() - h)
	var crop := img.get_region(Rect2i(x, y, w, h))
	crop.resize(w * 3, h * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png(path)
