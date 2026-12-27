extends SceneTree
## Deterministic before/after capture for the graphical leap (Forward+, lighting,
## SSAO/SSIL, fog, ground/trail/foliage shaders).
## Run with a window (not --headless):
##   godot --path . --script res://tests/graphics_leap_capture.gd -- <out_dir>

const MAIN_SCENE := "res://scenes/world/main.tscn"
const CAMP_POS := Vector3(-1.8, 0.05, 1.4)
const BRIDGE_POS := Vector3(-45.0, 0.12, 4.0)
const PASSAGE_POS := Vector3(0.8, 0.05, -7.8)

var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "res://docs/art/graphics_leap/run"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var ok := await _run()
	print("GRAPHICS LEAP CAPTURE ", "DONE -> " + _out if ok else "FAIL")
	quit(0 if ok else 1)


func _run() -> bool:
	root.size = Vector2i(1280, 720)
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	await _frames(6)

	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"race": "human", "class": "guardian", "hair": "short", "hair_color": "chestnut", "outfit": "pine"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57811"
	hud.start_host()

	var players_root := current_scene.get_node("Players")
	var deadline := Time.get_ticks_msec() + 15000
	while players_root.get_child_count() == 0:
		if Time.get_ticks_msec() > deadline:
			push_error("player did not spawn")
			return false
		await create_timer(0.05).timeout

	var player: Node3D = players_root.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	var day_night: Node = current_scene.get_node("DayNight")
	await _frames(10)

	# A campfire beside the clearing hearth, so lights & AO shine.
	director.get("stash")["wood"] = 60
	player.global_position = Vector3(-12.0, 0.1, -2.5)
	await _frames(2)
	director.rpc_id(1, "request_campfire", player.global_position + Vector3(0, 0, -2.0))
	await _frames(6)

	# 1. Camp at midday
	_set_time(director, day_night, "day", 0.45, 0.48)
	_place(player, CAMP_POS, 35.0)
	await create_timer(3.2).timeout  # let chapter banner fade
	_place(player, CAMP_POS, 35.0)
	await _frames(8)
	await _shot("01_camp_day")

	# 2. Camp at night (hearth + torches + moonlight contrast)
	_set_time(director, day_night, "night", 0.50, 1.00)
	_place(player, CAMP_POS, 35.0)
	await create_timer(1.2).timeout
	await _frames(8)
	await _shot("02_camp_night")

	# 3. River bridge at golden afternoon
	_set_time(director, day_night, "day", 0.65, 0.62)
	_place(player, BRIDGE_POS, -20.0)
	await create_timer(1.2).timeout
	_place(player, BRIDGE_POS, -20.0)
	await _frames(8)
	await _shot("03_river_bridge_day")

	# 4. Forest passage at golden dusk (sunset rays + fog + gate)
	_set_time(director, day_night, "dusk", 0.55, 0.735)
	_place(player, PASSAGE_POS, 25.0)
	await create_timer(1.2).timeout
	_place(player, PASSAGE_POS, 25.0)
	await _frames(8)
	await _shot("04_dusk_passage")

	hud.leave_button.pressed.emit()
	await _frames(3)
	return true


func _set_time(director: Node, day_night: Node, phase: String, phase_frac: float, shown: float) -> void:
	director.call("_enter_phase", phase)
	director.set("phase_time", float(director.get("phase_length")) * phase_frac)
	day_night.set("_shown", shown)
	day_night.call("_apply", shown)


func _place(player: Node3D, pos: Vector3, yaw_deg: float) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.get_node("VisualRoot").rotation.y = deg_to_rad(yaw_deg)
	player.reset_physics_interpolation()
	var cam := current_scene.get_node_or_null("CameraRig")
	if cam != null:
		cam.call("set_target", player, true)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var full := ProjectSettings.globalize_path(_out).path_join(label + ".png")
	root.get_texture().get_image().save_png(full)
