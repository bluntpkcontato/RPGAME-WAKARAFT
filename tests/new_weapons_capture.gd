extends SceneTree
## Fotos das armas novas na mão do herói, com os shaders do jogo (precisa de janela):
##   godot --path . --resolution 800x800 --script res://tests/new_weapons_capture.gd -- <pasta>
## Para cada arma: <pasta>/<arma>_parado.png e <arma>_golpe.png (meio da animação de ataque).

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const GameData = preload("res://scripts/game/game_data.gd")

const BY_CLASS := {
	"guardian": ["bone_cleaver", "ember_blade", "frost_blade", "venom_blade", "sun_blade", "void_blade", "garrison_blade", "tide_blade", "jade_blade", "phoenix_blade", "onyx_blade", "eclipse_blade"],
	"arcanist": ["", "crook_staff", "horn_staff", "ring_staff", "vigil_staff", "tide_staff", "jade_staff", "phoenix_staff", "onyx_staff", "eclipse_staff"],
	"ranger": ["thorn_bow", "amber_bow", "glacial_bow", "sentry_bow", "tide_bow", "jade_bow", "phoenix_bow", "onyx_bow", "eclipse_bow"],
	"druid": ["", "fang_claws", "venom_claws", "frost_claws", "dragon_claws"],
}
const ACTION := {"guardian": "attack", "arcanist": "cast", "ranger": "shoot", "druid": "cast"}
var _vp: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var only: String = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(out)
	_vp = SubViewport.new()
	_vp.size = Vector2i(700, 700)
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
	env.environment.ambient_light_color = Color(0.4, 0.4, 0.4)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-40, -35, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	world.add_child(cam)
	for class_id: String in BY_CLASS:
		var hero := CreatedHeroVisual.new()
		hero.in_world = false
		world.add_child(hero)
		await _frames(2)
		var app := Appearance.defaults()
		hero.apply_profile({"class": class_id, "appearance": app})
		for id: String in BY_CLASS[class_id]:
			var shown := id if not id.is_empty() else "classico_" + class_id
			if not only.is_empty() and only != shown and only != class_id:
				continue
			hero.set_weapon_skin(id)
			await _frames(6)
			var wide := class_id != "guardian"
			cam.size = 2.5 if wide else 2.0
			var center := Vector3(0.0, 1.0 if wide else 1.05, 0.0)
			cam.position = center + Vector3(-1.0, 0.45, -1.0).normalized() * 6.0
			cam.look_at(center)
			await _frames(6)
			_vp.get_texture().get_image().save_png(out.path_join("%s_parado.png" % shown))
			hero.action(ACTION[class_id], 0, 0.5)
			await create_timer(0.16).timeout
			await _frames(2)
			_vp.get_texture().get_image().save_png(out.path_join("%s_golpe.png" % shown))
			await create_timer(0.7).timeout
		hero.queue_free()
		await _frames(2)
	print("FOTOS ", out)
	quit()


func _frames(count: int) -> void:
	for i in count:
		await process_frame
