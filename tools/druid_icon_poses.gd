extends SceneTree
## Poses dos bichos do Druida em fundo transparente, para tools/druid_icons.py:
##   godot --path . --script res://tools/druid_icon_poses.gd -- <pasta>
const Form = preload("res://scripts/player/druid_form_visual.gd")
# nome: [forma, clipe, fração, de onde a câmera olha, foco (fração da caixa), zoom (fração da maior medida)]
const POSES := {
	"tiger_head": ["tiger", "idle", 0.1, Vector3(0.55, 0.12, 1), Vector3(0.5, 0.78, 0.86), 0.46],
	"bear_head": ["bear", "idle", 0.1, Vector3(0.6, 0.12, 1), Vector3(0.5, 0.66, 0.86), 0.62],
	"eagle_head": ["eagle", "glide", 0.1, Vector3(1, 0.1, 0.55), Vector3(0.5, 0.62, 0.86), 0.32],
	"dolphin_head": ["dolphin", "idle", 0.1, Vector3(1, 0.18, 0.55), Vector3(0.5, 0.5, 0.74), 0.55],
	"tiger_leap": ["tiger", "pounce", 0.42, Vector3(1, 0.1, 0.35), Vector3(0.5, 0.5, 0.5), 1.05],
	"tiger_run": ["tiger", "run", 0.3, Vector3(1, 0.05, 0.25), Vector3(0.5, 0.5, 0.5), 1.05],
	"tiger_roar": ["tiger", "roar", 0.5, Vector3(0.8, 0.0, 0.8), Vector3(0.5, 0.75, 0.8), 0.6],
	"bear_roar": ["bear", "roar", 0.5, Vector3(0.75, 0.0, 0.8), Vector3(0.5, 0.62, 0.5), 1.7],
	"bear_run": ["bear", "run", 0.3, Vector3(1, 0.05, 0.4), Vector3(0.5, 0.5, 0.5), 1.05],
	"eagle_dive": ["eagle", "dive", 0.3, Vector3(1, 0.1, 0.5), Vector3(0.5, 0.5, 0.5), 0.95],
	"eagle_fly": ["eagle", "hover", 0.1, Vector3(0.35, 0.1, 1), Vector3(0.5, 0.5, 0.5), 1.0],
	"dolphin_leap": ["dolphin", "leap", 0.45, Vector3(1, 0.1, 0.35), Vector3(0.5, 0.5, 0.5), 2.2],
	"dolphin_sing": ["dolphin", "sonar", 0.46, Vector3(1, 0.1, 0.5), Vector3(0.5, 0.5, 0.65), 0.75],
}

func _initialize() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var view := SubViewport.new()
	view.size = Vector2i(768, 768)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.9, 0)
	sun.light_energy = 1.3
	view.add_child(sun)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_CLEAR_COLOR
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color(0.55, 0.8, 0.68)
	air.environment.ambient_light_energy = 0.7
	view.add_child(air)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(camera)
	for pose: String in POSES:
		var p: Array = POSES[pose]
		var model := (load("res://assets/druid/%s.glb" % p[0]) as PackedScene).instantiate() as Node3D
		var mat := ShaderMaterial.new()
		mat.shader = Form.BODY
		mat.set_shader_parameter("paint", load("res://assets/druid/%s_paint.png" % p[0]))
		mat.set_shader_parameter("spirit", Form.TINT[p[0]])
		view.add_child(model)
		var box := AABB()
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = mat
			box = mesh.global_transform * mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(mesh.global_transform * mesh.get_aabb())
		var anim: AnimationPlayer = model.find_children("*", "AnimationPlayer", true, false)[0]
		anim.play(p[1])
		anim.seek(anim.get_animation(p[1]).length * p[2], true)
		anim.pause()
		var focus: Vector3 = box.position + box.size * p[4]
		camera.size = maxf(maxf(box.size.x, box.size.y), box.size.z) * p[5]
		camera.look_at_from_position(focus + p[3].normalized() * 8.0, focus)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png(out.path_join(pose + ".png"))
		model.free()
	quit()
