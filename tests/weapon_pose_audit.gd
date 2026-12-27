extends SceneTree
## Visual and timing audit of class weapons, independent of save data.
const Hero = preload("res://scripts/player/created_hero_visual.gd")
const Appearance = preload("res://scripts/player/hero_appearance.gd")
var vp: SubViewport
var camera: Camera3D
var out: String
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func _shot(name: String) -> void:
	vp.get_texture().get_image().save_png(out.path_join(name + ".png"))

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	vp = SubViewport.new()
	vp.size = Vector2i(900, 900)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a3a3a0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.45, 0.45, 0.45)
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -35, 0)
	sun.light_energy = 1.2
	vp.add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(camera)
	camera.size = 2.4
	camera.position = Vector3(-3, 2.1, -4)
	camera.look_at(Vector3(0, 0.99, 0))
	var hero := Hero.new()
	hero.in_world = false
	vp.add_child(hero)
	await _frames(5)
	var app := Appearance.defaults()
	app["hair"] = "coque"
	hero.apply_profile({"class": "guardian", "appearance": app})
	await _frames(24)
	_shot("sword_idle")
	var item: Node3D = hero._gear_items["sword"]
	var grip := item.transform * Vector3(0, Hero.SWORD_GRIP_Y, 0)
	print("SWORD grip ", grip.distance_to(Hero.SWORD_GRIP_AT), " m; bone ", item.get_parent().bone_name)
	_check(grip.distance_to(Hero.SWORD_GRIP_AT) < 0.001 and item.get_parent().bone_name == "hand.r", "sword grip")
	hero.ground_speed = 5.0
	await _frames(20)
	_shot("sword_run")
	hero.ground_speed = 0.0
	hero.action("attack", 0, 0.32)
	await _frames(6)
	_shot("sword_attack")
	await _frames(30)
	hero.apply_profile({"class": "ranger", "appearance": app})
	await _frames(25)
	_shot("bow_idle")
	hero.ground_speed = 5.0
	await _frames(25)
	print("RUN ", hero.anim.current_animation)
	_check(hero.anim.current_animation == "BowRun", "bow run")
	_shot("bow_run1")
	await _frames(11)
	_shot("bow_run2")
	for moving: bool in [false, true]:
		hero.ground_speed = 5.0 if moving else 0.0
		await _frames(20)
		for step: int in [0,1,2]:
			hero.action("shoot", step, 0.28)
			var bow: Node = hero._bow
			var count := 0
			var pulled := 0
			var moving_shot := false
			var released := false
			for i in 32 if step == 2 else 20:
				await _frames(1)
				var arrow: Node3D = bow.get("_arrow")
				if hero.anim.current_animation == "split/BowRun@L":
					moving_shot = true
				if count > 0 and not arrow.visible:
					released = true
				if bow.get("pulling"):
					pulled += 1
				if arrow.visible:
					count += 1
					if count == 1:
						_shot("bow_%s_step%d_drawn" % ["moving" if moving else "idle", step])
				if i < 8:
					_shot("bow_%s_step%d_%02d" % ["moving" if moving else "idle", step, i])
			print("SHOT moving=", moving, " step=", step, " pull frames=", pulled, " arrow frames=", count, " locomotion=", hero.anim.current_animation)
			_check(count > 0 and count == pulled and released, "arrow draw and release")
			_check(not moving or moving_shot, "legs run during attack")
			_check(hero.anim.current_animation == ("BowRun" if moving else "Idle"), "return to locomotion")
			await _frames(15)
	print("POSE AUDIT ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
