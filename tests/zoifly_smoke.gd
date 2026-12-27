extends SceneTree
## Zoifly in the real game: 8-direction sprite atlas, keeps mid-range distance,
## fires its crimson eye beam and swoops in (lunge), hurts the hero, and on
## death drops bat-wing membrane into the stash. Saves screenshots.
## Needs a window:
##   godot --path . --script res://tests/zoifly_smoke.gd -- <folder>

var _failures := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("zoifly")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("ZOIFLY ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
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
	hud.port_input.text = "57634"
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

	var mob: Node3D = director.call("_spawn_creature", "zoifly", player.global_position + right * 2.2)
	var sv := mob.find_child("EnemySprite", true, false) as Sprite3D
	_check(sv != null and str(sv.texture.resource_path).contains("zoifly"), "zoifly uses its sprite atlas")
	var cols := {}
	mob.set_physics_process(false)
	for i in 8:
		mob.rotation.y = i * TAU / 8.0
		await create_timer(0.05).timeout
		cols[sv.frame % 8] = true
	_check(cols.size() == 8, "8 direction columns (%d)" % cols.size())
	mob.set_physics_process(true)

	var start_gap := _gap(mob, player)
	var max_gap := start_gap
	var saw_windup := false
	var saw_strike := false
	var fx := {}
	var health_before := float(player.get("health"))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6500:
		await create_timer(0.05).timeout
		max_gap = maxf(max_gap, _gap(mob, player))
		var state := str(mob.get("state"))
		if state == "windup" and not saw_windup:
			saw_windup = true
			await _shot("zoifly_preparando", mob)
		if state == "strike" or state == "lunge":
			fx[str((mob.get("_attack") as Dictionary).get("fx", "lunge"))] = true
			if not saw_strike:
				saw_strike = true
				await _shot("zoifly_ataque", mob)
	_check(max_gap > start_gap + 1.0, "backs away to hover range (%.1f m -> %.1f m)" % [start_gap, max_gap])
	_check(saw_windup and saw_strike, "attacks: windup then strike/lunge")
	_check(fx.size() >= 1, "uses its attacks (%s)" % ", ".join(fx.keys()))
	_check(float(player.get("health")) < health_before, "attacks hurt the hero (%.0f -> %.0f)" % [health_before, float(player.get("health"))])

	var wing_before := int((director.get("stash") as Dictionary).get("bat_wing", 0))
	mob.call("take_damage", 999.0, player)
	await create_timer(0.6).timeout
	var wing_after := int((director.get("stash") as Dictionary).get("bat_wing", 0))
	_check(wing_after >= wing_before + 1, "drops bat-wing membrane (%d -> %d)" % [wing_before, wing_after])


func _gap(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


func _shot(file: String, mob: Node3D) -> void:
	await RenderingServer.frame_post_draw
	var cam := root.get_viewport().get_camera_3d()
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out.path_join(file + ".png"))
	var p := cam.unproject_position(mob.global_position + Vector3(0, 0.8, 0))
	var rect := Rect2i(int(p.x) - 130, int(p.y) - 100, 260, 190).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(rect)
	crop.resize(crop.get_width() * 3, crop.get_height() * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png(_out.path_join(file + "_zoom.png"))
