extends SceneTree
## Slime and Skeleton Mage standing still switch to their "calm" idle rows:
## row 1 after a few seconds, row 2 (asleep / reading) after longer, and back
## to the alert row 0 when hit. Saves a 3x crop of each stage.
##   godot --path . --script res://tests/enemy_calm_idle.gd -- <folder>

var _failures := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("calm_idle")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("CALM IDLE ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		_failures += 1


func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "guardian", "race": "human"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57633"
	hud.start_host()
	var players := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	var player: Node3D = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	await create_timer(1.0).timeout
	var cam := root.get_viewport().get_camera_3d()
	var right := cam.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var toward := cam.global_basis.z
	toward.y = 0.0
	var cam_yaw := atan2(-toward.x, -toward.z)
	var slime: Node3D = director.call("_spawn_creature", "slime", player.global_position - right * 2.0)
	var mage: Node3D = director.call("_spawn_creature", "skeleton_mage", player.global_position + right * 2.0)
	var pairs := [[slime, "slime"], [mage, "skeleton_mage"]]
	for pair: Array in pairs:
		(pair[0] as Node3D).set_physics_process(false)
		(pair[0] as Node3D).rotation.y = cam_yaw
	await create_timer(0.8).timeout
	_rows(pairs, 0, "alert")
	await _shot("calmo_0_alerta", player)
	await create_timer(2.5).timeout
	_rows(pairs, 1, "calm")
	await _shot("calmo_1", player)
	await create_timer(7.0).timeout
	_rows(pairs, 2, "deep calm")
	await _shot("calmo_2", player)
	for pair: Array in pairs:
		(pair[0] as Node3D).call("take_damage", 1.0, player)
	await create_timer(0.15).timeout
	_rows(pairs, 0, "hit wakes it")


func _rows(pairs: Array, want: int, label: String) -> void:
	for pair: Array in pairs:
		var sv := (pair[0] as Node3D).find_child("EnemySprite", true, false) as Sprite3D
		var row := sv.frame / 8
		var ok := row == want or (want == 0 and str(sv.texture.resource_path).contains("_hit"))
		_check(ok and str(sv.texture.resource_path).contains("idle") or (want == 0 and ok), "%s %s: idle row %d (%s)" % [pair[1], label, row, sv.texture.resource_path.get_file()])


func _shot(file: String, player: Node3D) -> void:
	await RenderingServer.frame_post_draw
	var cam := root.get_viewport().get_camera_3d()
	var img := root.get_viewport().get_texture().get_image()
	var p := cam.unproject_position(player.global_position + Vector3(0, 0.8, 0))
	var rect := Rect2i(int(p.x) - 180, int(p.y) - 110, 360, 190).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(rect)
	crop.resize(crop.get_width() * 3, crop.get_height() * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png(_out.path_join(file + ".png"))
