extends SceneTree
## Regression for the two user screenshots: close-up detail, no anisotropic
## stretching, grounded pivots and valid cells across the entire class roster.
const Visual = preload("res://scripts/player/sprite_hero_visual.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func run() -> void:
	root.size = Vector2i(1280, 720)
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	for hero: String in ["runa", "haldor", "sigrid", "druid"]:
		var v := Visual.new()
		v.hero = hero
		world.add_child(v)
		v.set_process(false)
		check(v._painted and v._cell.x == 396, hero + " loads original-resolution painted family")
		check(is_equal_approx(v._shadow_base, 1.0), hero + " shadow footprint independent of texture resolution")
		check(v._sprite.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, hero + " stable near/far filtering")
		var valid := true
		var cells := 0
		for pose: String in v._textures:
			var texture: Texture2D = v._textures[pose]
			var image := texture.get_image()
			valid = valid and image.has_mipmaps()
			for row in int(v._rows.get(pose, 1)):
				for d in 8:
					var box := image.get_region(Rect2i(d * int(v._cell.x), row * int(v._cell.y), int(v._cell.x), int(v._cell.y))).get_used_rect()
					valid = valid and box.has_area() and box.position.x > 0 and box.end.x < int(v._cell.x)
					cells += 1
		check(valid, "%s %d base frames: alpha, cell padding, mipmaps" % [hero, cells])
		var undistorted := true
		var grounded := true
		var max_foot_error := 0.0
		for degrees: float in [10.0, 30.0, 39.0, 45.0, 60.0, 70.0]:
			camera.position = Vector3(0, sin(deg_to_rad(degrees)), cos(deg_to_rad(degrees))) * 8.0 + Vector3(0, 0.9, 0)
			camera.look_at(Vector3(0, 0.9, 0))
			for d in 8:
				v.rotation.y = d * TAU / 8.0
				for speed: float in [0.0, 0.4, 1.0]:
					v.ratio = speed
					v._process(0.15)
					var basis: Basis = v._sprite.global_basis
					undistorted = undistorted and absf(basis.x.length() - basis.y.length()) < 0.001
					var feet: Vector2 = camera.unproject_position(v._sprite.global_position)
					var error := feet.distance_to(camera.unproject_position(v.global_position))
					max_foot_error = maxf(max_foot_error, error)
					grounded = grounded and error < 1.0
		check(undistorted, hero + " no stretching at 6 camera angles / 8 directions / 3 speeds")
		check(grounded, hero + " feet stay within one screen pixel of ground pivot: " + str(max_foot_error))
		v.set_armor_tier(2)
		v._process(0.01)
		check(v._armor_mat.get_shader_parameter("art_texel_scale") >= 3.0, hero + " armor outline respects source density")
		v.queue_free()
		await process_frame
	world.queue_free()
	await process_frame
	print("PAINTED SPRITES ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
