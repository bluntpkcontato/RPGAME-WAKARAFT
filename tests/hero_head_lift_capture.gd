extends SceneTree
## Compare the actual animated hero at the game's 45-degree camera pitch.
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const HeadLift = preload("res://scripts/player/head_lift.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 640)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("66746a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.45)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-45, 135, 0)
	vp.add_child(sun)
	var player := Node3D.new()
	player.add_to_group("players")
	vp.add_child(player)
	var hero := Hero.new()
	player.add_child(hero)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.2
	vp.add_child(camera)
	camera.position = Vector3(0.0, 4.0, -3.0)
	camera.look_at(Vector3(0.0, 1.0, 0.0))
	await process_frame
	var modifier: HeadLift = hero.get("_head_lift")
	if modifier == null or not is_equal_approx(modifier.lift_degrees, HeadLift.HERO_LIFT_DEGREES):
		printerr("FAIL: actual player does not use the stronger lift")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	for angle: float in [HeadLift.LIFT_DEGREES, HeadLift.HERO_LIFT_DEGREES]:
		modifier.lift_degrees = angle
		for i in 6:
			await process_frame
		if DisplayServer.get_name() != "headless" and not args.is_empty():
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(args[0].path_join("head_%d.png" % int(angle)))
	print("PASS: actual player's HeadLift uses ", modifier.lift_degrees, " degrees")
	quit()
