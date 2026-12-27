extends SceneTree
## The same frozen scene before and after the anti-aliasing fix, at gameplay zoom
## and close up, by day and by night, with the frame time of each.
##   godot --path . --disable-vsync --script res://tests/aa_capture.gd -- <out> antes|depois [fullhd]

## Second argument "antes": the old settings; "depois": what the game now does.
const SHOTS_PER_SETUP := 90

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var label := args[1]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1920, 1080) if args.size() > 2 else Vector2i(1280, 720)
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	for i in 6:
		await process_frame
	var hud: Variant = current_scene.find_child("MultiplayerHud", true, false)
	hud.character_creator.set_profile({"class": "guardian", "race": "human"})
	hud.name_input.text = "Haldor"
	hud.port_input.text = "57891"
	hud.start_host()
	var players := current_scene.get_node("Players")
	while players.get_child_count() == 0:
		await create_timer(0.05).timeout
	var player: Node3D = players.get_child(0)
	var director: Node = current_scene.get_node("GameDirector")
	director.call("_enter_phase", "day")
	await create_timer(6.0).timeout
	var camera := root.get_camera_3d()
	var right := Vector3(camera.global_basis.x.x, 0, camera.global_basis.x.z).normalized()
	var spot := 1.8
	for kind: String in ["goblin", "wolf", "troll"]:
		var mob: Node3D = director.call("_spawn_creature", kind, player.global_position + right * spot)
		mob.set_physics_process(false)
		mob.rotation.y = deg_to_rad(90.0)
		spot += 1.6
	await create_timer(2.0).timeout
	var size := camera.size
	# The camera rig would put its own zoom back every frame.
	camera.get_parent().process_mode = Node.PROCESS_MODE_DISABLED
	for phase: String in ["day", "night"]:
		if phase == "night":
			director.call("_enter_phase", "night")
			await create_timer(3.5).timeout
		for zoom: Array in [["jogo", 1.0], ["perto", 0.45], ["longe", 1.35]]:
			camera.size = size * float(zoom[1])
			if label == "antes":
				root.scaling_3d_scale = 1.0
			await create_timer(0.5).timeout
			RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
			var start := Time.get_ticks_usec()
			for i in SHOTS_PER_SETUP:
				await process_frame
			var ms := (Time.get_ticks_usec() - start) / 1000.0 / SHOTS_PER_SETUP
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s_%s_%s.png" % [phase, zoom[0], label]))
			print("%s %s %s scale %.2f: %.2f ms (gpu %.2f)" % [phase, zoom[0], label, root.scaling_3d_scale, ms,
					RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())])
	quit()
