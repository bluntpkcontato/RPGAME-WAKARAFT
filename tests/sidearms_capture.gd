extends SceneTree
## Garruchas e minibestas nas mãos do Patrulheiro, com os shaders do jogo (precisa de janela):
##   godot --path . --resolution 800x800 --script res://tests/sidearms_capture.gd -- <pasta>
## Para cada arma: parado, correndo, braços mirando e a mesma mira na câmera do jogo.

const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
const GameData = preload("res://scripts/game/game_data.gd")
var _vp: SubViewport


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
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
	env.environment.background_color = Color("8fa07c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.4, 0.4, 0.4)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.rotation_degrees = Vector3(-40, 145, 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	world.add_child(cam)
	for id: String in ["gilded_pistol", "flare_pistol", "bronze_handbow", "briar_handbow"]:
		var hero := CreatedHeroVisual.new()
		hero.in_world = false
		world.add_child(hero)
		await _frames(2)
		hero.apply_profile({"class": "ranger", "appearance": Appearance.defaults()})
		hero._weapon_skin = id
		hero._rig = GameData.WEAPON_RIG[id]
		hero._gear_class = ""
		hero._update_gear()
		await create_timer(0.4).timeout
		_look(cam, Vector3(0.8, 0.45, 1.0), 2.2)
		await _shot(out, id + "_1parado")
		hero.anim.play("Run")
		hero.set_process(false)
		await create_timer(0.35).timeout
		await _shot(out, id + "_2correndo")
		hero.anim.active = false
		var skeleton: Skeleton3D = hero.model.find_children("*", "Skeleton3D", true, false)[0]
		skeleton.reset_bone_poses()
		_aim(skeleton)
		await _frames(4)
		_look(cam, Vector3(0.9, 0.35, 0.75), 2.4)
		await _shot(out, id + "_3mira")
		_look(cam, Vector3(0.7, 1.1, 0.9), 2.4)
		await _shot(out, id + "_4camera")
		hero.queue_free()
		await _frames(2)
	print("FOTOS OK")
	quit()


## Braços esticados para a frente (+Z), polegar para cima.
func _aim(skeleton: Skeleton3D) -> void:
	for right: bool in [true, false]:
		var up := Vector3.DOWN if right else Vector3.UP
		var basis := Basis(up, Vector3.BACK, up.cross(Vector3.BACK))
		for part: String in ["upperarm", "lowerarm", "hand"]:
			var bone := skeleton.find_bone(part + (".r" if right else ".l"))
			var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
			skeleton.set_bone_pose_rotation(bone, (parent.inverse() * basis).get_rotation_quaternion())


func _look(cam: Camera3D, from: Vector3, size: float) -> void:
	cam.size = size
	var center := Vector3(0.0, 1.05, 0.15)
	cam.position = center + from.normalized() * 6.0
	cam.look_at(center)


func _shot(out: String, label: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_png(out.path_join(label + ".png"))


func _frames(count: int) -> void:
	for i in count:
		await process_frame
