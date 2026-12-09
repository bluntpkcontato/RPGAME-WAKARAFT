extends SceneTree
## Rigged Guardian pilot (KayKit) + six pixel FX.
##   Validate: godot --headless --path . --script res://tests/guardian_pilot.gd
##   Capture:  godot --path . --script res://tests/guardian_pilot.gd -- --capture
## Captures land in docs/pilot/ (game camera, HUD on).

const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const SPOT := Vector3(0.6, 0.05, -6.0)
var failures := 0
var _capture := false


func _initialize() -> void:
	_capture = OS.get_cmdline_user_args().has("--capture")
	call_deferred("run")


func check(value: bool, message: String) -> void:
	print("PASS " if value else "FAIL ", message)
	if not value:
		failures += 1


func run() -> void:
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var network := root.get_node("NetworkManager")
	network.host_game(57483, "Guardião / Guardian", {"race": "human", "class": "guardian"})
	await create_timer(0.4).timeout
	var character = current_scene.get_node("Players/1")
	check(ProjectSettings.get_setting("ecos_do_ermo/visual/guardian_pilot", null) != null, "project setting ecos_do_ermo/visual/guardian_pilot exists")
	character.avatar.pilot_enabled = true
	await create_timer(0.2).timeout
	var pilot = character.avatar.get_node("GuardianPilot")
	check(pilot.visible and not character.avatar.get_node("Body").visible, "pilot replaces the procedural body")
	check(pilot.player.get_animation_list().size() > 50, "KayKit clips imported")
	check(pilot.playback.get_current_node() == "idle", "AnimationTree idle")

	# Locomotion rate follows real speed so feet stay planted.
	pilot.ratio = 0.2
	pilot.ground_speed = 1.0
	var walk_rate: float = pilot._locomotion()
	pilot.ratio = 1.0
	pilot.ground_speed = float(character.move_speed)
	var run_rate: float = pilot._locomotion()
	check(absf(walk_rate - 1.0 / (pilot.walk_clip_speed * pilot.model_scale)) < 0.01, "walk clip rate matches speed (%.2fx)" % walk_rate)
	check(run_rate > 1.0 and run_rate <= 3.0, "run clip rate matches speed (%.2fx)" % run_rate)

	for kind in ["attack", "chop", "mine", "build", "revive", "dodge_dash", "block", "charged", "special", "hit"]:
		pilot.action(kind, 0, 0.5)
		await create_timer(0.12).timeout
		check(pilot.playback.get_current_node() == ("combo0" if kind == "attack" else kind), "action " + kind)
	check(pilot.axe.visible == false and pilot.hammer.visible == false, "tools hide outside gathering")

	# Hit-stop freezes only the model, never Engine.time_scale.
	pilot.action("attack", 2, 0.5)
	await process_frame
	var before: float = pilot.playback.get_current_play_position()
	character.avatar.hit_stop(0.2)
	await create_timer(0.1).timeout
	check(is_equal_approx(before, pilot.playback.get_current_play_position()), "hit-stop holds the pose")
	check(Engine.time_scale == 1.0, "hit-stop leaves global time alone")

	var rig = current_scene.get_node("CameraRig")
	character.global_position = SPOT
	character.reset_physics_interpolation()
	rig.set_target(character, true)
	await create_timer(0.3).timeout
	get_tree_call_shake(0.5)
	check(rig._trauma > 0.4, "camera shake responds")
	await create_timer(0.6).timeout

	# Every effect spawns, renders over the character and frees itself.
	var spots := {
		"impact": SPOT + Vector3(0.0, 0.8, 0.9), "impact_big": SPOT + Vector3(0.9, 0.8, 0.2),
		"block": SPOT + Vector3(0.3, 1.0, 0.3), "dodge": SPOT + Vector3(0, 0.15, 0),
		"wood": SPOT + Vector3(-1.2, 1.4, 0.6), "stone": SPOT + Vector3(1.2, 0.6, 0.8), "brado": SPOT + Vector3(0, 0.25, 0),
	}
	# Face the camera for the captures.
	character.visual_root.rotation.y = -PI * 0.75
	for kind: String in spots:
		var count := get_nodes_in_group("pixel_fx").size()
		PixelFx.emit(current_scene, spots[kind], kind, Vector3(1, 0, 1).normalized())
		check(get_nodes_in_group("pixel_fx").size() > count, "pixel FX " + kind + " spawned")
		if kind == "brado":
			pilot.action("special", 0, 0.6)
		elif kind == "block":
			pilot.action("block", 0, 0.4)
		elif kind == "wood":
			pilot.action("chop", 0, 0.5)
		elif kind == "stone":
			pilot.action("mine", 0, 0.5)
		elif kind == "dodge":
			pilot.action("dodge_dash", 0, 0.3)
		else:
			pilot.action("attack", 2 if kind == "impact_big" else 0, 0.42)
		if _capture:
			await create_timer(0.07).timeout
			await RenderingServer.frame_post_draw
			_save("pilot_" + kind)
		await create_timer(0.8).timeout
	if _capture:
		pilot.action("special", 0, 0.01)
		await create_timer(0.4).timeout
		character.visual_root.rotation.y = -PI * 0.75
		await RenderingServer.frame_post_draw
		_save("guardian")
	await create_timer(0.6).timeout
	check(get_nodes_in_group("pixel_fx").is_empty(), "FX freed after lifetime")

	# F6 toggles back to the procedural avatar.
	var key := InputEventKey.new()
	key.keycode = KEY_F6
	key.pressed = true
	character.avatar._unhandled_key_input(key)
	await process_frame
	await process_frame
	check(not pilot.visible and character.avatar.get_node("Body").visible, "F6 returns to the procedural avatar")

	network.leave_game()
	await process_frame
	print("GUARDIAN PILOT ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func get_tree_call_shake(strength: float) -> void:
	call_group("game_camera", "shake", strength)


func _save(shot: String) -> void:
	DirAccess.make_dir_recursive_absolute("res://docs/pilot")
	root.get_texture().get_image().save_png("res://docs/pilot/" + shot + ".png")
