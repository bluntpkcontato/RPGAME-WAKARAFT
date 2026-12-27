extends SceneTree
## Desenha os ícones das peças de armadura a partir dos modelos do jogo.
## Precisa de janela:  godot --path . --script res://tests/item_icon_render.gd [-- <pasta> [peça,peça]]
## Com <pasta>, desenha todas (ou só as listadas) nela, mesmo as que já têm ícone.

const Data = preload("res://scripts/game/game_data.gd")
const Look = preload("res://scripts/player/hero_appearance.gd")
const CreatedHero = preload("res://scripts/player/created_hero_visual.gd")


## De onde a câmera olha cada peça.
const ANGLE := {"helm": Vector3(-1.5, 0.35, -3.0), "armor": Vector3(-1.0, 0.45, -3.0), "bottom": Vector3(-1.1, 0.3, -3.0),
	"gloves": Vector3(-0.5, 0.5, -3.0), "feet": Vector3(-1.9, 1.3, -3.0)}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var folder := args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://assets/ui/icons")
	var only := args[1].split(",") if args.size() > 1 else PackedStringArray()
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.size = Vector2i(768, 768)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.78, 0.78)
	view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 140, 0)
	view.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(camera)
	var hero: Node3D = CreatedHero.new()
	hero.set("in_world", false)
	view.add_child(hero)
	for i in 4:
		await process_frame
	hero.process_mode = Node.PROCESS_MODE_DISABLED
	for item: String in Data.RECIPES:
		var recipe: Dictionary = Data.RECIPES[item]
		var slot := str(recipe.get("slot", ""))
		if not recipe.has("look") or (not only.is_empty() and item not in only)\
				or (args.is_empty() and ResourceLoader.exists("res://assets/ui/icons/%s.png" % item)):
			continue
		var field: String = Data.ARMOR_FIELDS[slot]
		if not Look.CHOICES[field].has(recipe["look"]):
			continue   # peça ainda sem modelo (capuz de couro)
		var app := Look.defaults()
		app[field] = recipe["look"]
		hero.call("apply_appearance", app)
		var wanted: String = Look.CHOICES[field][recipe["look"]]["part"]
		var box := AABB()
		var found := false
		for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
			mi.visible = str(mi.name).begins_with(wanted) and not str(mi.name).ends_with("_pele")
			if mi.visible:
				var part := mi.global_transform * mi.get_aabb()
				box = part if not found else box.merge(part)
				found = true
		if not found:
			push_error("sem malha para %s (%s)" % [item, wanted])
			continue
		var center := box.get_center()
		var size := maxf(box.size.y, box.size.x) * 1.3
		camera.size = size
		camera.look_at_from_position(center + ANGLE[slot], center)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		image.save_png(folder.path_join(item + ".png"))
		print("icone ", item)
	quit()
