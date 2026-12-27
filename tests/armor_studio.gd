extends SceneTree
## Estúdio de armadura: herói com as peças do set (elmo, peitoral, luvas, calça, botas) de perto,
## luz neutra presa à câmera, em pose parada e em quadros de corrida e ataque.
##   godot --path . --resolution 700x1000 --script res://tests/armor_studio.gd -- <pasta> [set | campo=id,campo=id]

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")

var _vp: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var piece: String = args[1] if args.size() > 1 else "dragao"
	DirAccess.make_dir_recursive_absolute(out)
	_vp = SubViewport.new()
	_vp.size = Vector2i(900, 900)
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
	world.add_child(cam)
	await _frames(3)
	var app := Appearance.defaults()
	if "=" in piece:   # peças misturadas: "top=cavaleiro,feet=dragao" (o resto fica o padrão)
		for kv: String in piece.split(","):
			app[kv.get_slice("=", 0)] = kv.get_slice("=", 1)
	else:
		app["helm"] = piece
		for f: String in ["top", "bottom", "gloves", "feet"]:
			app[f] = piece
	hero.apply_appearance(app)
	hero.animate = false
	await _frames(12)   # shaders e texturas novas compilam antes da 1ª foto
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var views := {
		"frente": Vector3(0, 0, -1), "tres_quartos": Vector3(-0.7071, 0, -0.7071),
		"perfil": Vector3(-1, 0, 0), "costas": Vector3(0, 0, 1),
		"isometrica": Vector3(-0.5, 0.7071, -0.5),
	}
	var center := Vector3(0, 1.0, 0)
	var zoom := 2.2
	if args.size() > 3:   # 3º e 4º argumentos: tamanho do quadro e altura do centro (foto de perto)
		zoom = float(args[2])
		center.y = float(args[3])
	if args.size() > 4 and args[4] == "sem_linhas":
		preload("res://scripts/combat/anime_ink.gd").inner_lines = false
	var shots := [["Idle", 0.0]]
	for clip: String in ["Run", "Attack"]:
		if hero.anim.has_animation(clip):
			shots.append([clip, hero.anim.get_animation(clip).length * 0.4])
	for shot: Array in shots:
		hero.anim.play(shot[0])
		hero.anim.seek(shot[1], true)
		hero.anim.pause()
		for name: String in views:
			if shot[0] != "Idle" and name not in ["frente", "tres_quartos", "isometrica"]:
				continue
			cam.size = zoom
			cam.position = center + (views[name] as Vector3).normalized() * 6.0
			cam.look_at(center)
			sun.global_basis = cam.global_basis * Basis.from_euler(Vector3(deg_to_rad(-50), deg_to_rad(-40), 0))
			await _frames(4)
			_vp.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [str(shot[0]).to_lower(), name]))
			print("SHOT ", shot[0], " ", name)
	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame
