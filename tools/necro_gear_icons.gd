extends SceneTree
## godot --script res://tools/necro_gear_icons.gd
## Renderiza as peças que o jogador veste, usando o mesmo shader e as mesmas malhas.
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Data = preload("res://scripts/game/game_data.gd")


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(384,384)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.environment = Environment.new()
	cam.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_color = Color("#b3c3df")
	vp.add_child(cam)
	for i in 2:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-46,150,0) if i == 0 else Vector3(-22,-30,0)
		light.light_energy = 1.35
		light.light_color = Color("#ffe4bb") if i == 0 else Color("#75ffde")
		vp.add_child(light)
	for id: String in ["ossario","ceifador"]:
		var hero := Hero.new()
		var worn := {}
		for slot: String in Data.ARMOR_FIELDS:
			for item: String in Data.slot_items(slot):
				if Data.RECIPES[item].get("set","") == id:
					worn[slot] = item
		hero.apply_profile({"class":"necromancer","appearance":Data.worn_look({},worn)})
		vp.add_child(hero)
		hero.set_class_gear_enabled(false)
		await process_frame
		hero.set_process(false)
		var meshes := hero.find_children("*","MeshInstance3D",true,false)
		var focus := Vector3(0,1.0,0)
		cam.size = 2.35
		cam.look_at_from_position(focus + Vector3(1,0.55,-4), focus)
		for frame in 4:
			await RenderingServer.frame_post_draw
		if not OS.get_cmdline_user_args().is_empty():
			vp.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(id+".png"))
		if OS.get_cmdline_user_args().has("preview"):
			hero.free()
			continue
		for slot: String in Data.ARMOR_FIELDS:
			var field: String = Data.ARMOR_FIELDS[slot]
			var found := false
			for mesh: MeshInstance3D in meshes:
				mesh.visible = str(mesh.name).begins_with(field+"__") and mesh.mesh != null and not str(mesh.name).ends_with("_pele")
				found = found or mesh.visible
			if not found:
				push_error("Missing mesh " + field)
				quit(1)
				return
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			var rect := img.get_used_rect()
			if rect.size.x < 3 or rect.size.y < 3:
				push_error("Missing icon " + worn[slot])
				quit(1)
				return
			var span := maxi(rect.size.x,rect.size.y)
			var side := ceili(span * 1.12)
			var icon := Image.create_empty(side,side,false,img.get_format())
			icon.blit_rect(img,rect,(Vector2i.ONE*side-rect.size)/2)
			icon.resize(128,128,Image.INTERPOLATE_LANCZOS)
			icon.fix_alpha_edges()
			if icon.save_png("res://assets/ui/icons/%s.png" % worn[slot]) != OK:
				quit(1)
				return
			print(worn[slot], " ",rect)
		hero.free()
	vp.free()
	quit()

