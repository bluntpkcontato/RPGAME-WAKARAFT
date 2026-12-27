extends SceneTree
## Folha da roupa inicial (tools/alfaiate/iniciais.py). Lê o .glb novo direto do disco, sem reimportar.
##   godot --path . --script res://tests/starter_outfit_sheet.gd -- saida.png "top=camisa,bottom=calca,feet=botas" "top=..."
## env: PERTO=0.2 (altura do close), FOV, GIRA (só vistas paradas em volta), CELULA=330x440
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const VIEWS := [["Idle", 0.2, Vector3(0, 0, -1)], ["Idle", 0.2, Vector3(0.9, 0, -0.6)], ["Idle", 0.2, Vector3(0.3, 0, 1)],
		["Run", 0.15, Vector3(-0.8, 0, -0.6)], ["Run", 0.42, Vector3(0.8, 0, 0.6)], ["Attack1", 0.35, Vector3(-0.3, 0, -1)]]
const TURN := [["Idle", 0.2, Vector3(0, 0, -1)], ["Idle", 0.2, Vector3(0.7, 0, -0.7)], ["Idle", 0.2, Vector3(1, 0, 0)], ["Idle", 0.2, Vector3(0.2, 0, 1)]]


func _initialize() -> void:
	call_deferred("_run")


func _fresh(id: String) -> void:
	var file := ProjectSettings.globalize_path("res://assets/characters/hero/outfits/%s.glb" % id)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if Hero._outfit_scenes.has(id) or not FileAccess.file_exists(file) or doc.append_from_file(file, state) != OK:
		return
	var scene := doc.generate_scene(state)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var bones := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		for k in (mi.skin.get_bind_count() if mi.skin != null and bones != null else 0):
			if str(mi.skin.get_bind_name(k)).is_empty():
				mi.skin.set_bind_name(k, bones.get_bone_name(mi.skin.get_bind_bone(k)))
	for n: Node in scene.find_children("*", "", true, false):
		n.owner = scene
	var packed := PackedScene.new()
	packed.pack(scene)
	Hero._outfit_scenes[id] = packed
	scene.free()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var size := OS.get_environment("CELULA").split("x") if OS.has_environment("CELULA") else PackedStringArray(["330", "440"])
	var cell := Vector2i(int(size[0]), int(size[1]))
	var vp := SubViewport.new()
	vp.size = cell
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8d957f")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.52)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 150, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = float(OS.get_environment("FOV")) if OS.has_environment("FOV") else (7.0 if OS.has_environment("PERTO") else 24.0)
	vp.add_child(cam)
	var views: Array = TURN if OS.has_environment("GIRA") else VIEWS
	var sheet := Image.create(cell.x * views.size(), cell.y * (args.size() - 1), false, Image.FORMAT_RGB8)
	for row in args.size() - 1:
		var app := Appearance.defaults()
		for pair: String in args[row + 1].split(","):
			var v := pair.get_slice("=", 1)
			app[pair.get_slice("=", 0)] = float(v) if v.is_valid_float() else v
		for part: String in Appearance.parts(app):
			_fresh(part)
		var who := Hero.new()
		vp.add_child(who)
		who.apply_appearance(app)
		who.set_process(false)
		for col in views.size():
			var view: Array = views[col]
			who.anim.play(view[0], 0.0)
			who.anim.seek(float(view[1]), true)
			var look := float(OS.get_environment("PERTO")) if OS.has_environment("PERTO") else 0.96
			cam.position = Vector3(0, look, 0) + (view[2] as Vector3).normalized() * 5.0 + Vector3.UP * 1.1
			cam.look_at(Vector3(0, look, 0))
			for i in 6:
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
