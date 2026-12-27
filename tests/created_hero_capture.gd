extends SceneTree
## Ficha do herói criado (created_hero_visual.gd) no Godot, com os shaders do jogo.
## Gera, todas na MESMA escala ortográfica (1 px = mesmo tamanho em metros), com a
## luz presa à câmera (cada vista recebe a mesma iluminação) e o pé no mesmo chão:
##   ficha_frente / ficha_perfil / ficha_tres_quartos / ficha_costas / ficha_isometrica
## e mais: rosto_* (cabeça de perto, mesmas regras), jogo_silhueta (herói atrás de um
## tronco, câmera do jogo) para conferir a silhueta e a luz de leitura.
## A montagem com régua de altura (ficha_personagem.png) é feita por
## tools/compose_hero_sheet.py.
## Precisa de janela:
##   godot --path . --resolution 700x1000 --script res://tests/created_hero_capture.gd -- <pasta>

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")

## Altura de quadro da ficha, em metros (com 1000 px de janela: 1 px = 2,2 mm).
const SHEET_SIZE := 2.2

var _fails := 0
var _vp: SubViewport


func _check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	# Área de desenho própria (não depende do tamanho da janela, que o sistema pode
	# reduzir), com antisserrilhamento: traço limpo e contínuo na ficha.
	var vp := SubViewport.new()
	vp.size = Vector2i(1000, 1400)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	_vp = vp
	var world := Node3D.new()
	vp.add_child(world)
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
	hero.in_world = false          # ficha: modelo puro, sem luz própria nem silhueta
	world.add_child(hero)
	var cam := Camera3D.new()
	world.add_child(cam)
	await _frames(3)
	_check(hero.model != null, "modelo SK_Hero_Modular.glb carregado")
	_check(hero.anim != null and hero.anim.has_animation("Walk"), "animações da base presentes")
	# "-- <pasta> nu": corpo base sem roupa, cabelo nem barba (estudo de anatomia)
	var nude := args.size() > 1 and args[1] == "nu"
	var app := Appearance.defaults()
	if nude:
		for k: String in ["top", "bottom"]:
			app[k] = "nenhuma"
		app["feet"] = "descalco"
		app["hair"] = "careca"
		app["beard"] = "nenhuma"
	hero.apply_appearance(app)
	if not nude:
		for p: String in ["hair__undercut_topete", "eye__padrao"]:
			_check(hero._parts.has(p) and hero._parts[p].visible, "peça %s visível" % p)
	# ficha em pose neutra (A), sem o balanço do Idle: as 4 vistas ficam firmes e
	# alinhadas na mesma altura (as proporções de estilo já estão gravadas na malha)
	hero.animate = false
	var pose := "Pose_APose" if hero.anim.has_animation("Pose_APose") else "Idle"
	hero.anim.play(pose)
	hero.anim.seek(0.0, true)

	# No jogo o modelo olha para -Z. Câmera ortográfica: nenhuma vista "encolhe" a outra.
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var views := {
		"frente": Vector3(0, 0, -1), "tres_quartos": Vector3(-0.7071, 0, -0.7071),
		"perfil": Vector3(-1, 0, 0), "costas": Vector3(0, 0, 1),
		# a câmera do jogo: 45° de inclinação, na diagonal
		"isometrica": Vector3(-0.5, 0.7071, -0.5),
	}
	var center := Vector3(0, SHEET_SIZE * 0.5 - 0.12, 0)
	for name: String in views:
		cam.size = SHEET_SIZE
		cam.position = center + (views[name] as Vector3).normalized() * 6.0
		cam.look_at(center)
		_light_from_camera(sun, cam)
		await _frames(4)
		_vp.get_texture().get_image().save_png(out.path_join("ficha_%s.png" % name))
	if nude:  # tronco de perto (peito, abdômen, costas)
		var torso := Vector3(0, 1.12, 0)
		for name: String in ["frente", "tres_quartos", "perfil", "costas"]:
			cam.size = 1.05
			cam.position = torso + (views[name] as Vector3).normalized() * 4.0
			cam.look_at(torso)
			_light_from_camera(sun, cam)
			await _frames(4)
			_vp.get_texture().get_image().save_png(out.path_join("tronco_%s.png" % name))
	# rosto de perto: mesmas direções, mesma regra de luz
	var head := Vector3(0, 1.66, 0)
	for name: String in ["frente", "tres_quartos", "perfil", "costas"]:
		cam.size = 0.42
		cam.position = head + (views[name] as Vector3).normalized() * 3.0
		cam.look_at(head)
		_light_from_camera(sun, cam)
		await _frames(4)
		_vp.get_texture().get_image().save_png(out.path_join("rosto_%s.png" % name))

	# Leitura no jogo: herói com in_world, câmera do jogo, atrás de um tronco.
	hero.queue_free()
	var player := CreatedHeroVisual.new()
	world.add_child(player)
	await _frames(2)
	player.apply_appearance(Appearance.defaults())
	player.set_party_color(Color(0.3, 0.6, 1.0))
	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.3
	cyl.bottom_radius = 0.36
	cyl.height = 3.0
	trunk.mesh = cyl
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("3b2c22")
	trunk.material_override = bark
	world.add_child(trunk)
	env.environment.background_color = Color("24361f")
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 30.0
	cam.size = 1.0
	var target := Vector3(0, 0.9, 0)
	var dist := 12.0
	var hd := dist * cos(deg_to_rad(45.0))
	cam.position = target + Vector3(hd * 0.7071, dist * sin(deg_to_rad(45.0)), hd * 0.7071)
	cam.look_at(target)
	sun.rotation_degrees = Vector3(-50, -35, 0)
	# tronco entre a câmera e o herói, cobrindo metade dele
	var to_cam := Vector3(cam.position.x, 0, cam.position.z).normalized()
	trunk.position = Vector3(0, 1.5, 0) + to_cam * 1.4 + to_cam.cross(Vector3.UP) * 0.3
	await _frames(8)
	_vp.get_texture().get_image().save_png(out.path_join("jogo_silhueta.png"))
	print("RESULTADO: %d falha(s)" % _fails)
	quit(1 if _fails > 0 else 0)


## Luz-chave fixa em relação à câmera: do alto e da esquerda (como a referência de anatomia).
func _light_from_camera(sun: DirectionalLight3D, cam: Camera3D) -> void:
	sun.global_basis = cam.global_basis * Basis.from_euler(Vector3(deg_to_rad(-50), deg_to_rad(-40), 0))


func _frames(n: int) -> void:
	for _i in n:
		await process_frame
