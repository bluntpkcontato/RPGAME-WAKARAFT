extends SceneTree
## Recover the original painted sources, not enlarged 48-colour runtime pixels.
## Keep the established atlas layout/timing/anchors; emit a separate 3x family.
const ROOT := "res://assets/characters/sprites/"
const SOURCES := "res://docs/art/heroes/"
const FACTOR := 3
var errors := 0

func _initialize() -> void:
	for hero: String in ["runa", "haldor", "sigrid", "druid"]:
		build(hero)
	quit(1 if errors else 0)

func build(hero: String) -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + hero + "/" + hero + "_atlas.json"))
	var cell := Vector2i(int(meta.cell[0]), int(meta.cell[1]))
	var folder := ROOT + hero + "/painted/"
	DirAccess.make_dir_recursive_absolute(folder)
	var provenance: Array[String] = []
	for pose: String in meta.actions:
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
	var file := FileAccess.open(folder + hero + "_atlas.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta, "\t"))
	print("PAINTED ", hero, " actions=", meta.actions.size(), " sources=", provenance.size())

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
