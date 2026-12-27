extends SceneTree
## Fotos de Azhar com a câmera do jogo, sem depender do tamanho da janela.
##   --script res://tests/azhar_shots.gd -- <pasta> nome,x,z,largura[,altura do foco] ...   (x e z locais do deserto)
##   -- <pasta> bake      grava só assets/azhar.scn; a foto do mapa é de tests/bake_satellite_map.gd
const Desert = preload("res://scripts/world/desert_lands.gd")
const Map = preload("res://scripts/world/desert_map.gd")
var view := SubViewport.new()
var camera := Camera3D.new()


func _initialize() -> void:
	run.call_deferred()


func snap(path: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(path)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var bake := args.has("bake")
	root.add_child(view)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("efc080")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f8ecff")
	env.ambient_light_energy = .63
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff1d9")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 420.0 if bake else 90.0
	sun.rotation_degrees = Vector3(-53, -42, 0)
	view.add_child(sun)
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	view.add_child(camera)
	camera.current = true
	WorldTerrain.ensure_grid()
	var desert := Desert.new()
	desert.bake = bake
	view.add_child(desert)
	if bake:
		for i in 6:   # como antes: dá tempo de o cenário terminar de gravar
			await process_frame
		print("ASSADO")
		quit()
		return
	view.size = Vector2i(1280, 800)
	for spec in args.slice(1):
		var f := spec.split(",")
		if f.size() < 4:
			continue
		var at := Map.world(Vector2(float(f[1]), float(f[2])), float(f[4]) if f.size() > 4 else 1.0)
		camera.size = float(f[3])
		camera.look_at_from_position(at + Vector3(10, 17, 16) * 3.0, at, Vector3.UP)
		await snap(args[0].path_join(f[0] + ".png"))
	print("FOTOS OK")
	quit()
