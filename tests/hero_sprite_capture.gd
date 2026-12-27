extends SceneTree
## Puts a hero sprite preview in the real game (hosting a match) and saves
## screenshots of the 8 directions, walking, attack and dodge, plus 3x close-ups.
## Class arcanist -> Runa, guardian -> Haldor, druid -> druid. Needs a window:
##   godot --path . --script res://tests/hero_sprite_capture.gd -- <folder> [arcanist|guardian|ranger|druid]

var _out := ""
var _failures := 0
var _player: Node3D
var _cam: Camera3D
var _class := "arcanist"
var _hero := "runa"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("hero_sprite")
	_class = args[1] if args.size() > 1 else "arcanist"
	_hero = {"arcanist": "runa", "guardian": "haldor", "ranger": "sigrid", "druid": "druid"}.get(_class, "runa")
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	print("HERO SPRITE %s " % _hero, "PASS" if _failures == 0 else "FAIL (%d)" % _failures, " -> ", _out)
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
	hud.name_input.text = _hero.capitalize()
	hud.port_input.text = "57623"
	hud.start_host()
	var players := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 10000
	while players.get_child_count() == 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.05).timeout
	_check(players.get_child_count() == 1, "host spawns the player")
	_player = players.get_child(0)
	await create_timer(1.2).timeout
	_cam = root.get_viewport().get_camera_3d()
	var avatar: Node3D = _player.get("avatar")
	var sprite_hero := avatar.get_node_or_null("SpriteHero") as Node3D
	_check(sprite_hero != null and sprite_hero.visible and sprite_hero.get("hero") == _hero, "%s shows the %s sprite" % [_class, _hero])
	var modular := avatar.get_node_or_null("ModularHero") as Node3D
	_check(modular == null or not modular.visible, "3D hero hidden while the sprite is on")
	var sprite := sprite_hero.get_node("HeroSprite") as Sprite3D

	# Mouse look: the hero turns to the cursor (screen right -> E column 6,
	# screen left -> W column 2), also while walking the other way.
	var here := _cam.unproject_position(_player.global_position)
	_player.set("mouse_look", true)
	var looks := {}
	for side: Array in [[220.0, 6, "move_left"], [-220.0, 2, "move_right"]]:
		# The hidden aiming cursor follows the real OS cursor, so warp it there
		# (moving the real mouse during this check spoils it) and also feed the
		# viewport the same spot so mouse look switches on right away.
		var spot := here + Vector2(float(side[0]), 0)
		root.warp_mouse(spot)
		var motion := InputEventMouseMotion.new()
		motion.position = spot
		motion.global_position = spot
		root.push_input(motion)
		Input.action_press(side[2])
		for f in 24:
			_player.set("mouse_look", true)
			await process_frame
		await create_timer(0.2).timeout
		looks[side[1]] = sprite.frame % 8
		Input.action_release(side[2])
	await create_timer(0.3).timeout
	_check(looks[6] == 6 and looks[2] == 2, "hero faces the mouse cursor while walking away from it (%s)" % str(looks))
	_player.set("mouse_look", false)
	# Top-down aiming (hidden confined cursor) turns the hero to the cursor every
	# frame; free the mouse so the checks below can set the facing by hand.
	var rig := current_scene.get_tree().get_first_node_in_group("game_camera")
	if rig != null:
		rig.set("capture_mouse_topdown", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Any real mouse motion turns mouse look back on (and walking away from the
	# cursor is a slow backpedal that never reaches run speed): keep it off on
	# every physics tick for the rest of the capture.
	physics_frame.connect(func() -> void:
		if is_instance_valid(_player):
			_player.set("mouse_look", false))
	await create_timer(0.1).timeout

	# 8 facings: rotate the hero, the sprite must pick 8 different columns.
	var visual_root: Node3D = _player.get("visual_root")
	var frames := {}
	for i in 8:
		# Late mouse events from warp_mouse re-enable mouse look and turn the
		# hero back to the cursor: hold the facing for a few frames.
		for f in 8:
			_player.set("mouse_look", false)
			visual_root.rotation.y = i * TAU / 8.0
			await process_frame
		frames[sprite.frame % 8] = true
		await _shot(_hero + "_dir_%d" % i, true)
	_check(frames.size() == 8, "8 facings use 8 sprite columns (%d)" % frames.size())

	# Facing toward the camera must use column 0 (S).
	var toward := _cam.global_basis.z
	toward.y = 0.0
	for f in 8:
		_player.set("mouse_look", false)
		visual_root.rotation.y = atan2(-toward.x, -toward.z)
		await process_frame
	_check(sprite.frame % 8 == 0, "facing the camera uses the front (S) column")
	await _shot(_hero + "_parada", false)
	var feet := _cam.unproject_position(_player.global_position)
	var drawn := _cam.unproject_position(sprite.global_position)
	_check(feet.distance_to(drawn) < 2.0, "sprite feet stay on the player's ground point (%.1f px)" % feet.distance_to(drawn))

	# Run cycle: holding a direction must step through every run row in the atlas.
	Input.action_press("move_right")
	await create_timer(0.4).timeout
	var rows := {}
	var run_frames := 0
	var strip: Array[Image] = []
	for i in 12:
		await create_timer(1.0 / 18.0).timeout
		# Only run-sheet frames count: below run speed the 5-frame walk shows.
		if sprite.texture.resource_path.ends_with("_run.png"):
			rows[int(sprite.frame / sprite.hframes)] = true
			run_frames = sprite.vframes
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			var p := _cam.unproject_position(_player.global_position + Vector3(0, 0.9, 0))
			strip.append(img.get_region(Rect2i(int(p.x) - 50, int(p.y) - 60, 100, 110)))
	Input.action_release("move_right")
	if run_frames > 1:
		_check(rows.size() == run_frames, "run cycles through %d run frames (%d seen)" % [run_frames, rows.size()])
	else:
		_check(not rows.is_empty(), "single run key alternates with walk (no run cycle yet)")
	var sheet := Image.create(100 * strip.size(), 110, false, strip[0].get_format())
	for i in strip.size():
		sheet.blit_rect(strip[i], Rect2i(0, 0, 100, 110), Vector2i(i * 100, 0))
	sheet.resize(sheet.get_width() * 3, sheet.get_height() * 3, Image.INTERPOLATE_NEAREST)
	sheet.save_png(_out.path_join(_hero + "_corrida_ciclo.png"))
	await create_timer(0.4).timeout

	for move: String in ["move_right", "move_back"]:
		Input.action_press(move)
		await create_timer(0.7).timeout
		await _shot(_hero + "_andando_" + move, true)
		Input.action_release(move)
	avatar.play_action("attack")
	await create_timer(0.08).timeout
	_check(sprite.texture.resource_path.ends_with(_hero + "_attack.png"), "attack uses the attack pose")
	await _shot(_hero + "_ataque", true)
	await create_timer(0.6).timeout
	# Work poses: building uses the build sheet; mining and chopping the pickaxe
	# sheet when the hero has one (else the build crouch).
	var family := "res://assets/characters/sprites/%s/%s" % [_hero, "painted/" if sprite_hero.get("_painted") else ""]
	var has_mine := ResourceLoader.exists(family + _hero + "_mine.png")
	var has_chop := ResourceLoader.exists(family + _hero + "_chop.png")
	var chop_sheet := "chop" if has_chop else ("mine" if has_mine else "build")
	for work: Array in [["build", "build", "construcao"], ["mine", "mine" if has_mine else "build", "mineracao"], ["chop", chop_sheet, "corte"]]:
		avatar.play_action(work[0], 0, 0.6)
		await create_timer(0.1).timeout
		_check(sprite.texture.resource_path.ends_with("%s_%s.png" % [_hero, work[1]]), "%s uses the %s sheet (%s)" % [work[0], work[1], sprite.texture.resource_path.get_file()])
		await _shot("%s_%s" % [_hero, work[2]], true)
		await create_timer(0.6).timeout

	# Dodge: a roll is a somersault driven by the distance travelled,
	# a blink just shows the pose.
	var rolls: bool = sprite_hero.call("has_method", "spinning") and _hero != "runa"
	avatar.play_action("dodge_roll" if rolls else "dodge_blink")
	var tilts: Array[float] = []
	for i in 4:
		await create_timer(0.06).timeout
		tilts.append(rad_to_deg(sprite.global_basis.y.angle_to(_cam.global_basis.y)))
		await _shot(_hero + "_esquiva_%d" % i, true)
	if rolls:
		# The roll turns as far as the hero travels (tests/roll_capture.gd films a
		# real one): played in place it must not spin.
		_check(tilts.max() < 30.0, "a roll in place barely spins (max tilt %.0f deg)" % tilts.max())
	await create_timer(0.5).timeout
	_check(sprite.global_basis.y.angle_to(_cam.global_basis.y) < 0.01, "sprite faces the camera again after the dodge")
	if _hero == "druid":
		await _spirits()

	# F8 toggles back to the 3D hero and again to the sprite.
	var key := InputEventKey.new()
	key.keycode = KEY_F8
	key.pressed = true
	avatar.call("_unhandled_key_input", key)
	await create_timer(0.3).timeout
	_check(not sprite_hero.visible, "F8 turns the sprite off")
	avatar.call("_unhandled_key_input", key)
	await create_timer(0.3).timeout
	_check(sprite_hero.visible, "F8 turns the sprite back on")


## Druid spirits: summon the wolf on the host, then turn it into the bear; walk
## the druid around so the spirit follows, and force a bite.
func _spirits() -> void:
	var spirits: Node = current_scene.find_child("Spirits", true, false)
	_check(spirits != null, "spirits node exists")
	var me := root.multiplayer.get_unique_id()
	spirits.call("summon", _player)
	for kind: String in ["wolf", "bear"]:
		spirits.get("_spirits")[me]["kind"] = kind
		spirits.get("_spirits")[me]["until"] = Time.get_ticks_msec() / 1000.0 + 60.0
		await create_timer(0.4).timeout
		var visual: Dictionary = spirits.get("_visuals").get(me, {})
		var sprite_node: Node3D = visual.get("sprite")
		_check(sprite_node != null and sprite_node.get("hero") == kind, "%s spirit is drawn as a sprite" % kind)
		if sprite_node == null:
			continue
		var spr := sprite_node.get_node("HeroSprite") as Sprite3D
		var seen := {}
		for move: String in ["move_right", "move_back", "move_left"]:
			Input.action_press(move)
			for i in 8:
				await create_timer(0.1).timeout
				seen[spr.frame] = true
			Input.action_release(move)
		_check(spr.texture.resource_path.ends_with(kind + "_walk.png"), "%s follows with its walk sheet" % kind)
		_check(seen.size() >= 4, "%s walks with several frames and facings (%d)" % [kind, seen.size()])
		await _shot_at(kind + "_andando", (visual["node"] as Node3D).global_position)
		await create_timer(0.8).timeout
		await _shot_at(kind + "_parado", (visual["node"] as Node3D).global_position)
		spirits.get("_spirits")[me]["bite"] = 0.25
		await create_timer(0.15).timeout
		_check(spr.texture.resource_path.ends_with(kind + "_attack.png"), "%s bite uses the attack sheet" % kind)
		await _shot_at(kind + "_ataque", (visual["node"] as Node3D).global_position)
		await create_timer(0.5).timeout
	spirits.get("_spirits")[me]["until"] = 0.0
	await create_timer(0.4).timeout
	_check(spirits.get("_visuals").is_empty(), "spirit sprite is removed when dismissed")


func _shot_at(file: String, at: Vector3) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var p := _cam.unproject_position(at + Vector3(0, 0.7, 0))
	var rect := Rect2i(int(p.x) - 120, int(p.y) - 110, 240, 200).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var crop := img.get_region(rect)
	crop.resize(crop.get_width() * 3, crop.get_height() * 3, Image.INTERPOLATE_NEAREST)
	crop.save_png(_out.path_join(file + "_zoom.png"))


func _shot(file: String, closeup: bool) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out.path_join(file + ".png"))
	if closeup:
		var p := _cam.unproject_position(_player.global_position + Vector3(0, 0.9, 0))
		var rect := Rect2i(int(p.x) - 110, int(p.y) - 110, 220, 220).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		var crop := img.get_region(rect)
		crop.resize(crop.get_width() * 3, crop.get_height() * 3, Image.INTERPOLATE_NEAREST)
		crop.save_png(_out.path_join(file + "_zoom.png"))
