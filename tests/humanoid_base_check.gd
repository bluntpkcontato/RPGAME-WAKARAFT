extends SceneTree
## Confere a base humanoide no Godot: importação do GLB, esqueleto, blend shapes,
## animações e o visual com cel shading + contorno na câmera isométrica do jogo.
## Rode com janela (precisa renderizar):
##   Godot_v4.7.2-stable_win64.exe --path . --script res://tests/humanoid_base_check.gd

const GLB := "res://assets/characters/base/SK_Humanoid_Base.glb"
const OUT := "res://docs/art/humanoid_base/godot_"

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("OK   " if ok else "FALHA ") + msg)
	if not ok:
		_fails += 1


func _find(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for c in node.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null


func _init() -> void:
	var packed := load(GLB) as PackedScene
	_check(packed != null, "GLB carregou")
	if packed == null:
		quit(1)
		return
	var hero := packed.instantiate()
	var skel := _find(hero, "Skeleton3D") as Skeleton3D
	var mesh := _find(hero, "MeshInstance3D") as MeshInstance3D
	var anim := _find(hero, "AnimationPlayer") as AnimationPlayer
	_check(skel != null and skel.get_bone_count() >= 50, "esqueleto com %d ossos" % (skel.get_bone_count() if skel else 0))
	for b in ["hips", "head", "hand.r", "handslot.r", "index.03.l", "toes.l"]:
		_check(skel != null and skel.find_bone(b) >= 0, "osso " + b)
	_check(mesh != null and mesh.mesh.get_blend_shape_count() >= 20, "blend shapes: %d" % (mesh.mesh.get_blend_shape_count() if mesh else 0))
	for a in ["Idle", "Walk", "Run", "Attack", "Dodge", "Hit", "Crouch", "Jump"]:
		_check(anim != null and anim.has_animation(a), "animação " + a)

	# materiais: pele com cel shading + contorno; olhos e boca sem luz
	var toon := ShaderMaterial.new()
	toon.shader = load("res://shaders/toon_character.gdshader")
	var outline := ShaderMaterial.new()
	outline.shader = load("res://shaders/toon_outline.gdshader")
	toon.next_pass = outline
	for i in mesh.mesh.get_surface_count():
		var src := mesh.mesh.surface_get_material(i)
		if src and src.resource_name == "Mat_Skin":
			mesh.set_surface_override_material(i, toon)
		elif src is BaseMaterial3D:
			var flat := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
			flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh.set_surface_override_material(i, flat)

	var world := Node3D.new()
	root.add_child(world)
	world.add_child(hero)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8fa08c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.25, 0.25, 0.25)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.2
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30.0
	world.add_child(cam)
	await process_frame

	for dist: float in [6.0, 29.0]:
		var pitch := deg_to_rad(45.0)
		var hd := dist * cos(pitch)
		cam.position = Vector3(0, 0.9, 0) + Vector3(hd * 0.7071, dist * sin(pitch), hd * 0.7071)
		cam.look_at(Vector3(0, 0.9, 0))
		for pose: String in ["Pose_APose", "Walk", "Attack"]:
			anim.play(pose)
			anim.seek(0.35 if pose != "Pose_APose" else 0.0, true)
			for _i in 4:
				await process_frame
			var img := root.get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("%s%s_d%d.png" % [OUT, pose.to_lower(), int(dist)]))
	print("RESULTADO: %d falha(s)" % _fails)
	quit(1 if _fails > 0 else 0)
