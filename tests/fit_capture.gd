extends SceneTree
## Herói na câmera do jogo (iso, 45°): rosto de perto e corpo inteiro correndo, com armadura.
##   godot --path . --resolution 700x1000 --script res://tests/fit_capture.gd -- <pasta> <armadura> <olhar>
## Saída: face_<olhar>.png, run_<armadura>_<t>.png (3 quadros da corrida), pose_<armadura>.png

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")

var _vp: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var armor: String = args[1] if args.size() > 1 else "cavaleiro"
	var look: String = args[2] if args.size() > 2 else "decidido"
	DirAccess.make_dir_recursive_absolute(out)
	_vp = SubViewport.new()
	_vp.size = Vector2i(640, 640)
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
	sun.light_energy = 1.1
	world.add_child(sun)
	var hero := CreatedHeroVisual.new()
	world.add_child(hero)
	var cam := Camera3D.new()
	cam.fov = 30.0
	world.add_child(cam)
	for _i in 3:
		await process_frame
	var app := Appearance.defaults()
	app["look"] = look
	app["eye_color"] = "azul"
	if armor != "nenhuma":
		for f: String in ["top", "bottom", "gloves", "helm", "feet"]:
			app[f] = armor
	hero.apply_appearance(app)
	hero.animate = true
	print("anims: ", hero.anim.get_animation_list())
	var dir := Vector3(-0.5, 0.0, -0.866)
	# rosto: câmera do jogo bem perto
	hero.anim.play("Idle")
	await _frames(6)
	if OS.get_environment("REST") != "":
		hero.anim.stop()
		for sk: Skeleton3D in hero.find_children("*", "Skeleton3D", true, false):
			sk.reset_bone_poses()
		await _frames(3)
	if OS.get_environment("HIDE_BODY") != "":
		for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
			if not "__" in str(mi.name):
				print("hide ", mi.name)
				mi.visible = false

	await _shoot(cam, Vector3(0, 1.62, 0), 2.2, 45.0, dir, out.path_join("face_%s.png" % look))
	var clip := "Run" if hero.anim.has_animation("Run") else "Walk"
	hero.anim.play(clip)
	for t in 3:
		hero.anim.seek(0.12 + 0.28 * t, true)
		await _frames(3)
		await _shoot(cam, Vector3(0, 0.95, 0), 4.2, 30.0, dir, out.path_join("run_%s_%d.png" % [armor, t]))
	hero.anim.play("Idle")
	await _frames(4)
	await _shoot(cam, Vector3(0, 0.95, 0), 5.0, 10.0, Vector3(0, 0, -1), out.path_join("pose_%s.png" % armor))
	await _shoot(cam, Vector3(0, 0.95, 0), 4.2, 20.0, Vector3(0.5, 0, 0.866), out.path_join("back_%s.png" % armor))
	await _shoot(cam, Vector3(0, 1.15, 0), 5.0, 0.0, Vector3(1, 0, 0), out.path_join("side_%s.png" % armor))
	quit(0)


func _shoot(cam: Camera3D, target: Vector3, dist: float, pitch: float, dir: Vector3, path: String) -> void:
	cam.position = target + dir * dist * cos(deg_to_rad(pitch)) + Vector3.UP * dist * sin(deg_to_rad(pitch))
	cam.look_at(target)
	await _frames(3)
	_vp.get_texture().get_image().save_png(path)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame
