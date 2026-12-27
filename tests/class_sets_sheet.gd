extends SceneTree
## Folha dos sets de classe (tools/alfaiate/classes.py). Lê o .glb direto do disco: dá para refazer a
## peça e fotografar na hora, sem reimportar o projeto.
##   godot --path . --script res://tests/class_sets_sheet.gd -- <saida.png> hero alvorada [feminino]
## env: DUPLA=1.45 (corpo inteiro e, na linha de baixo, close nessa altura), PERTO=1.45 (só o close), CABELO=black, SEM_ELMO, CORPO=weight|muscle, SO_ELMO, CIMA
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
var CELL := Vector2i(330, 440) * (2 if OS.has_environment("GRANDE") else 1)   # GRANDE: traço no tamanho do jogo


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var ids := args[2].split(",")
	for id: String in ids:
		for part: String in ["helm", "top", "bottom", "gloves", "feet"]:
			var file := ProjectSettings.globalize_path("res://assets/characters/hero/outfits/%s__%s.glb" % [part, id])
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			if not FileAccess.file_exists(file) or doc.append_from_file(file, state) != OK:
				continue
			var scene := doc.generate_scene(state)
			for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
				var bones := mi.get_node_or_null(mi.skeleton) as Skeleton3D
				for k in (mi.skin.get_bind_count() if mi.skin != null and bones != null else 0):
					if str(mi.skin.get_bind_name(k)).is_empty():      # a importação normal dá nome; aqui é na mão
						mi.skin.set_bind_name(k, bones.get_bone_name(mi.skin.get_bind_bone(k)))
			for n: Node in scene.find_children("*", "", true, false):
				n.owner = scene
			var packed := PackedScene.new()
			packed.pack(scene)
			Hero._outfit_scenes["%s__%s" % [part, id]] = packed
			scene.free()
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
	var sheet := Image.create(CELL.x * views.size(), CELL.y * ids.size() * (2 if OS.has_environment("DUPLA") else 1), false, Image.FORMAT_RGB8)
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
			if OS.has_environment("CABELO"):
				app["hair"] = OS.get_environment("CABELO")
			if OS.has_environment("SO_ELMO"):
				for f: String in ["top", "bottom", "gloves", "feet"]:
					app[f] = Appearance.defaults()[f]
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
			cam.position = Vector3(0, 0.98, 0) + dir * 5.0 + Vector3.UP * (4.5 if OS.has_environment("CIMA") else 1.1)
			cam.look_at(Vector3(0, 0.96, 0))
			if OS.has_environment("PERTO"):      # confere de perto o peito, a gola e as mangas
				cam.fov = 12.0
				cam.look_at(Vector3(0, float(OS.get_environment("PERTO")), 0))
			var rows := 2 if OS.has_environment("DUPLA") else 1
			for take in rows:
				if take == 1:
					cam.fov = 12.0
					cam.look_at(Vector3(0, float(OS.get_environment("DUPLA")), 0))
				elif rows == 2:
					cam.fov = 24.0
				for i in (6 if take == 0 else 1):
					await process_frame
				await RenderingServer.frame_post_draw
				var shot := vp.get_texture().get_image()
				shot.convert(Image.FORMAT_RGB8)
				sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(col, row * rows + take) * CELL)
		who.queue_free()
		await process_frame
	sheet.save_png(args[0])
	print("PASS folha ", args[0])
	quit(0)
