extends SceneTree
## Guardião com cada escudo novo, na câmera do jogo: godot --path . --resolution 700x1000 --script res://tests/shield_capture.gd -- <pasta>
const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
var _vp: SubViewport

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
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
	env.environment.background_color = Color("5d6b4a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.45)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	world.add_child(sun)
	var hero := CreatedHeroVisual.new()
	world.add_child(hero)
	var cam := Camera3D.new()
	cam.fov = 30.0
	world.add_child(cam)
	for _i in 3:
		await process_frame
	hero.apply_profile({"class": "guardian", "appearance": Appearance.defaults()})
	hero.animate = true
	for id: String in ["", "iron_shield", "marsh_shield", "troll_shield", "runic_shield", "dragon_shield"]:
		hero.set_shield_skin(id)
		hero.anim.play("Idle")
		for _i in 6:
			await process_frame
		var dir := Vector3(0.95, 0.0, -0.3).normalized()   # pelo lado do escudo (esquerda do herói), de frente
		cam.position = Vector3(0, 1.0, 0) + dir * 3.6 + Vector3.UP * 0.5
		cam.look_at(Vector3(0.1, 0.95, 0))
		for _i in 4:
			await process_frame
		_vp.get_texture().get_image().save_png(out.path_join("shield_%s.png" % (id if id != "" else "base")))
	quit(0)
