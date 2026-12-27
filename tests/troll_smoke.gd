extends SceneTree
## Rift Troll boss in the real game: 8-direction boss sprite atlas, closes in
## and slams/cleaves the hero, and on death drops troll goo, tusks, hide and skull
## into the stash. Saves screenshots.
## Needs a window:
##   godot --path . --script res://tests/troll_smoke.gd -- <folder>

var _failures := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("troll")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("TROLL ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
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
	hud.port_input.text = "57636"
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

	var mob: Node3D = director.call("_spawn_creature", "troll", player.global_position + right * 4.5)
	var sv := mob.find_child("EnemySprite", true, false) as Sprite3D
	_check(sv != null and str(sv.texture.resource_path).contains("troll"), "troll uses its 8-dir sprite atlas")
	var cols := {}
	mob.set_physics_process(false)
	for i in 8:
		mob.rotation.y = i * TAU / 8.0
		await create_timer(0.05).timeout
		cols[sv.frame % 8] = true
	_check(cols.size() == 8, "8 direction columns (%d)" % cols.size())
	mob.set_physics_process(true)

	var saw_windup := false
	var saw_strike := false
	var health_before := float(player.get("health"))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6500:
		await create_timer(0.05).timeout
		var state := str(mob.get("state"))
		if state == "windup" and not saw_windup:
			saw_windup = true
			await _shot("troll_preparando", mob)
		if state == "strike" and not saw_strike:
			saw_strike = true
			await _shot("troll_ataque", mob)
	_check(saw_windup and saw_strike, "boss attacks: windup then strike")
	_check(float(player.get("health")) < health_before, "boss slam hurts the hero (%.0f -> %.0f)" % [health_before, float(player.get("health"))])

	var stash: Dictionary = director.get("stash")
	var skull_before := int(stash.get("troll_skull", 0))
	var tusk_before := int(stash.get("troll_tusk", 0))
	mob.call("take_damage", 9999.0, player)
	await create_timer(0.6).timeout
	stash = director.get("stash")
	_check(int(stash.get("troll_tusk", 0)) >= tusk_before + 2, "drops troll tusks")
	_check(int(stash.get("troll_skull", 0)) >= skull_before + 1, "drops troll skull")


func _shot(file: String, mob: Node3D) -> void:
	await RenderingServer.frame_post_draw
	var cam := root.get_viewport().get_camera_3d()
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out.path_join(file + ".png"))
	var p := cam.unproject_position(mob.global_position + Vector3(0, 1.2, 0))
	var rect := Rect2i(int(p.x) - 150, int(p.y) - 120, 300, 220).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(rect)
	crop.resize(crop.get_width() * 3, crop.get_height() * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png(_out.path_join(file + "_zoom.png"))
