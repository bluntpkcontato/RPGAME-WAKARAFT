extends SceneTree
## Walk cycle of the four painted heroes: at walking speed every hero steps
## through all five rows of <hero>_walk.png, in order, in each of the 8 sheet
## directions, with the feet on the same baseline in every frame.
##   godot --headless --path . --script res://tests/walk_cycle_smoke.gd
const Visual = preload("res://scripts/player/sprite_hero_visual.gd")
const HEROES := ["runa", "haldor", "sigrid", "druid"]
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0, 5.5, 6.5)
	camera.look_at(Vector3(0, 0.9, 0))
	camera.make_current()
	for hero: String in HEROES:
		var v := Visual.new()
		v.hero = hero
		world.add_child(v)
		v.set_process(false)
		check(int(v._rows.get("walk", 0)) == 5 and v._sequences.get("walk", []).size() == 5, "%s atlas declares a 5-frame walk" % hero)
		var tex: Texture2D = v._textures.get("walk")
		check(tex != null and tex.get_height() == int(v._cell.y) * 5 and tex.get_width() == int(v._cell.x) * 8, "%s walk sheet is 8 x 5 cells" % hero)
		# Feet: lowest opaque pixel of every cell should sit on one baseline.
		var image := tex.get_image()
		if image.is_compressed():
			image.decompress()
		var lowest := 0
		var highest := 1 << 20
		for row in 5:
			for d in 8:
				var used := image.get_region(Rect2i(d * int(v._cell.x), row * int(v._cell.y), int(v._cell.x), int(v._cell.y))).get_used_rect()
				lowest = maxi(lowest, used.end.y)
				highest = mini(highest, used.end.y)
		check(lowest - highest <= 12, "%s feet stay on the baseline across 40 cells (spread %d px)" % [hero, lowest - highest])
		var ok_dirs := 0
		for d in 8:
			v.rotation.y = d * TAU / 8.0
			v.ratio = 0.4
			v._clock = 0.0
			var seen: Array[int] = []
			for i in 60:
				v._process(1.0 / 30.0)
				if v._pose_name == "walk" and (seen.is_empty() or seen[-1] != v._row):
					seen.append(v._row)
			var in_order := seen.size() >= 6
			for k in range(1, seen.size()):
				in_order = in_order and seen[k] == (seen[k - 1] + 1) % 5
			var column: int = v._sprite.frame % 8
			if in_order and seen.has(4) and v._sprite.texture == tex and column == v._direction_index():
				ok_dirs += 1
			else:
				print("   %s dir %d rows %s" % [hero, d, seen])
		check(ok_dirs == 8, "%s plays rows 0-4 in order in %d/8 directions" % [hero, ok_dirs])
		v.queue_free()
	print("WALK CYCLE ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
