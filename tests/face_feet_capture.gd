extends SceneTree
## Fotos de perto do rosto e dos pés do herói em algumas poses (precisa de janela):
##   godot --path . --script res://tests/face_feet_capture.gd -- <pasta> [sem_linhas]
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const AnimeInk = preload("res://scripts/combat/anime_ink.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	if args.size() > 1:
		AnimeInk.inner_lines = false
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
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4, 4)
	floor_mesh.mesh = plane
	vp.add_child(floor_mesh)
	var hero := Hero.new()
	hero.in_world = false
	vp.add_child(hero)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	await _frames(3)
	hero.animate = false

	var shots := [
		["rosto_frente", "undercut_topete", "Pose_APose", 0.0, Vector3(0, 1.64, 0), Vector3(0, 0, -1), 0.45],
		["rosto_tres", "undercut_topete", "Pose_APose", 0.0, Vector3(0, 1.64, 0), Vector3(-0.7, 0, -0.7), 0.45],
		["rosto_perfil", "undercut_topete", "Pose_APose", 0.0, Vector3(0, 1.64, 0), Vector3(-1, 0, 0), 0.45],
		["rosto_medio", "medio_ombro", "Pose_APose", 0.0, Vector3(0, 1.64, 0), Vector3(0, 0, -1), 0.45],
		["pe_parado", "undercut_topete", "Idle", 0.0, Vector3(0, 0.2, 0), Vector3(-0.7, 0.35, -0.7), 0.75],
		["pe_anda", "undercut_topete", "Walk", 0.6, Vector3(0, 0.2, 0), Vector3(-1, 0.15, 0), 1.0],
		["pe_corre", "undercut_topete", "Run", 0.35, Vector3(0, 0.25, 0), Vector3(-1, 0.15, 0), 1.1],
		["pe_guarda", "undercut_topete", "GuardIdle", 0.3, Vector3(0, 0.2, 0), Vector3(-0.5, 0.5, -0.7), 0.9],
	]
	for shot: Array in shots:
		var app := Appearance.defaults()
		app["hair"] = "topete" if shot[1] == "undercut_topete" else "medio"
		hero.apply_appearance(app)
		hero.anim.play(shot[2])
		hero.anim.seek(hero.anim.get_animation(shot[2]).length * float(shot[3]), true)
		var at: Vector3 = shot[4]
		cam.size = shot[6]
		cam.position = at + (shot[5] as Vector3).normalized() * 4.0
		cam.look_at(at)
		sun.global_transform = cam.global_transform
		sun.rotate_object_local(Vector3.RIGHT, -0.5)
		sun.rotate_object_local(Vector3.UP, -0.5)
		await _frames(5)
		vp.get_texture().get_image().save_png(out.path_join(shot[0] + ".png"))
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame
