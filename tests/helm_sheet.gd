extends SceneTree
## Folha de conferência dos elmos: uma linha por set, busto em 5 vistas (frente, 3/4, lado, costas, câmera do jogo).
##   godot --path . --script res://tests/helm_sheet.gd -- <saida.png> ferro,dragao [feminino]
## CORPO=1 enquadra o corpo inteiro (para comparar a cor do elmo com a da armadura); PERTO=1, só a cabeça.
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const VIEWS := [Vector3(0, 0.05, -1), Vector3(0.75, 0.12, -0.75), Vector3(1, 0.05, 0), Vector3(0.25, 0.1, 1), Vector3(-0.6, 0.85, -0.7)]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var ids := args[1].split(",")
	var body := OS.has_environment("CORPO")
	var cell := Vector2i(300, 460) if body else Vector2i(330, 330)
	var vp := SubViewport.new()
	vp.size = cell
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("6b7560")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.52)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 150, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 24.0 if body else (7.5 if OS.has_environment("PERTO") else 15.0)
	vp.add_child(cam)
	var sheet := Image.create(cell.x * VIEWS.size(), cell.y * ids.size(), false, Image.FORMAT_RGB8)
	for row in ids.size():
		var who: Node3D = Hero.new()
		vp.add_child(who)
		var app := Appearance.defaults()
		if args.size() > 2:
			app["body_type"] = args[2]
		for f: String in ["top", "bottom", "gloves", "helm", "feet"]:
			if Appearance.CHOICES[f].has(ids[row]):
				app[f] = ids[row]
		who.apply_appearance(app)
		who.set_class_gear_enabled(false)
		if who.anim != null:
			who.anim.play("Idle", 0.0)
			who.anim.seek(0.2, true)
			who.anim.speed_scale = 0.0
		who.set_process(false)
		for col in VIEWS.size():
			var at := Vector3(0, 0.96 if body else (1.68 if OS.has_environment("PERTO") else 1.62), 0)
			cam.position = at + (VIEWS[col] as Vector3).normalized() * 5.0
			cam.look_at(at)
			for i in 5:
				await process_frame
			await RenderingServer.frame_post_draw
			var shot := vp.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, cell), Vector2i(col, row) * cell)
		who.queue_free()
		await process_frame
	sheet.save_png(args[0])
	print("PASS folha ", args[0])
	quit(0)
