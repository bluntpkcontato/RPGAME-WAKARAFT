extends SceneTree
## Folha de conferência das roupas: uma linha por set (ou por NPC), várias vistas.
##   godot --path . --script res://tests/wardrobe_sheet.gd -- <saida.png> hero ferro,dragao [feminino]
##   godot --path . --script res://tests/wardrobe_sheet.gd -- <saida.png> npc king,mage
##   godot --path . --script res://tests/wardrobe_sheet.gd -- <saida.png> manequim guard,merchant [feminino]
## Cada vista: [clipe, instante, direção da câmera]
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const Npc = preload("res://scripts/world/tripo_npc_visual.gd")
const VIEWS := [["Idle", 0.2, Vector3(0, 0, -1)], ["Idle", 0.2, Vector3(0.9, 0, -0.5)], ["Idle", 0.2, Vector3(0.3, 0, 1)],
		["Run", 0.15, Vector3(-0.8, 0, -0.6)], ["Run", 0.42, Vector3(0.8, 0, 0.6)], ["Attack1", 0.35, Vector3(-0.3, 0, -1)]]
const NPC_VIEWS := [["Idle", 0.2, Vector3(0, 0, -1)], ["Idle", 0.2, Vector3(0.9, 0, -0.5)], ["Idle", 0.2, Vector3(0.3, 0, 1)],
		["Walk", 0.2, Vector3(-0.8, 0, -0.6)], ["Walk", 0.7, Vector3(0.8, 0, 0.6)], ["Talk", 0.8, Vector3(-0.3, 0, -1)]]
const Uniform = preload("res://scripts/player/npc_uniform.gd")
const TINTS := {"guard": Color("#1d6a70"), "knight": Color("#134a4f"), "captain": Color("#9c2b2b"), "royal": Color("#9c2b2b"), "king": Color("#9c2b2b"),
		"smith": Color("#3f6b4a"), "merchant": Color("#3f6b4a"), "mage": Color("#2f6f8c"), "sailor": Color("#c2542f"), "fisher": Color("#c99a32")}
const MANNEQUIN_VIEWS := [["Idle", 0.2, Vector3(0, 0, -1)], ["Idle", 0.2, Vector3(0.9, 0, -0.5)], ["Idle", 0.2, Vector3(0.3, 0, 1)],
		["Walk", 0.2, Vector3(-0.8, 0, -0.6)], ["Walk", 0.7, Vector3(0.8, 0, 0.6)], ["Run", 0.15, Vector3(-0.8, 0, -0.6)]]
const CELL := Vector2i(330, 440)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var ids := args[2].split(",")
	var is_npc := args[1] == "npc"
	var mannequin := args[1] == "manequim"
	var vp := SubViewport.new()
	vp.size = CELL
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
	cam.fov = 24.0
	vp.add_child(cam)
	var views: Array = NPC_VIEWS if is_npc else (MANNEQUIN_VIEWS if mannequin else VIEWS)
	var sheet := Image.create(CELL.x * views.size(), CELL.y * ids.size(), false, Image.FORMAT_RGB8)
	for row in ids.size():
		var who: Node3D = Npc.new() if is_npc else Hero.new()
		if is_npc:
			who.model_id = ids[row]
		vp.add_child(who)
		var anim: AnimationPlayer
		if is_npc:
			anim = who._anim
		else:
			var app := Appearance.defaults()
			if args.size() > 3:
				app["body_type"] = args[3]
				app["hair"] = "medio"
			for f: String in ["top", "bottom", "gloves", "helm", "feet"]:
				if Appearance.CHOICES[f].has(ids[row]):
					app[f] = ids[row]
			if OS.has_environment("SEM_ELMO"):
				app["helm"] = "nenhum"
			if mannequin:
				app.merge({"top_color": "ardosia", "bottom_color": "carvao", "skin": "morena"}, true)
			for field: String in ["weight", "muscle"]:      # CORPO=weight ou muscle: confere o corpo extremo
				if OS.get_environment("CORPO") == field:
					app[field] = 1.0
			who.apply_appearance(app)
			if mannequin:
				who.set_class_gear_enabled(false)
				Uniform.dress(who, ids[row], TINTS[ids[row]])
			anim = who.anim
		who.set_process(false)
		for col in views.size():
			var view: Array = views[col]
			if anim != null and anim.has_animation(view[0]):
				anim.play(view[0], 0.0)
				# corre um trecho de verdade, para o pano ter tempo de reagir
				anim.seek(maxf(0.0, float(view[1])), true)
			var dir := (view[2] as Vector3).normalized()
			cam.position = Vector3(0, 0.98, 0) + dir * 5.0 + Vector3.UP * 1.1
			cam.look_at(Vector3(0, 0.96, 0))
			if OS.has_environment("PERTO"):      # confere de perto o peito, a gola e as mangas
				cam.fov = 12.0
				cam.look_at(Vector3(0, float(OS.get_environment("PERTO")), 0))
			anim.speed_scale = 1.0 if anim != null else 1.0
			for i in (24 if mannequin else 6):
				await process_frame
			await RenderingServer.frame_post_draw
			var shot := vp.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(col, row) * CELL)
		who.queue_free()
		await process_frame
	sheet.save_png(args[0])
	print("PASS folha ", args[0])
	quit(0)
