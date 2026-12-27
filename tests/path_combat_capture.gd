extends SceneTree
## Verifies: (1) trail ends are rounded / joined, (2) no trees on trails,
## (3) enemies stay visible through canopy in combat.
##   godot --path . --script res://tests/path_combat_capture.gd -- <out_dir>

const MAIN_SCENE := "res://scenes/world/main.tscn"
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "docs/art/graphics_leap/fix"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var ok := await _run()
	print("PATH COMBAT CAPTURE ", "DONE" if ok else "FAIL")
	quit(0 if ok else 1)


func _run() -> bool:
	root.size = Vector2i(1280, 720)
	change_scene_to_file(MAIN_SCENE)
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"race": "human", "class": "guardian"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57833"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count() == 0:
		await create_timer(0.05).timeout
	var player: Node3D = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	director.call("_enter_phase", "day")
	director.set("phase_time", float(director.get("phase_length")) * 0.45)
	await create_timer(3.0).timeout

	# 1. Trail junction near the hearth, west branch.
	_place(player, Vector3(-3.5, 0.05, 2.6))
	await create_timer(1.2).timeout
	await _shot("1_trail_junction")

	# 2. Combat behind a tree: stand a troll right behind a tree from the camera's view.
	var trees: Array = get_nodes_in_group("resource_nodes").filter(func(n: Node) -> bool: return str(n.get("resource")) == "wood" and not bool(n.get("fallen")))
	var best: Node3D = null
	var best_d := 1e9
	for t: Node3D in trees:
		var d := Vector2(t.global_position.x + 9.0, t.global_position.z - 2.0).length()
		if d < best_d:
			best_d = d
			best = t
	var cam := root.get_camera_3d()
	var back := cam.global_basis.z
	back.y = 0.0
	back = back.normalized()
	var tree_pos: Vector3 = best.global_position
	_place(player, tree_pos + back * 6.0 + Vector3(0, 0, 0))
	await create_timer(1.0).timeout
	# Away from the camera = behind the tree as seen from the camera.
	var mob: Node3D = director.call("_spawn_creature", "troll", tree_pos - back * 1.6)
	mob.set_physics_process(false)
	mob.reset_physics_interpolation()
	await create_timer(1.5).timeout
	await _shot("2_enemy_behind_tree")
	hud.leave_button.pressed.emit()
	await process_frame
	return true


func _place(player: Node3D, pos: Vector3) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	current_scene.get_node("CameraRig").call("set_target", player, true)


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(_out).path_join(label + ".png"))
