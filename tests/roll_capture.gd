extends SceneTree
## Films a real dodge roll (move left + dodge) frame by frame and checks it:
## the sprite turns a full circle, leaves after-images (motion blur), lands with
## dust and stands upright on its feet again. Saves a contact sheet of the frames.
## Needs a window:
##   godot --path . --script res://tests/roll_capture.gd -- <folder> [ranger|guardian|druid]

const HEROES := {"ranger": "sigrid", "guardian": "haldor", "druid": "druid"}
const COLUMNS := 6
const CROP := Vector2i(150, 120)
const ZOOM := 3

var _out := ""
var _class := "ranger"
var _failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("roll_capture")
	_class = args[1] if args.size() > 1 else "ranger"
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("ROLL %s " % _class, "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
	quit(0 if _failures == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		_failures += 1


func _run() -> void:
	root.size = Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": _class, "race": "human"})
	hud.name_input.text = str(HEROES.get(_class, "hero")).capitalize()
	hud.port_input.text = "57627"
	hud.start_host()
	var players := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.1).timeout
	_check(players.get_child_count() == 1, "host spawns the player")
	var player: Node3D = players.get_child(0)
	await create_timer(1.2).timeout
	var cam := root.get_viewport().get_camera_3d()
	var avatar: Node3D = player.get("avatar")
	var sprite_hero := avatar.get_node("SpriteHero") as Node3D
	var sprite := sprite_hero.get_node("HeroSprite") as Sprite3D
	_check(sprite_hero.get("hero") == HEROES[_class], "%s shows %s" % [_class, HEROES[_class]])
	player.set("mouse_look", false)

	Input.action_press("move_left")
	await create_timer(0.35).timeout
	var fx_before := get_nodes_in_group("pixel_fx").size()
	var most_fx := 0
	Input.action_press("dodge")
	await physics_frame
	await physics_frame
	Input.action_release("dodge")
	var start := player.global_position
	var roll_end := player.global_position

	var frames: Array[Image] = []
	var turned := 0.0
	var last_angle := 0.0
	var most_ghosts := 0
	var highest := 0.0
	var roll_rows := {}
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 620:
		await RenderingServer.frame_post_draw
		var up := sprite.global_basis.y.normalized()
		var angle := atan2(up.dot(cam.global_basis.x), up.dot(cam.global_basis.y))
		turned += absf(wrapf(angle - last_angle, -PI, PI))
		last_angle = angle
		if sprite.texture != null and sprite.texture.resource_path.contains("dodge"):
			roll_rows[int(sprite.frame / sprite.hframes)] = true
		most_ghosts = maxi(most_ghosts, (sprite_hero.get("_ghosts") as Array).size())
		highest = maxf(highest, sprite.global_position.distance_to(player.global_position))
		most_fx = maxi(most_fx, get_nodes_in_group("pixel_fx").size())
		if float(player.get("_dodge_time")) > 0.0:
			roll_end = player.global_position
		var img := root.get_viewport().get_texture().get_image()
		var p := cam.unproject_position(player.global_position + Vector3(0, 0.7, 0))
		var rect := Rect2i(int(p.x) - CROP.x / 2 - 20, int(p.y) - CROP.y / 2, CROP.x, CROP.y)
		var crop := Image.create(CROP.x, CROP.y, false, img.get_format())
		crop.blit_rect(img, rect, Vector2i.ZERO)
		crop.resize(CROP.x * ZOOM, CROP.y * ZOOM, Image.INTERPOLATE_NEAREST)
		frames.append(crop)
	Input.action_release("move_left")
	await create_timer(0.4).timeout

	var travelled := Vector2(roll_end.x - start.x, roll_end.z - start.z).length()
	var uses_frames := bool(sprite_hero.call("uses_frame_roll")) if sprite_hero.has_method("uses_frame_roll") else false
	if uses_frames:
		_check(roll_rows.size() >= 2, "the multi-frame roll plays its frames (%d rows seen)" % roll_rows.size())
	else:
		_check(turned > deg_to_rad(330.0), "the roll turns a full circle (%.0f deg)" % rad_to_deg(turned))
	_check(most_ghosts >= 4, "after-images trail the roll (%d at once)" % most_ghosts)
	_check(most_fx > fx_before, "dust is kicked up (%d puffs)" % (most_fx - fx_before))
	_check(travelled > 3.0, "the dodge moves the hero (%.1f m)" % travelled)
	_check(sprite.global_basis.y.angle_to(cam.global_basis.y) < 0.01, "upright after the roll")
	_check(absf(sprite.global_basis.y.length() - 1.0) < 0.01, "no squash left after landing")

	# Contact sheet: every frame of the roll, left to right, top to bottom.
	var big := CROP * ZOOM
	var rows := ceili(frames.size() / float(COLUMNS))
	var sheet := Image.create(big.x * COLUMNS, big.y * rows, false, frames[0].get_format())
	for i in frames.size():
		sheet.blit_rect(frames[i], Rect2i(Vector2i.ZERO, big), Vector2i((i % COLUMNS) * big.x, (i / COLUMNS) * big.y))
	sheet.save_png(_out.path_join("rolamento_%s.png" % HEROES[_class]))
	print("frames ", frames.size())
