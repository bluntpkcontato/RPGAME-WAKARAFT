extends SceneTree
## O raio-x só pode aparecer com algo na frente do herói, nunca sobre ele mesmo. Pinta o raio-x
## de magenta e conta os pixels: correndo em campo aberto e parado atrás de um muro.
##   APPDATA=<pasta de teste> godot --path . --resolution 1280x720 --script res://tests/hero_xray_audit.gd -- <pasta> <classe> <porta> [novo|antigo] [conjunto de armadura]
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var old := args.size() > 3 and args[3] == "antigo"
	DirAccess.make_dir_recursive_absolute(args[0])
	change_scene_to_file("res://scenes/world/main.tscn")
	await scene_changed
	var director: Node = current_scene.get_node("GameDirector")
	director.set("autosave", false)
	director.set("save_path", OS.get_environment("TEMP").path_join("ecos-xray-%d.save" % OS.get_process_id()))
	var hud: Variant = current_scene.get_node("Interface/MultiplayerHud")
	hud.character_creator.set_profile({"class": args[1], "race": "human"})
	hud.name_input.text = "Raio"
	hud.port_input.text = args[2]
	hud.start_host()
	for i in 90:
		await physics_frame
	var player: CharacterBody3D = current_scene.get_node("Players/1")
	player.global_position += Vector3(0, 0.5, 6)
	var hero: Node = player.avatar._created
	if args.size() > 4:
		var app: Dictionary = hero.appearance.duplicate()
		for slot: String in ["helm", "top", "bottom", "gloves", "feet"]:
			app[slot] = args[4]
		hero.apply_appearance(app)
	var mat: ShaderMaterial = hero._xray_pass()
	if old:
		var shader := Shader.new()
		shader.code = mat.shader.code.replace("stencil_mode read, compare_not_equal, 1;", "")
		mat.shader = shader
	for i in 60:
		await physics_frame
	var sheet := Image.create(300 * 6, 300 * 3, false, Image.FORMAT_RGB8)
	var worst := 0
	var hidden := 0
	var wall: MeshInstance3D = null
	for n in 18:
		if n == 0:
			Input.action_press("move_right")
		if n == 5:
			Input.action_release("move_right")
			Input.action_press("move_left")
		if n == 8:          # vai e volta curto: longe do telhado e do toldo
			Input.action_release("move_left")
			Input.action_press("move_right")
		if n == 11:
			Input.action_release("move_right")
			Input.action_press("move_left")
		if n == 13:
			Input.action_press("attack")
		if n == 15:
			Input.action_release("attack")
			Input.action_release("move_left")
			await create_timer(0.8).timeout
			wall = MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(1.6, 1.6, 0.2)
			wall.mesh = box
			current_scene.add_child(wall)
			var cam := root.get_camera_3d()
			var chest := player.global_position + Vector3.UP * 0.9
			wall.look_at_from_position(chest + (cam.global_position - chest).normalized() * 1.6, cam.global_position)
		await create_timer(0.55 if n == 0 else 0.13).timeout
		mat.set_shader_parameter("xray_color", Color(1, 0, 1, 2.2))
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var at := root.get_camera_3d().unproject_position(player.global_position + Vector3.UP * 0.9)
		var crop := img.get_region(Rect2i(Vector2i(at) - Vector2i(75, 75), Vector2i(150, 150)))
		var count := 0
		for y in 150:
			for x in 150:
				var c := crop.get_pixel(x, y)
				if c.r > 0.55 and c.b > 0.55 and c.g < minf(c.r, c.b) * 0.65:
					count += 1
		if wall == null:
			worst = maxi(worst, count)
		else:
			hidden = maxi(hidden, count)
		crop.resize(300, 300, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(crop, Rect2i(0, 0, 300, 300), Vector2i(300 * (n % 6), 300 * int(n / 6)))
		print("%d %s: %d px" % [n, "muro" if wall else "aberto", count])
	Input.action_release("move_left")
	sheet.save_png(args[0].path_join("xray_%s%s.png" % ["_".join(args.slice(1)), ""]))
	print("%s sobre si %d px, atrás do muro %d px" % ["PASS" if worst <= 12 and hidden > 300 else "FAIL", worst, hidden])
	quit()
