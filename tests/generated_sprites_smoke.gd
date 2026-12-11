extends SceneTree

const Visual = preload("res://scripts/player/sprite_hero_visual.gd")
var failures := 0
var camera: Camera3D
var world: Node3D

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func pitch(degrees: float) -> void:
	# 20 m away like the game camera: the elevated switch follows the line of
	# sight to the hero's chest, which a very close camera would flatten.
	camera.position = Vector3(0, sin(deg_to_rad(degrees)), cos(deg_to_rad(degrees))) * 20.0
	camera.look_at(Vector3.ZERO)

func face(visual: Node3D, direction: int) -> void:
	var angle := direction * TAU / 8.0
	var toward := camera.global_basis.z
	toward.y = 0
	var facing := -camera.global_basis.x * sin(angle) + toward.normalized() * cos(angle)
	visual.rotation.y = atan2(-facing.x, -facing.z)

func run() -> void:
	world = Node3D.new()
	root.add_child(world)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	for hero: String in ["haldor", "runa", "sigrid", "druid"]:
		var v := Visual.new()
		v.hero = hero
		world.add_child(v)
		v.set_process(false)
		pitch(20)
		face(v, 5)
		v.ratio = 1.0
		v._process(0.05)
		check(v._sprite.texture.resource_path.ends_with("generated/normal_run.png"), hero + " NE run uses generated clip")
		var first: int = v._sprite.frame
		v._process(0.2)
		check(v._sprite.frame != first, hero + " run advances")
		for direction: int in [5, 6, 7]:
			face(v, direction)
			v.action("attack", 0, 1.0)
			v._process(0.1)
			first = v._sprite.frame
			check(v._sprite.texture.resource_path.ends_with("generated/normal_attack.png"), hero + " attack angle " + str(direction))
			v._process(0.65)
			check(v._sprite.frame != first and v._sprite.frame % 8 == direction, hero + " attack advances without changing facing")
		face(v, 0)
		v._set_pose("attack")
		check(v._active_generated.is_empty(), hero + " missing generated direction keeps original attack")
		v.ratio = 0
		v._action_left = 0
		pitch(48)
		v._process(0.01)
		check(v.elevated_view and v._sprite.texture.resource_path.ends_with("generated/topdown_idle.png"), hero + " overhead camera selects elevated art")
		face(v, 5)
		v.ratio = 1.0
		v._process(0.02)
		check(v._sprite.texture.resource_path.ends_with("generated/normal_run.png"), hero + " overhead movement never freezes in idle art")
		v.ratio = 0.0
		for direction in 8:
			face(v, direction)
			v._process(0.01)
			var image: Image = v._sprite.texture.get_image()
			var cell := Vector2i(v._generated_cell)
			var tile := image.get_region(Rect2i(direction * cell.x, 0, cell.x, cell.y))
			check(v._sprite.frame % 8 == direction and tile.get_used_rect().has_area(), hero + " elevated direction " + str(direction) + " is nonempty")
		pitch(37)
		v._update_camera_view()
		check(v.elevated_view, hero + " hysteresis keeps elevated at 37 degrees")
		pitch(30)
		v._process(0.01)
		check(not v.elevated_view and not v._sprite.texture.resource_path.ends_with("generated/topdown_idle.png"), hero + " low camera restores normal art")
		pitch(37)
		v._update_camera_view()
		check(not v.elevated_view, hero + " hysteresis keeps normal at 37 degrees")
		v.queue_free()
		await process_frame
	var spirit := Visual.new()
	spirit.hero = "wolf"
	world.add_child(spirit)
	spirit.set_process(false)
	spirit.ratio = 0.5
	spirit._process(0.05)
	check(spirit._sprite.texture != null and spirit._generated.is_empty(), "spirit visual keeps existing atlas")
	spirit.queue_free()
	await process_frame
	if OS.get_cmdline_user_args().has("--capture"):
		await capture_roster()
	world.queue_free()
	await process_frame
	print("GENERATED SPRITES ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func capture_roster() -> void:
	root.size = Vector2i(1280, 720)
	camera.fov = 40.0
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("374c3e")
	environment.environment = settings
	world.add_child(environment)
	var roster: Array = []
	var heroes := ["haldor", "runa", "sigrid", "druid"]
	for i in heroes.size():
		var v := Visual.new()
		v.hero = heroes[i]
		world.add_child(v)
		v.position.x = (i - 1.5) * 2.0
		v.set_process(false)
		roster.append(v)
	var folder := "res://docs/art/generated-integration/"
	DirAccess.make_dir_recursive_absolute(folder)
	for mode: String in ["topdown", "shoulder", "attack"]:
		var degrees := 48.0 if mode == "topdown" else 20.0
		camera.position = Vector3(0, sin(deg_to_rad(degrees)), cos(deg_to_rad(degrees))) * 10.0 + Vector3(0, 0.8, 0)
		camera.look_at(Vector3(0, 0.8, 0))
		for v: Node3D in roster:
			face(v, 4 if mode != "attack" else 5)
			if mode == "attack":
				v.action("attack", 0, 1.0)
			v._process(0.45 if mode == "attack" else 0.01)
		await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var err := shot.save_png(folder + "roster_" + mode + ".png")
		check(err == OK, "render capture " + mode)
