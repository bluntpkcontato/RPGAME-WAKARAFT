extends SceneTree
## <saida.png> set,set,... : frente e costas de cada set, lado a lado
const H = preload("res://scripts/player/created_hero_visual.gd")
const A = preload("res://scripts/player/hero_appearance.gd")
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var sets := a[1].split(",")
	var vp := SubViewport.new()
	vp.size = Vector2i(400 * sets.size(), 1500)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("3a3a3a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.45)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	sun.light_energy = 1.15
	vp.add_child(sun)
	for i in sets.size():
		for back in 2:
			var h: Node3D = H.new()
			h.set("in_world", false)
			vp.add_child(h)
			var app := A.defaults()
			for f in ["helm", "top", "bottom", "gloves", "feet"]:
				if A.CHOICES[f].has(sets[i]): app[f] = sets[i]
			h.call("apply_appearance", app)
			h.call("set_class_gear_enabled", false)
			h.position = Vector3(-(i - (sets.size() - 1) * 0.5) * 1.12, -2.1 * back, 0)
			h.rotation.y = deg_to_rad(180.0 * back)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.2
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, -0.02, -8), Vector3(0, -0.02, 0))
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(a[0])
	quit()
