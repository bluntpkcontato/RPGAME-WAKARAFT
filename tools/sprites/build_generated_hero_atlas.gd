extends SceneTree
## Deterministic slicing/normalization of generated sheets; never redraws artwork.
const ROOT := "res://docs/art/heroes/"
const OUT := "res://assets/characters/sprites/"
const PaintedBuilder = preload("res://tools/sprites/build_painted_hero_atlas.gd")
const SCALE := 3
const CELL := Vector2i(132, 96) * SCALE
const BASE := 88 * SCALE

func _initialize() -> void:
	for hero: String in ["haldor", "runa", "sigrid", "druid"]:
		build(hero)
	quit()

func build(hero: String) -> void:
	var specs: Array = []
	# Latest usable variants only; rejected drafts remain in docs, never in play.
	var top := "%s_idle_topdown_8dir_v1.png" % hero
	if hero == "haldor":
		top = "haldor_idle_topdown48_8dir_candidate_v1.png"
	elif hero == "runa":
		top = "runa_idle_topdown_8dir_v3.png"
	specs.append({"file": top, "pose": "idle", "view": "topdown", "layout": "directions"})
	if hero == "haldor":
		specs.append({"file": "haldor_idle_shoulder_8dir_candidate_v1.png", "pose": "idle", "view": "normal", "layout": "directions"})
		specs.append({"file": "haldor_idle_se_cycle6_attempt_01.png", "pose": "idle", "dir": 7})
		specs.append({"file": "haldor_run_se_cycle6_attempt_01.png", "pose": "run", "dir": 7})
	for action: String in ["run", "attack"]:
		var side := "ne" if action == "run" else "se"
		var version := "02" if hero == "sigrid" and action == "run" else "01"
		specs.append({"file": "%s_%s_%s_cycle6_attempt_%s.png" % [hero, action, side, version], "pose": action, "dir": 5 if action == "run" else 7})
	specs.append({"file": "%s_attack_back_side_phases3_v1.png" % hero, "pose": "attack", "layout": "back_side"})
	if hero == "sigrid":
		# Two single-view continuations are retained as extra NE cycle phases.
		specs.append({"file": "sigrid_run_ne_stride_b_v1.png", "pose": "run", "layout": "single", "dir": 5, "start": 6})
		specs.append({"file": "sigrid_run_ne_passing_v1.png", "pose": "run", "layout": "single", "dir": 5, "start": 7})
	var atlases := {}
	var manifest := {"version": 2, "cell": [CELL.x, CELL.y], "baseline": BASE, "actions": {}, "sources": []}
	for spec: Dictionary in specs:
		var path := ROOT + hero + "/drafts/" + str(spec.file)
		var source := Image.load_from_file(path)
		if source == null:
			push_error("Missing generated sheet: " + path)
			quit(1)
			return
		source.convert(Image.FORMAT_RGBA8)
		var view: String = spec.get("view", "normal")
		var key: String = view + "/" + str(spec.pose)
		if not atlases.has(key):
			atlases[key] = Image.create(CELL.x * 8, CELL.y * 8, false, Image.FORMAT_RGBA8)
			manifest.actions[key] = {"frames": [0, 0, 0, 0, 0, 0, 0, 0]}
		var layout: String = spec.get("layout", "sequence")
		var cols := 4 if layout == "directions" else (1 if layout == "single" else 3)
		var rows := 1 if layout == "single" else 2
		var count := cols * rows
		for i in count:
			var direction: int = spec.get("dir", 0)
			var frame := i + int(spec.get("start", 0))
			if layout == "directions":
				direction = i
				frame = 0
			elif layout == "back_side":
				direction = 5 if i < 3 else 6
				frame = i % 3
			var rect := Rect2i(i % cols * source.get_width() / cols, i / cols * source.get_height() / rows, source.get_width() / cols, source.get_height() / rows)
			var tile := normalize(source.get_region(rect), layout == "single")
			atlases[key].blit_rect(tile, Rect2i(Vector2i.ZERO, CELL), Vector2i(direction * CELL.x, frame * CELL.y))
			manifest.actions[key].frames[direction] = maxi(manifest.actions[key].frames[direction], frame + 1)
		manifest.sources.append(path)
	var folder := OUT + hero + "/painted/generated/"
	DirAccess.make_dir_recursive_absolute(folder)
	for key: String in atlases:
		var name := key.replace("/", "_") + ".png"
		var row_count := 1
		for frames: int in manifest.actions[key].frames:
			row_count = maxi(row_count, frames)
		var packed: Image = atlases[key].get_region(Rect2i(0, 0, CELL.x * 8, CELL.y * row_count))
		var err: Error = packed.save_png(folder + name)
		if err != OK:
			push_error("Cannot write generated atlas")
			quit(1)
			return
		manifest.actions[key]["texture"] = folder + name
		PaintedBuilder.configure_import(folder + name)
	var file := FileAccess.open(folder + "manifest.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest, "\t"))
	print("GENERATED ", hero, " ", manifest.actions.keys())

func normalize(piece: Image, single: bool) -> Image:
	# Native alpha, not RGB color-keying. Remove faint matte/specks before sizing.
	for y in piece.get_height():
		for x in piece.get_width():
			var c := piece.get_pixel(x, y)
			c.a = 1.0 if c.a >= 0.65 else 0.0
			piece.set_pixel(x, y, c)
	var box := piece.get_used_rect()
	if box.size == Vector2i.ZERO:
		return Image.create(CELL.x, CELL.y, false, Image.FORMAT_RGBA8)
	var center := 0.0
	var pixels := 0
	for y in range(box.position.y + int(box.size.y * 0.25), box.position.y + int(box.size.y * 0.60)):
		for x in range(box.position.x, box.end.x):
			if piece.get_pixel(x, y).a > 0.5:
				center += x
				pixels += 1
	center = center / pixels if pixels else box.get_center().x
	# Sheets share cell size and drawing scale. Single-sprite continuations have
	# a different canvas, so scale by their silhouette instead.
	var scale_factor := 68.0 * SCALE / (float(box.size.y) if single else float(piece.get_height()) * 0.86)
	scale_factor = minf(scale_factor, 80.0 * SCALE / box.size.y)
	scale_factor = minf(scale_factor, 116.0 * SCALE / box.size.x)
	var cut := piece.get_region(box)
	cut.resize(maxi(1, roundi(box.size.x * scale_factor)), maxi(1, roundi(box.size.y * scale_factor)), Image.INTERPOLATE_LANCZOS)
	var result := Image.create(CELL.x, CELL.y, false, Image.FORMAT_RGBA8)
	var at := Vector2i(roundi(CELL.x * 0.5 - (center - box.position.x) * scale_factor), BASE - cut.get_height())
	result.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), at)
	return result
