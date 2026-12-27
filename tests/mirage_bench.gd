extends SceneTree
## Bancada rápida da cidade miragem e do gênio, sem abrir o jogo. -- <pasta>
const City = preload("res://scripts/world/desert_mirage.gd")
const Genie = preload("res://scripts/world/genie.gd")
const Map = preload("res://scripts/world/desert_map.gd")
var cam: Camera3D
var out := ""

func _initialize() -> void:
	run.call_deferred()

func shot(label: String,at: Vector3,look: Vector3) -> void:
	cam.look_at_from_position(at,look)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label+".png"))

func run() -> void:
	out = OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1440,900)
	root.position = Vector2i(-4000,60)
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("bfe0ee")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c0dc")
	env.environment.ambient_light_energy = .75
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-.95,-.6,0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(200,200)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("e2b878")
	ground.material_override = m
	world.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 45.
	world.add_child(cam)
	if OS.get_cmdline_user_args().size()>1:      # só o gênio
		await genie(world,Vector3.ZERO)
		quit()
		return
	var began := Time.get_ticks_msec()
	var city := City.new()
	world.add_child(city)
	await create_timer(.6).timeout
	print("CIDADE ms ",Time.get_ticks_msec()-began)
	var c := city.global_position
	ground.position = c
	var tris := 0
	for n: MeshInstance3D in city.get_node("Town").find_children("*","MeshInstance3D",true,false):
		tris += n.mesh.get_faces().size()/3
	print("TRIANGULOS ",tris)
	city.set_process(false)
	var mat: ShaderMaterial = city.get("_mat")
	city.get_node("Town").visible = true
	city.set("form",1.)
	mat.set_shader_parameter("form",1.)
	await shot("cidade",c+Vector3(-22,20,34),c+Vector3(0,3,-2))
	await shot("rua",c+Vector3(-15,3.2,9),c+Vector3(2,3.5,-8))
	await shot("portao",c+Vector3(-34,7,8),c+Vector3(-10,3.5,0))
	await shot("lampadas",c+Vector3(10,3.0,.6),c+Vector3(10,1.1,-5))
	await shot("jardim",c+Vector3(-5,5,22),c+Vector3(0,1,11))
	for f: float in [.25,.55,.8]:
		mat.set_shader_parameter("form",f)
		await shot("forma_%d"%int(f*100),c+Vector3(-22,20,34),c+Vector3(0,3,-2))
	city.visible = false
	await genie(world,c)
	quit()

func genie(world: Node3D,c: Vector3) -> void:
	var g := Genie.new()
	world.add_child(g)
	g.global_position = c
	for i in 4:
		var token := Genie.token(["ouro","saber","vida","livre"][i])
		world.add_child(token)
		token.global_position = c+Vector3((i-1.5)*1.7,0,-2.75)
	await create_timer(1.6).timeout
	await shot("genio",c+Vector3(1.4,3.0,-8.6),c+Vector3(0,2.2,0))
	await shot("genio_rosto",c+Vector3(.9,3.9,-3.2),c+Vector3(0,3.3,0))
	g.grant("ouro",1,false)
	await create_timer(.9).timeout
	await shot("genio_poder",c+Vector3(-3,3.4,-7.6),c+Vector3(0,2.4,0))
	await shot("genio_costas",c+Vector3(3.6,4.2,6.4),c+Vector3(0,2.3,0))
