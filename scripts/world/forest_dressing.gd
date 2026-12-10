@tool
extends "res://scripts/world/forest_passage.gd"
## "Floresta / Forest dressing": the rest of the woodland ring around the
## clearing. Adds small mossy ruins as landmarks (broken pillars, wall corners,
## a fallen column and two stone shrines with warm candlelight), fallen logs,
## and grouped ferns, grass, flowers, mushrooms, stones and shrubs that get
## denser toward the forest edge.
##
## Reuses the palette, light and density exports and the stone-block helpers of
## forest_passage.gd (the "Layout" group of that script is not used here).
## Keeps clear of the trail, trees, boulders, camp structures, spawn points and
## the rifts, so circulation and combat readability stay as they were.

## Ruin landmarks: position (x, z), kind and yaw in degrees.
const RUINS := [
	[Vector2(-12.4, -3.2), "pillars", 20.0],
	[Vector2(-9.6, -13.6), "corner", -35.0],
	[Vector2(13.0, -2.0), "column", 70.0],
	[Vector2(-4.6, 12.3), "shrine", 160.0],
	[Vector2(12.6, 5.2), "shrine", -110.0],
]
const CAMP_CLEAR := Vector3(-2.85, 0, -0.65)
const GROUND_FOLIAGE = preload("res://shaders/ground_foliage.gdshader")
const NatureAssets = preload("res://scripts/world/nature_assets.gd")

@export_group("Forest / Floresta")
## Where the dressing starts (distance from the map centre, square ring).
@export var inner_edge := 5.8
## Where it stops (the arena walls are at 15.5; beyond only frames the view).
@export var outer_edge := 21.0
@export_range(0.0, 2.0, 0.05) var fern_density := 1.65
@export_range(0.0, 2.0, 0.05) var mushroom_density := 1.45
@export var fallen_logs := 5
@export var fern_color := Color("#3d6a2e")
@export var mushroom_cap := Color("#b9573a")
@export var glow_mushroom := Color("#7fd6c2")
@export var shrine_light_range := 4.5

var _ruin_spots: Array[Vector2] = []
var _shrine_lights: Array[OmniLight3D] = []
var _mushroom_glow: StandardMaterial3D


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_mats.clear()
	_glow_mats.clear()
	_shrine_lights.clear()
	_rng.seed = world_seed + 911
	_colliders = StaticBody3D.new()
	_colliders.name = "ForestColliders"
	_colliders.collision_mask = 0
	add_child(_colliders)
	_read_trail()
	_collect_blockers()
	_add_forest_blockers()
	_ruin_spots.clear()
	for ruin: Array in RUINS:
		_ruin_spots.append(ruin[0])
		_blockers.append([ruin[0], ruin[0], 1.8])
		_build_ruin(ruin[0], ruin[1], ruin[2])
	_build_logs()
	_scatter()
	set_night(_night)


func set_night(amount: float) -> void:
	_night = amount
	for light in _shrine_lights:
		if is_instance_valid(light):
			light.light_energy = lerpf(lantern_day_energy * 0.5, lantern_night_energy * 0.6, amount)
	for mat in _glow_mats:
		mat.emission_energy_multiplier = lerpf(candle_glow * 0.35, candle_glow, amount)
	if _mushroom_glow != null:
		_mushroom_glow.emission_energy_multiplier = lerpf(0.05, 1.1, amount)


func _add_forest_blockers() -> void:
	for rift: Vector3 in GameData.RIFTS:
		_blockers.append([Vector2(rift.x, rift.z), Vector2(rift.x, rift.z), 2.0])
	# Spawn area and the camp itself stay clean.
	_blockers.append([Vector2(-1.35, 2.0), Vector2(1.65, 4.6), 1.2])
	_blockers.append([Vector2(CAMP_CLEAR.x, CAMP_CLEAR.z), Vector2(CAMP_CLEAR.x, CAMP_CLEAR.z), 5.0])
	# The forest passage arch and lantern already dress the north trail.
	_blockers.append([Vector2(-0.35, -12.0), Vector2(-0.35, -12.0), 3.2])
	_blockers.append([Vector2(2.5, -8.5), Vector2(2.5, -8.5), 0.8])


func _ring(p: Vector2) -> float:
	return maxf(absf(p.x), absf(p.y))


func _off_trail(p: Vector2, margin: float) -> bool:
	if _line.is_empty():
		return true
	var info := _trail_info(p)
	return info.x > info.y + margin


# --- Ruins -------------------------------------------------------------------

func _build_ruin(at: Vector2, kind: String, yaw_deg: float) -> void:
	var root := Node3D.new()
	root.name = "Ruin_" + kind.capitalize()
	root.position = Vector3(at.x, 0, at.y)
	root.rotation_degrees.y = yaw_deg
	add_child(root)
	var moss := _mat("moss", moss_color)
	var moss_dark := _mat("moss_dark", moss_color.darkened(0.25))
	var yaw := deg_to_rad(yaw_deg)
	match kind:
		"pillars":
			# Two broken pillars of different height and a toppled drum.
			for i in 2:
				var x := -0.9 + i * 1.8
				var levels := 3 if i == 0 else 2
				_block(root, _stone_mat(2), Vector3(0.95, 0.3, 0.95), Vector3(x, 0.15, 0))
				for level in levels:
					var top := level == levels - 1
					_block(root, _stone_mat(level + i), Vector3(0.72, 0.6, 0.72), Vector3(x + _jitter(0.04), 0.6 + level * 0.6, _jitter(0.04)),
						Vector3(_jitter(3.0) + (7.0 if top else 0.0), _jitter(8.0), _jitter(3.0)))
				_block(root, moss, Vector3(0.58, 0.08, 0.55), Vector3(x, 0.3 + levels * 0.6 + 0.02, 0), Vector3(0, _jitter(20), 0))
				_block(root, moss_dark, Vector3(1.0, 0.08, 1.0), Vector3(x, 0.32, 0))
				_collider(Vector3(0.95, 0.3 + levels * 0.6, 0.95), root.transform * Vector3(x, (0.3 + levels * 0.6) * 0.5, 0), yaw)
			_block(root, _stone_mat(1), Vector3(0.7, 0.55, 0.62), Vector3(0.2, 0.25, 1.05), Vector3(12, 40, -16))
			_block(root, moss, Vector3(0.45, 0.07, 0.4), Vector3(0.2, 0.55, 1.05), Vector3(12, 40, -16))
		"corner":
			# An L-shaped wall corner, taller at the joint.
			for i in 4:
				var rows := 3 - (i >> 1)
				for row in rows:
					_block(root, _stone_mat(i + row), Vector3(0.78, 0.46, 0.56), Vector3(i * 0.8, 0.23 + row * 0.46, 0), Vector3(0, _jitter(4), 0))
				_block(root, moss, Vector3(0.6, 0.08, 0.42), Vector3(i * 0.8, rows * 0.46 + 0.03, 0))
			for i in range(1, 3):
				var rows := 2 if i == 1 else 1
				for row in rows:
					_block(root, _stone_mat(i + row + 1), Vector3(0.56, 0.46, 0.78), Vector3(0, 0.23 + row * 0.46, i * 0.8), Vector3(0, _jitter(4), 0))
			_collider(Vector3(3.2, 1.3, 0.6), root.transform * Vector3(1.2, 0.65, 0), yaw)
			_collider(Vector3(0.6, 0.9, 1.6), root.transform * Vector3(0, 0.45, 1.2), yaw)
		"column":
			# A fallen round column in three drums and its standing base.
			var stone := _stone_mat(0)
			_block(root, _stone_mat(2), Vector3(1.0, 0.32, 1.0), Vector3(-1.6, 0.16, 0))
			_cylinder(root, stone, 0.36, 0.7, Vector3(-1.6, 0.67, 0), Vector3.ZERO)
			for i in 3:
				_cylinder(root, _stone_mat(i + 1), 0.34, 0.78, Vector3(-0.55 + i * 0.86, 0.33, _jitter(0.08)), Vector3(_jitter(6.0), _jitter(10.0), 90.0))
			_block(root, moss, Vector3(0.6, 0.06, 0.4), Vector3(0.3, 0.68, 0), Vector3(0, 0, 4))
			_block(root, moss_dark, Vector3(0.55, 0.06, 0.55), Vector3(-1.6, 1.03, 0))
			_collider(Vector3(3.6, 0.7, 0.8), root.transform * Vector3(-0.2, 0.35, 0), yaw)
		"shrine":
			# Stone shrine post with a candle niche: a warm point in the dark.
			_block(root, _stone_mat(2), Vector3(0.9, 0.24, 0.9), Vector3(0, 0.12, 0), Vector3(0, 12, 0))
			_block(root, _stone_mat(0), Vector3(0.5, 0.9, 0.5), Vector3(0, 0.69, 0))
			_block(root, _stone_mat(1), Vector3(0.66, 0.42, 0.66), Vector3(0, 1.35, 0))
			_block(root, _mat("niche", Color("#2a2420")), Vector3(0.36, 0.28, 0.1), Vector3(0, 1.34, 0.29))
			_block(root, _stone_mat(3), Vector3(0.82, 0.12, 0.82), Vector3(0, 1.62, 0))
			_block(root, _stone_mat(2), Vector3(0.46, 0.2, 0.46), Vector3(0, 1.78, 0), Vector3(0, 45, 0))
			_block(root, moss, Vector3(0.6, 0.07, 0.55), Vector3(0.05, 1.7, -0.05), Vector3(0, 20, 0))
			var flame := _mat("candle_flame", Color(1.0, 0.7, 0.3), candle_glow)
			var wax := _mat("wax", Color("#e9dcc0"))
			for i in 2:
				var cx := -0.07 + i * 0.14
				_block(root, wax, Vector3(0.06, 0.1 + i * 0.04, 0.06), Vector3(cx, 1.25 + (0.1 + i * 0.04) * 0.5, 0.28))
				_block(root, flame, Vector3(0.04, 0.07, 0.04), Vector3(cx, 1.36 + i * 0.04, 0.28), Vector3(0, 45, 0))
			# Offerings and candles at the base.
			for i in 3:
				var bx := -0.35 + i * 0.3
				_block(root, wax, Vector3(0.07, 0.12 + 0.05 * i, 0.07), Vector3(bx, 0.3 + 0.03 * i, 0.52))
				_block(root, flame, Vector3(0.04, 0.07, 0.04), Vector3(bx, 0.4 + 0.055 * i, 0.52), Vector3(0, 45, 0))
			if _shrine_lights.is_empty():
				# Only the first shrine casts real light; the others glow, which
				# keeps the per-object light count low on GL Compatibility.
				var light := OmniLight3D.new()
				light.light_color = lantern_color
				light.omni_range = shrine_light_range
				light.omni_attenuation = 1.5
				light.position = Vector3(0, 1.3, 0.55)
				root.add_child(light)
				_shrine_lights.append(light)
			_collider(Vector3(0.9, 1.9, 0.9), root.transform * Vector3(0, 0.95, 0), yaw)
	# Rubble and grass around every ruin.
	for i in _rng.randi_range(3, 5):
		var offset := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.1, 2.0)
		_block(root, _stone_mat(i), Vector3(1, 0.7, 0.9) * _rng.randf_range(0.18, 0.34), Vector3(offset.x, 0.06, offset.y), Vector3(_jitter(15), _rng.randf() * 360.0, _jitter(15)))


## Upright 8-sided prism; tilt it with euler_deg to lay it down.
func _cylinder(parent: Node3D, mat: Material, radius: float, height: float, center: Vector3, euler_deg: Vector3) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 8
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for i in sides:
		var a := TAU * i / sides
		var r := radius * _rng.randf_range(0.94, 1.0)
		low.append(Vector3(sin(a) * r, -height * 0.5, -cos(a) * r))
		high.append(Vector3(sin(a) * r, height * 0.5, -cos(a) * r))
	for i in sides:
		var n := (i + 1) % sides
		_tri(st, low[i], low[n], high[i])
		_tri(st, low[n], high[n], high[i])
		_tri(st, Vector3(0, -height * 0.5, 0), low[n], low[i])
		_tri(st, Vector3(0, height * 0.5, 0), high[i], high[n])
	st.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = st.commit()
	part.material_override = mat
	part.position = center
	part.rotation_degrees = euler_deg
	parent.add_child(part)
	return part


# --- Logs and scatter ----------------------------------------------------------

func _build_logs() -> void:
	var bark := _mat("log_bark", Color("#4e3726"))
	var cut := _mat("log_cut", Color("#b08a5a"))
	var moss := _mat("moss", moss_color)
	var root := Node3D.new()
	root.name = "FallenLogs"
	add_child(root)
	var placed := 0
	var tries := 0
	while placed < fallen_logs and tries < 200:
		tries += 1
		var p := Vector2(_rng.randf_range(-14.5, 14.5), _rng.randf_range(-14.5, 14.5))
		if _ring(p) < inner_edge + 1.0 or _blocked(p, 1.2) or not _off_trail(p, 1.5):
			continue
		var length := _rng.randf_range(1.6, 2.4)
		var yaw := _rng.randf() * 180.0
		var trunk := Node3D.new()
		trunk.position = Vector3(p.x, 0, p.y)
		trunk.rotation_degrees.y = yaw
		root.add_child(trunk)
		_cylinder(trunk, bark, 0.24, length, Vector3(0, 0.22, 0), Vector3(0, 0, 90))
		_cylinder(trunk, cut, 0.2, 0.02, Vector3(length * 0.5 + 0.005, 0.22, 0), Vector3(0, 0, 90))
		_cylinder(trunk, cut, 0.2, 0.02, Vector3(-length * 0.5 - 0.005, 0.22, 0), Vector3(0, 0, 90))
		_block(trunk, moss, Vector3(length * 0.6, 0.06, 0.3), Vector3(_jitter(0.2), 0.45, 0))
		if Engine.is_editor_hint():
			_collider(Vector3(length, 0.45, 0.5), Vector3(p.x, 0.22, p.y), deg_to_rad(yaw))
		else:
			var shape := BoxShape3D.new()
			shape.size = Vector3(length, 0.45, 0.5)
			ResourceNode.wrap_visual(trunk, "wood", "Log%d" % placed, shape, Vector3(0, 0.22, 0), 3, true)
		_blockers.append([p, p, length * 0.5])
		placed += 1


func _scatter() -> void:
	var tufts: Array[Transform3D] = []
	var ferns: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	var glows: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	var flowers: Array = []
	for i in flower_colors.size():
		flowers.append([] as Array[Transform3D])
	var step := 1.25
	var x := -outer_edge
	while x <= outer_edge:
		var z := -outer_edge
		while z <= outer_edge:
			var p := Vector2(x + _jitter(step * 0.45), z + _jitter(step * 0.45))
			z += step
			var ring := _ring(p)
			if ring < inner_edge or ring > outer_edge:
				continue
			if _blocked(p, 0.1) or not _off_trail(p, 0.35):
				continue
			# Denser toward the forest; soft tufts/flowers begin near the clearing rim.
			var depth := clampf((ring - inner_edge) / 4.5, 0.30, 1.0)
			var outside := ring > 16.5
			var roll := _rng.randf()
			if roll < 0.28 * fern_density * depth:
				_cluster(ferns, p, _rng.randi_range(2, 4), 0.5, 0.78, 1.35)
				if _rng.randf() < 0.45:
					_cluster(tufts, p, _rng.randi_range(2, 5), 0.55, 0.7, 1.15)
			elif roll < 0.56 and not outside and _rng.randf() < grass_density:
				_cluster(tufts, p, _rng.randi_range(4, 8), 0.55, 0.75, 1.28)
				if _rng.randf() < 0.42 * flower_density:
					_cluster(flowers[_rng.randi_range(0, flowers.size() - 1)], p, _rng.randi_range(2, 4), 0.5, 0.82, 1.22)
			elif roll < 0.63 and not outside and _rng.randf() < mushroom_density:
				var glowing := _rng.randf() < 0.35
				_cluster(glows if glowing else caps, p, _rng.randi_range(2, 5), 0.32, 0.72, 1.35)
			elif roll < 0.69 and _rng.randf() < stone_density:
				_cluster(stones, p, _rng.randi_range(1, 2), 0.4, 0.18, 0.42)
			elif roll < 0.69 + 0.14 * shrub_density * depth:
				_cluster(shrubs, p, 1, 0.25, 0.62, 1.08)
		x += step

	var use_kenney := NatureAssets.has_pack()
	var nature := NatureAssets.new()
	if use_kenney:
		_multimesh("ForestGrass", nature.get_mesh("grass_large.glb", 0.92, "ground", 0.068, 0.44), tufts, null, false)
		_multimesh("Ferns", nature.get_mesh("grass_leafsLarge.glb", 1.12, "ground", 0.072, 0.46), ferns, null, false)
		var flower_files := ["flower_yellowA.glb", "flower_purpleA.glb", "flower_redA.glb"]
		for i in flowers.size():
			_multimesh("ForestFlowers%d" % i, nature.get_mesh(flower_files[i % flower_files.size()], 1.35, "ground", 0.065, 0.42), flowers[i], null, false)
		_multimesh("Mushrooms", nature.get_mesh("mushroom_redGroup.glb", 1.25, "ground", 0.015, 0.12), caps, null, false)
	else:
		var veg := ShaderMaterial.new()
		veg.shader = GROUND_FOLIAGE
		veg.set_shader_parameter("wind_strength", 0.068)
		veg.set_shader_parameter("bend_strength", 0.44)
		_multimesh("ForestGrass", _tuft_mesh(), tufts, veg, false)
		_multimesh("Ferns", _fern_mesh(), ferns, veg, false)
		for i in flowers.size():
			_multimesh("ForestFlowers%d" % i, _flower_mesh(flower_colors[i]), flowers[i], veg, false)
		_multimesh("Mushrooms", _mushroom_mesh(mushroom_cap, Color("#e8dcc4")), caps, _vertex_mat("vertex_stone", Color.WHITE), false)
	var glow := _vertex_mat("glow_mushroom", Color.WHITE)
	glow.emission_enabled = true
	glow.emission = glow_mushroom
	_mushroom_glow = glow
	_multimesh("GlowMushrooms", _mushroom_mesh(glow_mushroom, glow_mushroom.lightened(0.3)), glows, glow, false)
	var builder := MeshBuilder.new()
	if use_kenney:
		_multimesh("ForestShrubs", nature.get_mesh("plant_bushDetailed.glb", 2.0, "ground", 0.045, 0.30), shrubs, null, true)
	else:
		var shrub_sway := ShaderMaterial.new()
		shrub_sway.shader = GROUND_FOLIAGE
		shrub_sway.set_shader_parameter("wind_strength", 0.045)
		shrub_sway.set_shader_parameter("bend_strength", 0.30)
		_multimesh("ForestShrubs", builder.build(&"Shrub", world_seed + 77, grass_color.lerp(Color("#55703f"), 0.4)), shrubs, shrub_sway, true)
	var stone_mesh: Mesh = builder.build(&"MossyStone", world_seed + 78, moss_color)
	var stone_mat: Material = _vertex_mat("vertex_stone", Color.WHITE)
	if Stylized.available():
		stone_mesh = Stylized.rock(1, Vector3(1.45, 0.78, 1.15), false, Color("#b9c39a"))
		stone_mat = null
	if Engine.is_editor_hint():
		_multimesh("ForestStones", stone_mesh, stones, stone_mat, true)
	else:
		for i in stones.size():
			var rock := ResourceNode.new()
			rock.name = "ForestStone%d" % i
			rock.transform = stones[i]
			add_child(rock)
			rock.setup("stone", stone_mesh, stone_mat, null, Vector3.ZERO, 1)


func _cluster(into: Array, center: Vector2, count: int, spread: float, min_size: float, max_size: float) -> void:
	for i in count:
		var spot := center + Vector2(_jitter(spread), _jitter(spread))
		var s := _rng.randf_range(min_size, max_size)
		into.append(Transform3D(Basis.from_euler(Vector3(_jitter(0.1), _rng.randf() * TAU, _jitter(0.1))).scaled(Vector3.ONE * s), Vector3(spot.x, 0, spot.y)))


## Seven arching fronds, each a narrow leaf of four triangles.
func _fern_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fronds := 7
	for i in fronds:
		var angle := TAU * i / fronds + 0.3 * float(i % 2)
		var dir := Vector3(sin(angle), 0, cos(angle))
		var side := Vector3(cos(angle), 0, -sin(angle))
		var length := 0.55 + 0.12 * float(i % 3)
		var points := [
			Vector3.ZERO,
			dir * length * 0.35 + Vector3(0, 0.32, 0),
			dir * length * 0.75 + Vector3(0, 0.36, 0),
			dir * length + Vector3(0, 0.18, 0),
		]
		var widths := [0.0, 0.11, 0.08, 0.0]
		var base_color := fern_color.darkened(0.15)
		for k in 3:
			var a: Vector3 = points[k]
			var b: Vector3 = points[k + 1]
			var wa: float = widths[k]
			var wb: float = widths[k + 1]
			var ca := base_color.lerp(fern_color.lightened(0.25), float(k) / 3.0)
			var cb := base_color.lerp(fern_color.lightened(0.25), float(k + 1) / 3.0)
			for v: Array in [[a - side * wa, ca], [a + side * wa, ca], [b - side * wb, cb], [a + side * wa, ca], [b + side * wb, cb], [b - side * wb, cb]]:
				st.set_normal(Vector3.UP)
				st.set_color(v[1])
				st.add_vertex(v[0])
	return st.commit()


## Small mushroom: pale stem and a flat-topped six-sided cap.
func _mushroom_mesh(cap: Color, stem: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 6
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var s0 := Vector3(sin(a0), 0, -cos(a0))
		var s1 := Vector3(sin(a1), 0, -cos(a1))
		for v: Vector3 in [s0 * 0.025, s1 * 0.025, s0 * 0.02 + Vector3(0, 0.12, 0), s1 * 0.025, s1 * 0.02 + Vector3(0, 0.12, 0), s0 * 0.02 + Vector3(0, 0.12, 0)]:
			st.set_color(stem)
			st.add_vertex(v)
		for v: Vector3 in [s0 * 0.09 + Vector3(0, 0.11, 0), s1 * 0.09 + Vector3(0, 0.11, 0), s0 * 0.06 + Vector3(0, 0.17, 0), s1 * 0.09 + Vector3(0, 0.11, 0), s1 * 0.06 + Vector3(0, 0.17, 0), s0 * 0.06 + Vector3(0, 0.17, 0)]:
			st.set_color(cap)
			st.add_vertex(v)
		for v: Vector3 in [Vector3(0, 0.18, 0), s0 * 0.06 + Vector3(0, 0.17, 0), s1 * 0.06 + Vector3(0, 0.17, 0)]:
			st.set_color(cap.lightened(0.1))
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
