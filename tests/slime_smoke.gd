extends SceneTree
## Orchard Slime in the real game: sprite in 8 directions, spits acid and hops
## onto the hero (lunge, airborne "jump" pose lifted off the ground), hurts the
## hero, and on death drops slime gel into the stash. Saves screenshots.
## Needs a window:
##   godot --path . --script res://tests/slime_smoke.gd -- <folder>

var _failures := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("slime")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("SLIME ", "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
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
	hud.port_input.text = "57632"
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

	# Close to the hero: it must back away to its casting range.
	var mage: Node3D = director.call("_spawn_creature", "slime", player.global_position + right * 4.0)
	var sv := mage.find_child("EnemySprite", true, false) as Sprite3D
	_check(sv != null and str(sv.texture.resource_path).contains("slime"), "the slime uses its sprite atlas")
	var cols := {}
	mage.set_physics_process(false)
	for i in 8:
		mage.rotation.y = i * TAU / 8.0
		await create_timer(0.05).timeout
		cols[sv.frame % 8] = true
	_check(cols.size() == 8, "8 direction columns (%d)" % cols.size())
	mage.set_physics_process(true)
	var max_lift := 0.0
	var saw_windup := false
	var saw_strike := false
	var fx := {}
	var health_before := float(player.get("health"))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000:
		await create_timer(0.05).timeout
		var state := str(mage.get("state"))
		if state == "lunge":
			max_lift = maxf(max_lift, sv.global_position.y - mage.global_position.y)
			if max_lift > 0.3 and not FileAccess.file_exists(_out.path_join("gosma_pulo.png")):
				await _shot("gosma_pulo", mage)
		if state == "windup" and not saw_windup:
			saw_windup = true
			await _shot("gosma_preparando", mage)
		if state == "strike" and not saw_strike:
			saw_strike = true
			fx[str((mage.get("_attack") as Dictionary).get("fx", ""))] = true
			await _shot("gosma_ataque", mage)
		elif state == "strike":
			fx[str((mage.get("_attack") as Dictionary).get("fx", ""))] = true
	_check(max_lift > 0.3, "hops off the ground in its lunge (%.2f m)" % max_lift)
	_check(saw_windup and saw_strike, "casts: windup then strike")
	_check(fx.size() >= 2, "uses both attacks (%s)" % ", ".join(fx.keys()))
	_check(float(player.get("health")) < health_before, "its attacks hurt the hero (%.0f -> %.0f)" % [health_before, float(player.get("health"))])

	# Kill it: bone dust lands in the stash.
	var dust_before := int((director.get("stash") as Dictionary).get("slime_gel", 0))
	mage.call("take_damage", 999.0, player)
	await create_timer(0.6).timeout
	var loot: Node = director.get("loot")
	for bag: Dictionary in (loot.get("bags") as Dictionary).values():   # a geleia agora é sorteio (collect_smoke mede)
		bag["loot"]["slime_gel"] = 1
	for id: int in (loot.get("bags") as Dictionary).keys():
		(loot.get("bags") as Dictionary)[id]["pos"] = player.global_position
		loot.call("take", id)
	var dust_after := int((director.get("stash") as Dictionary).get("slime_gel", 0))
	_check(dust_after >= dust_before + 1, "drops slime gel (%d -> %d)" % [dust_before, dust_after])


func _gap(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


func _shot(file: String, mage: Node3D) -> void:
	await RenderingServer.frame_post_draw
	var cam := root.get_viewport().get_camera_3d()
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out.path_join(file + ".png"))
	var p := cam.unproject_position(mage.global_position + Vector3(0, 0.8, 0))
	var rect := Rect2i(int(p.x) - 130, int(p.y) - 100, 260, 190).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(rect)
	crop.resize(crop.get_width() * 3, crop.get_height() * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png(_out.path_join(file + "_zoom.png"))
