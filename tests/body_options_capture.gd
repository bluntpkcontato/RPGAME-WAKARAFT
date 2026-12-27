extends SceneTree
## Corpo e rosto do criador em quadros lado a lado (uma imagem por caso).
##   godot --path . --script res://tests/body_options_capture.gd -- <pasta> <prefixo> <json: [{aparência, "_view": "corpo|costas|lado|cabeca|perfil|tq", "_anim": "Idle", "_t": 0.0}]>
const Visual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const VIEWS := {
	"corpo": [Vector3(0, 0, -1), 0.95, 2.05], "costas": [Vector3(0, 0, 1), 0.95, 2.05], "lado": [Vector3(-1, 0, 0), 0.95, 2.05],
	"corpo_tq": [Vector3(-0.7, 0.1, -0.7), 0.95, 2.05], "torso": [Vector3(-0.6, 0.1, -0.8), 1.15, 0.9],
	"cabeca": [Vector3(0, 0, -1), 1.66, 0.42], "perfil": [Vector3(-1, 0, 0), 1.66, 0.42], "tq": [Vector3(-0.7, 0, -0.7), 1.66, 0.42],
	"jogo": [Vector3(-0.5, 0.9, -0.7), 0.95, 2.6],
}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(args[2]))
	var vp := SubViewport.new()
	vp.size = Vector2i(400, 560)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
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
	var hero := Visual.new()
	hero.in_world = false
	vp.add_child(hero)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	for _i in 3:
		await process_frame
	hero.animate = false
	var sheet := Image.create(400 * mini(cases.size(), 6), 560 * ceili(cases.size() / 6.0), false, Image.FORMAT_RGB8)
	for n in cases.size():
		var app := Appearance.defaults()
		app.merge(cases[n], true)
		var t0 := Time.get_ticks_msec()
		hero.apply_appearance(app)
		print(n, " aplicar ms: ", Time.get_ticks_msec() - t0)
		hero.anim.play(str(cases[n].get("_anim", "Pose_APose" if hero.anim.has_animation("Pose_APose") else "Idle")))
		hero.anim.seek(float(cases[n].get("_t", 0.0)), true)
		var view: Array = VIEWS[cases[n].get("_view", "corpo")]
		var at := Vector3(0, view[1], 0)
		cam.size = view[2]
		cam.position = at + (view[0] as Vector3).normalized() * 4.0
		cam.look_at(at)
		sun.global_basis = cam.global_basis * Basis.from_euler(Vector3(deg_to_rad(-50), deg_to_rad(-40), 0))
		for _i in 4:
			await process_frame
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(0, 0, 400, 560), Vector2i(400 * (n % 6), 560 * int(n / 6)))
	sheet.save_png(args[0].path_join(args[1] + ".png"))
	print("OK")
	quit(0)
