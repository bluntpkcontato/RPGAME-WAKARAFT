extends SceneTree
## Rosto de perto de cada olhar desenhado (campo "look"), em duas vistas (frente e 3/4),
## com o mesmo cabelo. Saída: olhar_<id>_frente.png / olhar_<id>_tres_quartos.png
##   godot --path . --resolution 700x1000 --script res://tests/look_capture.gd -- <pasta> [cor_olho] [cabelo]

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")

var _vp: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var eye: String = args[1] if args.size() > 1 else "castanho"
	var hair: String = args[2] if args.size() > 2 else "topete"
	DirAccess.make_dir_recursive_absolute(out)
	_vp = SubViewport.new()
	_vp.size = Vector2i(512, 512)
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var world := Node3D.new()
	_vp.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a3a3a0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.32, 0.32, 0.32)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.15
	world.add_child(sun)
	var hero := CreatedHeroVisual.new()
	hero.in_world = false
	world.add_child(hero)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.30
	world.add_child(cam)
	for _i in 3:
		await process_frame
	hero.animate = false
	var pose := "Pose_APose" if hero.anim.has_animation("Pose_APose") else "Idle"
	hero.anim.play(pose)
	hero.anim.seek(0.0, true)
	var head := Vector3(0, 1.62, 0)
	var views := {"frente": Vector3(0, 0, -1), "tres_quartos": Vector3(-0.7071, 0, -0.7071)}
	for id: String in Appearance.CHOICES["look"]:
		var app := Appearance.defaults()
		app["look"] = id
		app["eye_color"] = eye
		app["hair"] = hair
		app["top"] = "nenhuma"
		hero.apply_appearance(app)
		for name: String in views:
			cam.position = head + (views[name] as Vector3).normalized() * 3.0
			cam.look_at(head)
			sun.global_basis = cam.global_basis * Basis.from_euler(Vector3(deg_to_rad(-50), deg_to_rad(-40), 0))
			for _i in 4:
				await process_frame
			_vp.get_texture().get_image().save_png(out.path_join("olhar_%s_%s.png" % [id, name]))
	print("OK")
	quit(0)
