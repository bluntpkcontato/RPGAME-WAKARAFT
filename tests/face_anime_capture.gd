extends SceneTree
## Folha com os 9 olhares, masculino e feminino, de frente e de três quartos (precisa de janela):
##   godot --path . --script res://tests/face_anime_capture.gd -- <arquivo.png>
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const EDGE := 360


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var vp := SubViewport.new()
	vp.size = Vector2i(EDGE, EDGE)
	vp.own_world_3d = true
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
	var hero := Hero.new()
	hero.in_world = false
	vp.add_child(hero)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.40
	vp.add_child(cam)
	await _frames(3)
	hero.animate = false
	var looks: Array = Appearance.CHOICES["look"].keys()
	var colors := ["castanho", "azul", "verde", "violeta", "mel"]
	var sheet := Image.create(EDGE * looks.size(), EDGE * 4, false, Image.FORMAT_RGBA8)
	for row in 4:
		for i in looks.size():
			var app := Appearance.defaults()
			app["look"] = looks[i]
			app["body_type"] = "feminino" if row >= 2 else "masculino"
			app["hair"] = "chanel" if row >= 2 else "topete"
			app["eye_color"] = colors[i % colors.size()]
			hero.apply_appearance(app)
			hero.anim.play("Pose_APose")
			hero.anim.seek(0.0, true)
			var at := Vector3(0, 1.64, 0)
			cam.position = at + (Vector3(0, 0, -1) if row % 2 == 0 else Vector3(-0.6, 0.25, -0.8).normalized()) * 4.0
			cam.look_at(at)
			sun.global_transform = cam.global_transform
			sun.rotate_object_local(Vector3.RIGHT, -0.5)
			sun.rotate_object_local(Vector3.UP, -0.5)
			await _frames(4)
			var shot := vp.get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(shot, Rect2i(0, 0, EDGE, EDGE), Vector2i(i * EDGE, row * EDGE))
	sheet.save_png(out)
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
