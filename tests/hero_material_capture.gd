extends SceneTree
## Comparison with the same profile, lighting and camera; no saved profile touched.
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(960, 960)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#566c57")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#b7b9ae")
	env.environment.ambient_light_energy = 0.48
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("#fff3dc")
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, 135, 0)
	vp.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	floor_mesh.mesh = plane
	var ground := StandardMaterial3D.new()
	ground.albedo_color = Color("#41614a")
	floor_mesh.material_override = ground
	vp.add_child(floor_mesh)
	var player := Node3D.new()
	player.add_to_group("players")
	vp.add_child(player)
	var hero := Hero.new()
	var app := Appearance.defaults()
	app["hair"] = "coque"
	app["hair_color"] = "platinado"
	app["skin"] = "morena"
	app["look"] = "decidido"
	app["top"] = "camisa"
	app["top_color"] = "carvao"
	app["bottom_color"] = "carvao"
	app["feet"] = "descalco"
	hero.appearance = app
	player.add_child(hero)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(camera)
	await process_frame
	hero.animate = false
	hero.anim.play("Idle")
	hero.anim.seek(0.0, true)
	hero.anim.pause()
	var views := {"corpo": [Vector3(-0.65, 2.3, -4), Vector3(0, 0.99, 0), 2.10],
		"rosto": [Vector3(-0.48, 2.0, -2), Vector3(0, 1.67, 0), 0.62],
		"jogo": [Vector3(0, 5, -4), Vector3(0, 0.9, 0), 5.5]}
	for name: String in views:
		var view: Array = views[name]
		camera.position = view[0]
		camera.look_at(view[1])
		camera.size = view[2]
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(out.path_join(name + ".png"))
	# Actual class equipment and the existing gameplay head-lift modifier.
	hero.animate = true
	hero.apply_profile({"class":"guardian", "appearance":app})
	camera.position = Vector3(0, 4.0, -3.0)
	camera.look_at(Vector3(0, 0.95, 0))
	camera.size = 3.4
	for i in 14:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out.path_join("guardiao_jogo.png"))
	print("PASS: reference comparison rendered")
	quit()
