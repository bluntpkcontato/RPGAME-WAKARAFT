extends SceneTree
## Fotos de perto das mãos com a arma de cada classe (precisa de janela):
##   godot --path . --script res://tests/hand_capture.gd -- <pasta> [luvas]
const Hero = preload("res://scripts/player/created_hero_visual.gd")


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(600, 600)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a3a3a0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.32, 0.32, 0.32)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.15
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	for shot: Array in [["guardian", "GuardIdle", "hand.r"], ["arcanist", "Idle", "hand.r"], ["ranger", "BowIdle", "hand.l"]]:
		var hero := Hero.new()
		hero.in_world = false
		vp.add_child(hero)
		for i in 3:
			await process_frame
		hero.apply_profile({"class": shot[0]})
		if OS.get_cmdline_user_args().size() > 1:   # 2º argumento: luvas do set (ex.: dragao)
			var app: Dictionary = preload("res://scripts/player/hero_appearance.gd").defaults()
			app["gloves"] = OS.get_cmdline_user_args()[1]
			hero.apply_appearance(app)
		hero.set_class_gear_enabled(true)
		hero.anim.play(shot[1])
		var sk: Skeleton3D = hero.model.find_children("*", "Skeleton3D", true, false)[0]
		for i in 20:
			await process_frame
		var bone := sk.find_bone(shot[2])
		var pose := sk.global_transform * sk.get_bone_global_pose(bone)
		var at := pose.origin + pose.basis.y.normalized() * 0.06
		for holder: BoneAttachment3D in sk.find_children("*", "BoneAttachment3D", true, false):
			if holder.has_meta("fist"):      # a pose final (com a empunhadura) é a do punho
				at = holder.global_transform * Vector3(0, 0.06, 0)
		var views := {"frente": Vector3(0, 0.1, -1), "fora": Vector3(1 if shot[2] == "hand.r" else -1, 0.1, -0.2),
				"cima": Vector3(0.1, 1, -0.3), "dentro": Vector3(-1 if shot[2] == "hand.r" else 1, 0.2, -0.4)}
		for name: String in views:
			cam.size = 0.34
			cam.near = 2.6    # corta o corpo que estiver na frente da mão
			cam.far = 3.4
			cam.position = at + (views[name] as Vector3).normalized() * 3.0
			cam.look_at(at)
			sun.global_transform = cam.global_transform
			sun.rotate_object_local(Vector3.RIGHT, -0.5)
			for i in 4:
				await process_frame
			vp.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [shot[0], name]))
		hero.queue_free()
		await process_frame
	quit()
