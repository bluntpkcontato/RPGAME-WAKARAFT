extends SceneTree
## Recover the original painted sources, not enlarged 48-colour runtime pixels.
## Keep the established atlas layout/timing/anchors; emit a separate 3x family.
const ROOT := "res://assets/characters/sprites/"
const SOURCES := "res://docs/art/heroes/"
const FACTOR := 3
const WALK_FRAMES := 5
var errors := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for hero: String in ["runa", "haldor", "sigrid", "druid"]:
		if args.has("--walk-only"):
			build_walk_only(hero)
		elif args.has("--work-only"):
			build_work_only(hero)
		else:
			build(hero)
	quit(1 if errors else 0)

func build(hero: String) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + hero + "/" + hero + "_atlas.json"))
	var cell := Vector2i(int(meta.cell[0]), int(meta.cell[1]))
	var folder := ROOT + hero + "/painted/"
	DirAccess.make_dir_recursive_absolute(folder)
	var provenance: Array[String] = []
	for pose: String in meta.actions:
		if pose == "walk" and has_walk_cycle(hero):
			continue
		var legacy := Image.load_from_file(ROOT + hero + "/" + hero + "_" + pose + ".png")
		var output := Image.create(legacy.get_width() * FACTOR, legacy.get_height() * FACTOR, false, Image.FORMAT_RGBA8)
		var rows := int(meta.rows[pose])
		for row in rows:
			var path := SOURCES + hero + "/direction_sheets/%s_%s_8dir_v%d.png" % [hero, pose, row + 1]
			var source := Image.load_from_file(path)
			if source == null:
				push_error("Missing source " + path)
				errors += 1
				continue
			provenance.append(path)
			var strip := hero == "druid" and pose not in ["build", "mine", "chop"]
			var pieces := split(source, strip)
			for direction in 8:
				var mapping := direction_map(hero, pose, row, direction)
				var piece: Image = pieces[mapping.x].duplicate()
				if mapping.y:
					piece.flip_x()
				var used := piece.get_used_rect()
				var old_box := legacy.get_region(Rect2i(direction * cell.x, row * cell.y, cell.x, cell.y)).get_used_rect()
				if not used.has_area() or not old_box.has_area():
					errors += 1
					continue
				var cut := piece.get_region(used)
				var factor := float(old_box.size.y * FACTOR) / used.size.y
				cut.resize(maxi(1, roundi(used.size.x * factor)), old_box.size.y * FACTOR, Image.INTERPOLATE_LANCZOS)
				var x := roundi((old_box.position.x + old_box.size.x * 0.5) * FACTOR - cut.get_width() * 0.5)
				var y := old_box.position.y * FACTOR
				if x < 0 or x + cut.get_width() > cell.x * FACTOR:
					push_error("Painted source exceeds cell: %s %s %d %d" % [hero, pose, row, direction])
					errors += 1
				output.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), Vector2i(direction * cell.x * FACTOR + x, row * cell.y * FACTOR + y))
		var target := folder + hero + "_" + pose + ".png"
		if output.save_png(target) != OK:
			errors += 1
		configure_import(target)
	meta.cell = [cell.x * FACTOR, cell.y * FACTOR]
	meta.baseline = int(meta.baseline) * FACTOR
	meta.height_px = int(meta.height_px) * FACTOR
	meta["painted"] = true
	meta["sources"] = provenance
	if has_walk_cycle(hero):
		write_walk_cycle(hero, meta)
	if has_work_poses(hero):
		write_work_poses(hero, meta)
	var file := FileAccess.open(folder + hero + "_atlas.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta, "\t"))
	print("PAINTED ", hero, " actions=", meta.actions.size(), " sources=", provenance.size())

static func has_walk_cycle(hero: String) -> bool:
	return DirAccess.dir_exists_absolute(SOURCES + hero + "/direction_sheets/walk_cycle5_v1")

func build_walk_only(hero: String) -> void:
	var path := ROOT + hero + "/painted/" + hero + "_atlas.json"
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if write_walk_cycle(hero, meta):
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(meta, "\t"))

func write_walk_cycle(hero: String, meta: Dictionary) -> bool:
	var folder := ROOT + hero + "/painted/"
	var cell := Vector2i(int(meta.cell[0]), int(meta.cell[1]))
	var baseline := int(meta.baseline)
	var reference := Image.load_from_file(folder + hero + "_idle.png")
	var frames: Array = []
	var sources: Array[String] = []
	for frame in WALK_FRAMES:
		var path := SOURCES + hero + "/direction_sheets/walk_cycle5_v1/%s_walk_frame_%02d_8dir.png" % [hero, frame + 1]
		var source := Image.load_from_file(path)
		if source == null:
			push_error("Missing walk frame " + path)
			errors += 1
			return false
		# All new sheets are true S/SW/W/NW/N/NE/E/SE grids, including Bjorn.
		frames.append(split(source, false))
		sources.append(path)
	var output := Image.create(cell.x * 8, cell.y * WALK_FRAMES, false, Image.FORMAT_RGBA8)
	for direction in 8:
		var heights: Array[int] = []
		for pieces: Array in frames:
			var box: Rect2i = pieces[direction].get_used_rect()
			if not box.has_area():
				push_error("Empty walk cell: %s direction %d" % [hero, direction])
				errors += 1
				return false
			heights.append(box.size.y)
		heights.sort()
		var idle := reference.get_region(Rect2i(direction * cell.x, 0, cell.x, cell.y))
		var target_height := idle.get_used_rect().size.y
		# One uniform scale for the entire direction's cycle preserves proportions
		# and natural pose-height changes instead of resizing each individual pose.
		var scale := float(target_height) / heights[WALK_FRAMES / 2]
		for row in WALK_FRAMES:
			var piece: Image = frames[row][direction]
			var used := piece.get_used_rect()
			var cut := piece.get_region(used)
			var anchor := torso_center(piece, used) - used.position.x
			cut.resize(maxi(1, roundi(used.size.x * scale)), maxi(1, roundi(used.size.y * scale)), Image.INTERPOLATE_LANCZOS)
			var x := roundi(cell.x * 0.5 - anchor * scale)
			var y := baseline - cut.get_height()
			if x <= 0 or y <= 0 or x + cut.get_width() >= cell.x or y + cut.get_height() >= cell.y:
				push_error("Walk exceeds cell: %s row %d direction %d" % [hero, row, direction])
				errors += 1
				return false
			output.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), Vector2i(direction * cell.x + x, row * cell.y + y))
	var target := folder + hero + "_walk.png"
	if output.save_png(target) != OK:
		errors += 1
		return false
	configure_import(target)
	meta.rows["walk"] = WALK_FRAMES
	meta.sequences["walk"] = [0, 1, 2, 3, 4]
	var provenance: Array = []
	for path: String in meta.get("sources", []):
		if not path.get_file().begins_with(hero + "_walk_"):
			provenance.append(path)
	provenance.append_array(sources)
	meta["sources"] = provenance
	print("WALK CYCLE ", hero, " frames=", WALK_FRAMES, " directions=8")
	return true

## Work poses painted only as new 8-direction sheets (no pixel-art original to
## take the box from): scale and per-direction fixes come from work_poses.json.
static func work_poses_path(hero: String) -> String:
	return SOURCES + hero + "/direction_sheets/work_poses_figma_v1/work_poses.json"

static func has_work_poses(hero: String) -> bool:
	return FileAccess.file_exists(work_poses_path(hero))

func build_work_only(hero: String) -> void:
	if not has_work_poses(hero):
		return
	var path := ROOT + hero + "/painted/" + hero + "_atlas.json"
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if write_work_poses(hero, meta):
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(meta, "\t"))

func write_work_poses(hero: String, meta: Dictionary) -> bool:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work_poses_path(hero)))
	var folder := ROOT + hero + "/painted/"
	var cell := Vector2i(int(meta.cell[0]), int(meta.cell[1]))
	var baseline := int(meta.baseline)
	var provenance: Array = meta.get("sources", [])
	for pose: String in spec.poses:
		var entry: Dictionary = spec.poses[pose]
		var path := SOURCES + hero + "/direction_sheets/" + String(entry.source)
		var source := Image.load_from_file(path)
		if source == null:
			push_error("Missing work pose " + path)
			errors += 1
			return false
		source.convert(Image.FORMAT_RGBA8)
		var pieces := split(source, false)
		var scale := float(entry.scale)
		var overrides: Dictionary = entry.get("overrides", {})
		var output := Image.create(cell.x * 8, cell.y, false, Image.FORMAT_RGBA8)
		for direction in 8:
			var pick: Array = overrides.get(str(direction), [direction, false])
			var piece: Image = pieces[int(pick[0])].duplicate()
			if bool(pick[1]):
				piece.flip_x()
			var used := piece.get_used_rect()
			if not used.has_area():
				push_error("Empty work cell: %s %s direction %d" % [hero, pose, direction])
				errors += 1
				return false
			var cut := piece.get_region(used)
			var anchor := torso_center(piece, used) - used.position.x
			cut.resize(maxi(1, roundi(used.size.x * scale)), maxi(1, roundi(used.size.y * scale)), Image.INTERPOLATE_LANCZOS)
			var x := roundi(cell.x * 0.5 - anchor * scale)
			var y := baseline - cut.get_height()
			if x <= 0 or y <= 0 or x + cut.get_width() >= cell.x:
				push_error("Work pose exceeds cell: %s %s direction %d" % [hero, pose, direction])
				errors += 1
				return false
			output.blit_rect(cut, Rect2i(Vector2i.ZERO, cut.get_size()), Vector2i(direction * cell.x + x, y))
		var target := folder + hero + "_" + pose + ".png"
		if output.save_png(target) != OK:
			errors += 1
			return false
		configure_import(target)
		if not meta.actions.has(pose):
			meta.actions.append(pose)
			meta.actions.sort()
		meta.rows[pose] = 1
		if not provenance.has(path):
			provenance.append(path)
	meta["sources"] = provenance
	print("WORK POSES ", hero, " ", spec.poses.keys())
	return true

static func torso_center(image: Image, box: Rect2i) -> float:
	var total := 0.0
	var count := 0
	for y in range(box.position.y + roundi(box.size.y * 0.3), box.position.y + roundi(box.size.y * 0.6)):
		for x in range(box.position.x, box.end.x):
			if image.get_pixel(x, y).a >= 0.65:
				total += x
				count += 1
	return total / count if count else box.get_center().x

static func direction_map(hero: String, pose: String, row: int, direction: int) -> Vector2i:
	if hero == "druid":
		if pose in ["build", "mine"]:
			return Vector2i(direction, 0)
		if pose == "chop":
			return Vector2i([0, 7, 6, 5, 4, 5, 6, 7][direction], 1 if direction in [1, 2, 3] else 0)
		return Vector2i([0, 7, 6, 5, 4, 3, 2, 1][direction], 0)
	if hero == "haldor":
		if pose == "dodge_roll":
			return Vector2i(direction, 0)
		if pose in ["idle", "walk", "attack"]:
			return Vector2i(5 if direction == 3 else direction, 1 if direction == 3 else 0)
		return Vector2i([0, 1, 2, 3, 4, 3, 2, 1][direction], 1 if direction in [1, 2, 3] else 0)
	if hero == "sigrid" and pose != "dodge_roll" and not (pose == "attack" and row == 0):
		return Vector2i(direction, 1 if direction == 1 else 0)
	return Vector2i(direction, 0)

static func split(source: Image, strip: bool) -> Array[Image]:
	var pieces: Array[Image] = []
	# Strip boundaries follow the alpha valleys, not guessed equal tiles. Bjorn's
	# eight figures have different widths and some cross the nominal grid lines.
	var cuts: Array[int] = [0]
	if strip:
		for i in range(1, 8):
			var best := i * source.get_width() / 8
			var score := 1000000
			var radius := source.get_width() / 32
			for x in range(best - radius, best + radius):
				var occupied := 0
				for y in source.get_height():
					if source.get_pixel(x, y).a > 0.65:
						occupied += 1
				if occupied < score:
					score = occupied
					best = x
			cuts.append(best)
		cuts.append(source.get_width())
	for i in 8:
		var rect := Rect2i(i % 4 * source.get_width() / 4, i / 4 * source.get_height() / 2, source.get_width() / 4, source.get_height() / 2)
		if strip:
			rect = Rect2i(cuts[i], 0, cuts[i + 1] - cuts[i], source.get_height())
		var piece := source.get_region(rect)
		piece.convert(Image.FORMAT_RGBA8)
		for y in piece.get_height():
			for x in piece.get_width():
				var c := piece.get_pixel(x, y)
				# Clean faint matte, retaining the original colour depth and solid art.
				if c.a < 0.65:
					piece.set_pixel(x, y, Color.TRANSPARENT)
		pieces.append(piece)
	return pieces

static func configure_import(path: String) -> void:
	var config := ConfigFile.new()
	if FileAccess.file_exists(path + ".import"):
		config.load(path + ".import")
	config.set_value("remap", "importer", "texture")
	config.set_value("remap", "type", "CompressedTexture2D")
	config.set_value("params", "compress/mode", 0)
	config.set_value("params", "mipmaps/generate", true)
	config.set_value("params", "process/fix_alpha_border", true)
	config.set_value("params", "detect_3d/compress_to", 0)
	config.save(path + ".import")
