extends SceneTree
## Cabeça de cada penteado (campo "hair"): frente, 3/4 e costas. Saída: cabelo_<id>_<vista>.png
##   godot --path . --resolution 700x1000 --script res://tests/hair_capture.gd -- <pasta> [cor_olho] [_]
##   [penteados,separados] [roupa] [cor] [corpo] [elmo] [tamanho_da_foto] [altura_do_centro]

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const FittedHair = preload("res://scripts/player/fitted_hair.gd")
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
	_load_preview(OS.get_environment("HAIR_GLB"))
	var hero := CreatedHeroVisual.new()
	hero.in_world = false
	world.add_child(hero)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.55
	world.add_child(cam)
	for _i in 3:
		await process_frame
	hero.animate = false
	var pose := "Pose_APose" if hero.anim.has_animation("Pose_APose") else "Idle"
	hero.anim.play(pose)
	hero.anim.seek(0.0, true)
	var head := Vector3(0, float(args[9]) if args.size() > 9 else 1.66, 0)
	var views := {"frente": Vector3(0, 0, -1), "tres_quartos": Vector3(-0.7071, 0.2, -0.7071), "perfil": Vector3(-1, 0, 0), "costas": Vector3(0, 0.1, 1), "isometrica": Vector3(-0.5, 0.7071, -0.5)}
	var only: PackedStringArray = args[3].split(",") if args.size() > 3 else PackedStringArray()   # só estes penteados
	for id: String in Appearance.CHOICES["hair"]:
		if not only.is_empty() and id not in only:
			continue
		var app := Appearance.defaults()
		app["look"] = "decidido"
		app["eye_color"] = eye
		app["hair"] = id
		app["top"] = args[4] if args.size() > 4 else "nenhuma"
		app["hair_color"] = args[5] if args.size() > 5 else "castanho_escuro"
		app["body_type"] = args[6] if args.size() > 6 else "masculino"
		app["helm"] = args[7] if args.size() > 7 else "nenhum"
		cam.size = float(args[8]) if args.size() > 8 else 0.55
		hero.apply_appearance(app)
		for name: String in views:
			cam.position = head + (views[name] as Vector3).normalized() * 3.0
			cam.look_at(head)
			sun.global_basis = cam.global_basis * Basis.from_euler(Vector3(deg_to_rad(-50), deg_to_rad(-40), 0))
			for _i in 3:
				await process_frame
			_vp.get_texture().get_image().save_png(out.path_join("cabelo_%s_%s.png" % [id, name]))
	print("OK")
	quit(0)


## Prévia sem importar o projeto: usa as malhas de um .glb recém-saído do Blender.
func _load_preview(path: String) -> void:
	if path.is_empty():
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		printerr("FAIL: prévia não abriu: ", path)
		return
	var source := document.generate_scene(state)
	var made := {}
	for node: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		made[str(node.name).trim_suffix("_fitted")] = [node.mesh, node.skin]
	source.free()
	for part: String in FittedHair.PARTS:      # os que não estão na prévia repetem um que está
		if not made.has("hair__" + part):
			made["hair__" + part] = made.values()[0]
	FittedHair._resources = made
