extends SceneTree
## Every hero keeps one stature on screen whatever sheet, direction or camera:
## standing, walking, running and the elevated idle art all end at about the
## same head height, and the men (Haldor, Bjorn) stand taller than the women.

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
	camera.position = Vector3(0, sin(deg_to_rad(degrees)), cos(deg_to_rad(degrees))) * 20.0
	camera.look_at(Vector3.ZERO)


func face(visual: Node3D, direction: int) -> void:
	var angle := direction * TAU / 8.0
	var toward := camera.global_basis.z
	toward.y = 0
	var facing := -camera.global_basis.x * sin(angle) + toward.normalized() * cos(angle)
	visual.rotation.y = atan2(-facing.x, -facing.z)


## Screen height (px) of the drawn figure in the frame shown now: feet and top
## of the head projected through the sprite's real transform and the camera.
func shown_height(v: Node3D, direction: int) -> float:
	var sprite: Sprite3D = v._sprite
	var top := sprite.global_transform * Vector3(0, v._pose_profile[direction] * sprite.pixel_size, 0)
	return camera.unproject_position(sprite.global_transform.origin).distance_to(camera.unproject_position(top))


func run() -> void:
	world = Node3D.new()
	root.add_child(world)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	var standing := {}
	for hero: String in ["haldor", "druid", "runa", "sigrid"]:
		var v := Visual.new()
		v.hero = hero
		world.add_child(v)
		v.set_process(false)
		var stature: float = Visual.HERO_STATURE[hero]
		var worst := 0.0
		var lines := PackedStringArray()
		for cam_pitch: float in [12.0, 48.0]:
			pitch(cam_pitch)
			for direction in 8:
				face(v, direction)
				# Standing (elevated art at 48°), walking and running must reach
				# the same head height on screen, apart from a runner's lean.
				var seen: Array[float] = []
				var names := PackedStringArray()
				for speed: float in [0.0, 0.5, 1.0]:
					v.ratio = speed
					v._action_left = 0.0
					v._process(0.11)
					var pose: String = v._pose_name
					var stance: float = 1.0 if v._using_elevated_art else float(Visual.POSE_STANCE.get(pose, 1.0))
					seen.append(shown_height(v, direction) / stance)
					names.append(("elevated " if v._using_elevated_art else "") + pose)
				var spread: float = seen.max() / maxf(seen.min(), 0.001) - 1.0
				worst = maxf(worst, spread)
				if spread > 0.06:
					lines.append("%s pitch %d dir %d %s -> %s px" % [hero, cam_pitch, direction, names, seen])
		for line in lines.slice(0, 6):
			print("   ", line)
		check(worst <= 0.06, "%s keeps one size on screen standing/walking/running, both cameras (worst %.0f%%)" % [hero, worst * 100.0])
		# Slow walk under the elevated camera alternates walk/idle keys: it must
		# never flick to the standing-still elevated drawing between steps.
		pitch(48)
		face(v, 2)
		v.ratio = 0.3
		var flicker := false
		for i in 40:
			v._process(0.05)
			flicker = flicker or v._using_elevated_art
		v.ratio = 0.0
		v._process(0.05)
		check(not flicker and v._using_elevated_art, hero + " elevated art only while standing still")
		pitch(12)
		face(v, 0)
		v.ratio = 0.0
		v._process(0.11)
		standing[hero] = v._pose_profile[0] * v._sprite.pixel_size
		check(absf(standing[hero] - stature) < 0.02, "%s stands %.2f m tall (%.2f m)" % [hero, stature, standing[hero]])
		v.queue_free()
	check(standing["haldor"] > standing["sigrid"] + 0.1 and standing["haldor"] > standing["runa"] + 0.1, "Haldor stands taller than Sigrid and Runa")
	check(standing["druid"] > standing["sigrid"] + 0.1 and standing["druid"] > standing["runa"] + 0.1, "Bjorn stands taller than Sigrid and Runa")
	print("HERO STATURE ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(1 if failures > 0 else 0)
