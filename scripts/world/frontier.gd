extends Node3D
## Hand-placed routes, resource deposits and cover. Stable names are shared by all peers.

const Data = preload("res://scripts/game/game_data.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const MeshBuilder = preload("res://scripts/world/woodland_meshes.gd")
const ResourceNode = preload("res://scripts/world/resource_node.gd")
const DirtTrail = preload("res://scripts/world/dirt_trail.gd")
const Waystone = preload("res://scripts/world/waystone_ruins.gd")
const FOLIAGE = preload("res://shaders/foliage_fade.gdshader")
const GROUND_FOLIAGE = preload("res://shaders/ground_foliage.gdshader")
const NatureAssets = preload("res://scripts/world/nature_assets.gd")
const TRAIL = preload("res://shaders/trail.gdshader")
const WATER = preload("res://shaders/frontier_water.gdshader")
const Wilds = preload("res://scripts/world/wilds.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const Village = preload("res://scripts/world/village.gd")
const FishingSpot = preload("res://scripts/world/fishing_spot.gd")
const CookingSpit = preload("res://scripts/world/cooking_spit.gd")

var _random := RandomNumberGenerator.new()
var _rock := LowPoly.material("#77736a")
var _rock_dark := LowPoly.material("#5a5750")
var _cave_rock := _fade_material(Color("#77736a"))
var _cave_shadow := _fade_material(Color("#5f5c55"))
var _use_rocks := false
## Separate stream for rock shape/yaw so the shared `_random` sequence (and
## with it every named resource position) stays exactly as before.
var _rock_rng := RandomNumberGenerator.new()
var _rock_hulls := {} # Mesh -> hull points of the unscaled rock
var _bark := LowPoly.material("#614431")
var _bridge_wood := LowPoly.material("#8a694d")
var _moss := LowPoly.material("#626b4e")
var _plot := LowPoly.material("#657747")
var _foliage := ShaderMaterial.new()
var _stone_mesh: Mesh
var _trees: Array[Mesh] = []
var _berry_mesh := SphereMesh.new()
var _berry_mat := LowPoly.material("#dc5042", 0.0, 0.12)
var _routes: Array[PackedVector3Array] = []
var _lanterns: Array[OmniLight3D] = []
var _nature := NatureAssets.new()
var _apple_mesh: Mesh
var _use_kenney := false


func _ready() -> void:
	var ground := get_node_or_null("../Ground") as StaticBody3D
	if ground != null:
		WorldTerrain.build_ground(ground)
	add_to_group("night_lights")
	_random.seed = 1245
	_foliage.shader = FOLIAGE
	_berry_mesh.radius = 0.113
	_berry_mesh.height = 0.20
	_berry_mesh.radial_segments = 6
	_berry_mesh.rings = 3
	var meshes := MeshBuilder.new()
	_stone_mesh = meshes.build(&"Stone", 713, Color("#687545"))
	_rock_rng.seed = 5521
	_use_rocks = Stylized.available() and ResourceLoader.exists(Stylized.BASE + "Rock_Medium_1.gltf")
	if _use_rocks:
		# Gatherable boulders and ore deposits: mossy Quaternius rock sized like
		# the old block (no more pale blue-grey stone).
		_stone_mesh = Stylized.rock(1, Vector3(1.45, 0.78, 1.15), false, Color("#c9c1ad"))
	_use_kenney = NatureAssets.has_pack()
	if _use_kenney:
		_trees = [
			_nature.get_mesh("tree_oak.glb", 3.1, "tree", 0.055, 0.24),
			_nature.get_mesh("tree_pineTallA_detailed.glb", 3.0, "tree", 0.045, 0.20),
			_nature.get_mesh("tree_detailed.glb", 2.75, "tree", 0.055, 0.24),
		]
		_apple_mesh = _nature.get_mesh("apple.glb", 1.15, "raw")
	else:
		_trees = [meshes.build(&"Oak", 112, Color("#648847")), meshes.build(&"PineHigh", 31, Color("#456e54")), meshes.build(&"PineShort", 18, Color("#678657"))]
	_trail(PackedVector3Array([Vector3(-2, 0.025, 2), Vector3(-13, 0.025, 4), Vector3(-24, 0.025, 7), Vector3(-35, 0.025, 5), Vector3(-45, 0.025, 4), Vector3(-58, 0.025, 7)]))
	_trail(PackedVector3Array([Vector3(3, 0.025, 16), Vector3(10, 0.025, 26), Vector3(8, 0.025, 38), Vector3(18, 0.025, 51)]))
	_trail(PackedVector3Array([Vector3(1, 0.025, -15), Vector3(12, 0.025, -20), Vector3(26, 0.025, -22), Vector3(39, 0.025, -24)]))
	_trail(PackedVector3Array([Vector3(2, 0.025, -1), Vector3(10, 0.025, -3), Vector3(17, 0.025, -5)]))
	_river()
	_cave()
	_grove()
	_sign(Vector3(-12, 0, 2), "Ponte / Bridge")
	_sign(Vector3(6, 0, 17), "Bosque / Grove")
	_sign(Vector3(5, 0, -17), "Mina / Mine")
	_scatter_foliage(meshes)
	_outer_region(meshes)
	_builder_lookout()
	# Decorative nature over the whole map (no network, no saves).
	var wilds := Wilds.new()
	wilds.name = "Wilds"
	wilds.setup(_distance_to_route)
	add_child(wilds)
	_food_places(wilds)
	_climbing_landmarks()
	_dress_trails()


func _trail(points: PackedVector3Array, custom_widths := PackedFloat32Array()) -> void:
	_routes.append(points)
	var trail := DirtTrail.new()
	var widths := custom_widths
	if widths.size() != points.size():
		widths = PackedFloat32Array()
		for i in points.size():
			widths.append(2.05 + 0.18 * sin(i * 1.3))
	var sub := WorldTerrain.subdivide_trail(points, widths, 1.25)
	trail.centerline = PackedVector3Array(sub["points"])
	trail.half_widths = PackedFloat32Array(sub["widths"])
	var mat := ShaderMaterial.new()
	mat.shader = TRAIL
	trail.material_override = mat
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)


## Low roadside border stones and fork lanterns so every trail leads the eye
## clearly across meadows, hills and woods, day and night (own RNG, zero
## collision overhead).
func _dress_trails() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77421
	var stones: Array[Transform3D] = []
	for route: PackedVector3Array in _routes:
		if route.size() < 2:
			continue
		var accum := 3.0
		for i in route.size() - 1:
			var a := route[i]
			var b := route[i + 1]
			var seg := Vector3(b.x - a.x, 0.0, b.z - a.z)
			var length := seg.length()
			if length < 0.5:
				continue
			var dir := seg / length
			var side := dir.cross(Vector3.UP).normalized()
			var d := accum
			while d < length:
				var p := a.lerp(b, d / length)
				# Skip river bridges and the village plaza.
				if absf(p.x + 45.0) > 6.5 and p.distance_to(Data.VILLAGE_CENTER) > 18.0:
					for sign: float in [-1.0, 1.0]:
						if rng.randf() < 0.58:
							var edge := p + side * sign * rng.randf_range(2.15, 2.55) + dir * rng.randf_range(-0.6, 0.6)
							var snapped := WorldTerrain.snap(edge, 0.04)
							var sx := rng.randf_range(0.24, 0.44)
							var sy := rng.randf_range(0.11, 0.20)
							var sz := rng.randf_range(0.22, 0.38)
							stones.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sx, sy, sz)), snapped))
				d += 5.5
			accum = d - length
	if not stones.is_empty():
		var curb_mesh := BoxMesh.new()
		curb_mesh.size = Vector3.ONE
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = curb_mesh
		mm.instance_count = stones.size()
		for i in stones.size():
			mm.set_instance_transform(i, stones[i])
		var inst := MultiMeshInstance3D.new()
		inst.name = "TrailBorderStones"
		inst.multimesh = mm
		inst.material_override = LowPoly.material("#a8a294")
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
	# Warm waypost lanterns at major forks and river approaches.
	for fork: Vector3 in [
		Vector3(-24, 0, 9.6), Vector3(-37.5, 0, 6.4), Vector3(-52.5, 0, 6.6),
		Vector3(-77, 0, 4.6), Vector3(11.5, 0, 29.0), Vector3(16.5, 0, 52.5),
		Vector3(21.5, 0, 89.0), Vector3(26.0, 0, -19.5), Vector3(54.0, 0, -53.2),
		Vector3(64.0, 0, 9.6), Vector3(93.5, 0, 77.5),
	]:
		_lantern(fork)


func map_routes() -> Array[PackedVector3Array]:
	return _routes


func _river() -> void:
	var river_length := Data.WORLD_HALF_EXTENTS.y * 2.0 + 2.0
	_water("RiverSurface", Vector3(-45, 0.046, 0), Vector2(10.0, river_length), Vector2(4.72, 0), 0.68)
	# Reserve the original glint draws so existing seeded trees keep their positions.
	for i in 135:
		_random.randf()
	# The river has crossings in each travel band; spans meet bridge railings with no gap.
	for span: Vector2 in [Vector2(-150, -77.7), Vector2(-74.3, 2.3), Vector2(5.7, 30.3), Vector2(33.7, 94.3), Vector2(97.7, 150)]:
		_collision(Vector3(-45, 1.5, (span.x + span.y) * 0.5), Vector3(9.2, 3.0, span.y - span.x))
	for bridge_z: float in [-76.0, 4.0, 32.0, 96.0]:
		# Solid bridge deck flush with plank tops (y = 0.078) so heroes walk ON the planks, never on the sunken riverbed.
		_collision(Vector3(-45.0, -0.102, bridge_z), Vector3(11.4, 0.36, 3.48))
		for i in 16:
			var plank := _bark if i % 5 == 0 else _bridge_wood
			LowPoly.box(self, plank, Vector3(0.65, 0.12, 3.45), Vector3(-50.2 + float(i) * 0.69, 0.018, bridge_z))
		for z in [bridge_z - 1.7, bridge_z + 1.7]:
			LowPoly.box(self, _bark, Vector3(11.3, 0.18, 0.16), Vector3(-45, 0.74, z))
			_collision(Vector3(-45, 0.65, z), Vector3(11.4, 1.3, 0.30))
			for x in [-50.0, -46.7, -43.3, -40.0]:
				LowPoly.box(self, _bark, Vector3(0.25, 1.0, 0.25), Vector3(x, 0.48, z))
	for i in 13:
		var z := -53.0 + float(i) * 8.7
		_boulder(Vector3(-50.5, 0, z), "RiverStone%d" % i, 0.88)
		_random.randf()
		_tree(Vector3(-54.0 - 6.0 * (i % 2), 0, z + 2.5), i % 3, "RiverTree%d" % i)
	for i in 14:
		var z := -43.0 + float(i) * 7.0
		_reeds(Vector3(-39.1 + _random.randf_range(-0.6, 0.6), 0, z), i)
	if _use_kenney:
		var lilies: Array[Transform3D] = []
		for i in 18:
			var lz := -48.0 + float(i) * 5.6
			if absf(lz - 4.0) < 3.2 or absf(lz - 32.0) < 3.2:
				continue
			var lx := -45.0 + (-2.4 if i % 2 == 0 else 2.2) + sin(float(i) * 1.9) * 0.7
			var ls := 1.8 + 0.5 * float(i % 3)
			lilies.append(Transform3D(Basis(Vector3.UP, float(i) * 1.3).scaled(Vector3.ONE * ls), Vector3(lx, 0.055, lz)))
		_add_multimesh("RiverLilies", _nature.get_mesh("lily_large.glb", 1.0, "ground", 0.015, 0.12), lilies, null, false)
	_plot_patch(Vector3(-33, 0.027, -7), Vector3(8.5, 0.03, 6.8))
	_plot_patch(Vector3(-58, 0.027, 16), Vector3(8.0, 0.03, 6.5))


func _cave() -> void:
	# Cutaway cliff; the camera can see the galleries and both entrances.
	for i in 10:
		var z := -27.0 - float(i) * 2.23
		_rock_form(Vector3(30.1 + _random.randf_range(-0.55, 0.55), 0, z), Vector3(3.5, _random.randf_range(1.8, 4.2), 3.0), _cave_rock if i % 2 == 0 else _cave_shadow, true)
		if i < 6 or i > 7:
			_rock_form(Vector3(47.8, 0, z), Vector3(3.5, _random.randf_range(1.2, 2.5), 3.0), _cave_shadow, true)
		_rock_form(Vector3(28.6, 0, z - 0.6), Vector3(2.4, _random.randf_range(1.3, 3.6), 3.18), _rock_dark)
		_rock_form(Vector3(30.8, 0, z - 0.5), Vector3(1.5, _random.randf_range(0.35, 0.9), 1.9), _rock)
	for i in 7:
		_rock_form(Vector3(30.2 + float(i) * 2.9, 0, -48.0), Vector3(3.5, _random.randf_range(2.0, 4.7), 2.6), _rock, true)
	for x: float in [34.4, 43.6]:
		_rock_form(Vector3(x, 0, -25), Vector3(2.4, 4.2, 1.8), _cave_rock, true)
	if _use_rocks:
		# Entrance lintel: two long rocks resting on the pillars.
		_rock_model(Vector3(36.6, 3.15, -25.1), Vector3(5.6, 1.7, 2.3), _cave_rock, 0.0, false)
		_rock_model(Vector3(41.6, 3.05, -24.9), Vector3(5.2, 1.6, 2.2), _cave_shadow, PI, false)
	else:
		LowPoly.limb(self, _cave_rock, Vector3(34.5, 3.4, -25), Vector3(39.1, 4.41, -25.2), 0.76, 0.87, 6)
		LowPoly.limb(self, _cave_shadow, Vector3(38.9, 4.39, -25.2), Vector3(43.8, 3.43, -25), 0.83, 0.74, 6)
	_boulder(Vector3(40, 0, -36), "GalleryBoulder", 1.8)
	_random.randf()
	_lantern(Vector3(36, 0, -27))
	_lantern(Vector3(36.8, 0, -34.7))
	_lantern(Vector3(45, 0, -41))
	for p: Vector3 in [Vector3(35, 0, -29.5), Vector3(43.2, 0, -29.5), Vector3(34.8, 0, -43.3), Vector3(43.4, 0, -43.3)]:
		LowPoly.box(self, _bark, Vector3(0.25, 2.65, 0.26), p + Vector3(0, 1.3, 0), Vector3(0, 0, -5 if p.x < 39 else 5))
		LowPoly.box(self, _rock, Vector3(0.42, 0.22, 0.44), p + Vector3(0, 0.1, 0))
		_collision(p + Vector3(0, 1.3, 0), Vector3(0.42, 2.6, 0.44))
	for i in 26:
		var at := Vector3(_random.randf_range(31.8, 46.3), 0.02, _random.randf_range(-46.8, -26.3))
		var size := _random.randf_range(0.13, 0.47)
		_boulder(at, "CaveRubble%d" % i, size * 0.65)
		_random.randf() # Retain the distribution of existing deposits.
	for i in 12:
		var at := Vector3(22.0 + float(i % 4) * 6.3, 0, -27 - float(i / 4) * 9.3)
		if at.x < 29.0 or at.x > 46.0:
			_boulder(at, "RidgeStone%d" % i, 1.15)
		else:
			_rock_form(at, Vector3(2.2, 1.9, 1.6), _moss)
	for i in 5:
		_deposit("copper", Vector3(21 + float(i) * 2.3, 0, -24 - float(i % 2) * 3.2), i)
	for i in 6:
		_deposit("iron", Vector3(33.4 + float(i % 2) * 10.6, 0, -32.5 - float(i / 2) * 4.6), i)
	for i in 2:
		_deposit("crystal", Vector3(36.5 + float(i) * 4.5, 0, -45.0), i)
	_plot_patch(Vector3(22, 0.027, -14), Vector3(8.7, 0.03, 7.6))
	_sign(Vector3(35.1, 0, -23.8), "Caverna do Ferro / Iron Cave")


func _grove() -> void:
	_plot_patch(Vector3(13.2, 0.027, 33.7), Vector3(8.5, 0.03, 7.9))
	for i in 26:
		var edge := -1.0 if i % 2 == 0 else 1.0
		var pos := Vector3(edge * _random.randf_range(7.0, 29.0), 0, 21 + (i / 2) * 3.2)
		if pos.distance_to(Vector3(13.2, 0, 33.7)) > 7.7:
			_tree(pos, i % 3, "GroveTree%d" % i)
	for i in 15:
		_tree(Vector3(-17.5 - _random.randf_range(0.0, 16.0), 0, -49.0 + float(i) * 3.2), i % 3, "Oakwood%d" % i)
	for i in 12:
		_tree(Vector3(18.0 + float(i % 3) * 7.0, 0, -9.0 + float(i / 3) * 7.0), i % 3, "EastPine%d" % i)
	for i in 8:
		_deposit("stone", Vector3(-20 + float(i % 4) * 11.8, 0, 29 + float(i / 4) * 18.5), i)


func _tree(at: Vector3, variant: int, node_name: String, size := 1.0) -> void:
	at = WorldTerrain.snap(at, -0.04)
	var tree := ResourceNode.new()
	tree.name = node_name
	tree.position = at
	tree.scale = Vector3.ONE * size * NatureAssets.TREE_SCALE
	tree.rotation.y = _random.randf_range(-PI, PI)
	add_child(tree)
	var shape := CylinderShape3D.new()
	shape.height = 1.7
	shape.radius = 0.31
	tree.setup("wood", _trees[variant], null if _use_kenney else _foliage, shape, Vector3(0, 0.85, 0), 4)


func _boulder(at: Vector3, node_name: String, size: float) -> void:
	at = WorldTerrain.snap(at, -0.04)
	var node := ResourceNode.new()
	node.name = node_name
	node.position = at
	add_child(node)
	node.scale = Vector3.ONE * size
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.35, 0.64, 1.04)
	var hits := 1 if size < 0.48 else (3 if size < 1.0 else 5)
	node.setup("stone", _stone_mesh, null if _use_rocks else _foliage, shape if size >= 0.48 else null, Vector3(0, 0.32, 0), hits)
	if _use_rocks:
		(node.get_node("Visual") as Node3D).rotation.y = _rock_rng.randf() * TAU


func _fruit_bush(at: Vector3, node_name: String, bush: Mesh) -> void:
	at = WorldTerrain.snap(at, -0.03)
	var plant := ResourceNode.new()
	plant.name = node_name
	plant.position = at
	add_child(plant)
	var bush_mesh := _nature.get_mesh("plant_bushDetailed.glb", 2.1, "ground", 0.045, 0.32) if _use_kenney else bush
	plant.setup("fruit", bush_mesh, null if _use_kenney else _foliage, null, Vector3.ZERO, 1)
	var visual := plant.get_node("Visual") as Node3D
	for i in 7:
		var angle := float(i) * TAU / 7.0
		var berry := MeshInstance3D.new()
		if _use_kenney and _apple_mesh != null:
			berry.mesh = _apple_mesh
			berry.position = Vector3(cos(angle) * 0.56, 0.46 + 0.14 * sin(float(i) * 2.1), sin(angle) * 0.52)
			berry.rotation_degrees = Vector3(sin(float(i)) * 18.0, float(i) * 55.0, cos(float(i)) * 18.0)
		else:
			berry.mesh = _berry_mesh
			berry.material_override = _berry_mat
			berry.position = Vector3(cos(angle) * 0.77, 0.64 + 0.11 * sin(float(i) * 2.0), sin(angle) * 0.71)
		visual.add_child(berry)


func _outer_region(meshes: MeshBuilder) -> void:
	_random.seed = 81741
	_trail(PackedVector3Array([Vector3(-58, 0.025, 7), Vector3(-77, 0.025, 2), Vector3(-98, 0.025, 7), Vector3(-110, 0.025, 3), Vector3(-130, 0.025, -16), Vector3(-139, 0.025, -48)]))
	_trail(PackedVector3Array([Vector3(-110, 0.025, 3), Vector3(-108, 0.025, -39), Vector3(-84, 0.025, -65), Vector3(-57, 0.025, -76), Vector3(-45, 0.025, -76), Vector3(-25, 0.025, -79), Vector3(1, 0.025, -65), Vector3(28, 0.025, -64), Vector3(54, 0.025, -56), Vector3(60, 0.025, -37), Vector3(48, 0.025, -24), Vector3(39, 0.025, -24)]))
	_trail(PackedVector3Array([Vector3(54, 0.025, -56), Vector3(71, 0.025, -75), Vector3(93, 0.025, -89), Vector3(105, 0.025, -92), Vector3(130, 0.025, -106)]))
	_trail(PackedVector3Array([Vector3(18, 0.025, 51), Vector3(13, 0.025, 73), Vector3(19, 0.025, 91), Vector3(28, 0.025, 107), Vector3(49, 0.025, 119), Vector3(72, 0.025, 105), Vector3(91, 0.025, 79), Vector3(96, 0.025, 56), Vector3(104, 0.025, 37), Vector3(89, 0.025, 14), Vector3(64, 0.025, 7), Vector3(43, 0.025, -3), Vector3(17, 0.025, -5)]))
	_trail(PackedVector3Array([Vector3(19, 0.025, 91), Vector3(-13, 0.025, 86), Vector3(-31, 0.025, 96), Vector3(-45, 0.025, 96), Vector3(-60, 0.025, 96), Vector3(-82, 0.025, 84), Vector3(-103, 0.025, 63), Vector3(-110, 0.025, 38), Vector3(-110, 0.025, 3)]))
	var bush := meshes.build(&"Shrub", 147, Color("#3b5a32"))
	for i in 5:
		var at: Vector3 = [Vector3(5.4, 0, 5.6), Vector3(-6.7, 0, 8.4), Vector3(8.0, 0, 21.3), Vector3(-24.7, 0, 9.8), Vector3(24, 0, -17.8)][i]
		_fruit_bush(at, "TrailFruit%d" % i, bush)
	var tuft := _nature.get_mesh("grass_large.glb", 1.55, "ground", 0.065, 0.42) if _use_kenney else _make_grass_mesh()
	var groundcover: Material = null if _use_kenney else _ground_foliage_mat(0.065, 0.42)
	var stands: Array[Vector3] = [Vector3(-73, 0, 20), Vector3(-109, 0, 15), Vector3(-136, 0, -28), Vector3(-103, 0, -47), Vector3(-15, 0, -89), Vector3(20, 0, -110), Vector3(62, 0, -91), Vector3(116, 0, -118), Vector3(121, 0, -49), Vector3(69, 0, 4), Vector3(128, 0, 53), Vector3(94, 0, 102), Vector3(59, 0, 123), Vector3(-3, 0, 113), Vector3(-83, 0, 100), Vector3(-127, 0, 72)]
	for stand in stands.size():
		var center := stands[stand]
		var grass: Array[Transform3D] = []
		for i in 20:
			var offset := Vector2.from_angle(i * 2.4) * _random.randf_range(5.0, 19.0)
			var p := center + Vector3(offset.x, 0, offset.y)
			if _distance_to_route(p) < 2.7 or absf(p.x + 45.0) < 6.0:
				continue
			if i < 12:
				_tree(p, (stand + i) % 3, "OuterTree%d_%d" % [stand, i])
			elif i < 17:
				_boulder(p, "OuterStone%d_%d" % [stand, i], _random.randf_range(0.7, 1.75))
			else:
				_fruit_bush(p, "OuterFruit%d_%d" % [stand, i], bush)
			for j in 5:
				var tuft_pos := WorldTerrain.snap(p + Vector3(_random.randf_range(-2.2, 2.2), 0, _random.randf_range(-2.2, 2.2)))
				grass.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU), tuft_pos))
		_add_multimesh("OuterGrass%d" % stand, tuft, grass, groundcover, false)
	_orchard(bush)
	_landmarks()
	_village()
	for i in 38:
		var x := -151.0 + i * 8.1
		var z := -141.0 + i * 7.6
		var dims := Vector3(6.5, _random.randf_range(3.2, 8.8), 6.1)
		if not _use_rocks:
			_rock_form(Vector3(x, 0, -147), dims, _rock_dark)
			_rock_form(Vector3(157, 0, z), dims, _rock)
			_rock_form(Vector3(-157, 0, z), dims, _rock_dark)
			_rock_form(Vector3(x, 0, 147), dims, _rock)
	if _use_rocks:
		_natural_border()


## Map edge as a ragged ridge instead of a straight wall: a tall back row of
## big rocks, a broken front row pushed in by varying amounts, low rubble and
## pines between them. Purely visual; the play bounds are enforced elsewhere.
func _natural_border() -> void:
	var sides := [
		[Vector3(-231, 0, -147), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(-231, 0, 147), Vector3(1, 0, 0), Vector3(0, 0, -1)],
		[Vector3(-237, 0, -141), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(157, 0, -141), Vector3(0, 0, 1), Vector3(-1, 0, 0)],
	]
	for side: Array in sides:
		var start: Vector3 = side[0]
		var along: Vector3 = side[1]
		var inward: Vector3 = side[2]
		var length := 382.0 if absf(along.x) > 0.5 else 288.0
		var t := 0.0
		while t < length:
			var base := start + along * t
			# Back ridge foothill crags sunk deep into the rising mountain slope.
			var back := Vector3(_rock_rng.randf_range(3.8, 5.8), _rock_rng.randf_range(2.6, 4.4), _rock_rng.randf_range(3.5, 5.2))
			var back_pos := WorldTerrain.snap(base + inward * _rock_rng.randf_range(1.5, 5.0), -back.y * 0.35)
			_rock_model(back_pos, back, _rock_dark, NAN, false)
			# Front row: medium rocks along mountain base.
			if _rock_rng.randf() < 0.75:
				var front := Vector3(_rock_rng.randf_range(2.6, 4.8), _rock_rng.randf_range(1.8, 3.2), _rock_rng.randf_range(2.5, 4.5))
				var front_pos := WorldTerrain.snap(base + inward * _rock_rng.randf_range(6.0, 11.0) + along * _rock_rng.randf_range(-2.0, 2.0), -front.y * 0.25)
				_rock_model(front_pos, front, _rock, NAN, false)
			# Rubble and the odd mossy stone at the foot.
			for k in _rock_rng.randi_range(1, 3):
				var small := Vector3.ONE * _rock_rng.randf_range(0.9, 2.0)
				small.y *= _rock_rng.randf_range(0.5, 0.9)
				var r_pos := WorldTerrain.snap(base + inward * _rock_rng.randf_range(8.5, 14.5) + along * _rock_rng.randf_range(-3.5, 3.5), -0.15)
				_rock_model(r_pos, small, _moss if k == 0 else _rock, NAN, false)
			t += _rock_rng.randf_range(6.5, 9.5)


## Fishing spots on the river and pond banks, a cooking spit by the camp fire,
## mushrooms in the woods and wild beehives on the meadows. Own RNG, so the
## rest of the map keeps its layout; names are stable for sync and saves.
func _food_places(wilds: Node) -> void:
	var river_z := [-118.0, -52.0, -22.0, 22.0, 62.0, 124.0]
	for i in river_z.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		_fishing_spot(Vector3(-45.0 + side * 5.5, 0, river_z[i]), Vector3(-side, 0, 0), "Fishing_%02d" % i)
	var pond := Vector3(105, 0, 52)
	for k in 3:
		var a := -PI * 0.5 + float(k) * 2.2
		var edge := Vector3(cos(a) * 8.6, 0, sin(a) * 8.1)
		_fishing_spot(pond + edge, -edge.normalized(), "Fishing_%02d" % (10 + k))
	var spit := CookingSpit.new()
	spit.name = "CampSpit"
	spit.position = Data.HEARTH_POS + Vector3(2.4, 0, 1.7)
	add_child(spit)
	if not Stylized.available():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 8812
	var mushrooms := 0
	var hives := 0
	var tries := 0
	while (mushrooms < 40 or hives < 12) and tries < 4000:
		tries += 1
		var p := Vector3(rng.randf_range(-226, 146), 0, rng.randf_range(-136, 136))
		if p.length() < 26.0 or not bool(wilds.call("is_free", p, 2.2)):
			continue
		var kind := str(wilds.call("biome", p))
		if kind == "forest" and mushrooms < 40:
			_food_node("mushroom", p, "Mushrooms_%02d" % mushrooms, rng)
			mushrooms += 1
		elif kind in ["meadow", "grass"] and hives < 12 and rng.randf() < 0.25:
			_food_node("honey", p, "Beehive_%02d" % hives, rng)
			hives += 1


func _fishing_spot(at: Vector3, toward_water: Vector3, node_name: String) -> void:
	at = WorldTerrain.snap(at)
	var spot := FishingSpot.new()
	spot.name = node_name
	spot.position = at
	spot.set("water_dir", toward_water.normalized())
	add_child(spot)


func _food_node(kind: String, at: Vector3, node_name: String, rng: RandomNumberGenerator) -> void:
	at = WorldTerrain.snap(at)
	var node := ResourceNode.new()
	node.name = node_name
	node.position = at
	node.rotation.y = rng.randf() * TAU
	add_child(node)
	var shape := CylinderShape3D.new()
	shape.radius = 0.12 if kind == "mushroom" else 0.3
	shape.height = 0.2 if kind == "mushroom" else 1.4
	node.setup(kind, null, null, shape, Vector3(0, shape.height * 0.5, 0), 1)
	var visual := node.get_node("Visual") as Node3D
	if kind == "mushroom":
		for k in rng.randi_range(3, 5):
			var m := MeshInstance3D.new()
			m.mesh = Stylized.mesh("Mushroom_Laetiporus" if k == 0 and rng.randf() < 0.4 else "Mushroom_Common", rng.randf_range(0.45, 0.75), false)
			m.position = Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
			m.rotation.y = rng.randf() * TAU
			visual.add_child(m)
		return
	# A wild hive on a stump: banded straw dome, dark entrance, a few bees.
	visual.scale = Vector3.ONE * 1.3
	LowPoly.loft(visual, _bark, [Vector4(0.0, 0.32, 0.32, 0), Vector4(0.62, 0.28, 0.28, 0)], 8)
	var straw := LowPoly.material("#d9a441")
	var band := LowPoly.material("#a8742c")
	var dome := LowPoly.group("Hive", visual, Vector3(0, 0.62, 0))
	LowPoly.loft(dome, straw, [Vector4(0.0, 0.3, 0.3, 0), Vector4(0.22, 0.34, 0.34, 0), Vector4(0.48, 0.26, 0.26, 0), Vector4(0.66, 0.1, 0.1, 0), Vector4(0.7, 0.01, 0.01, 0)], 9)
	for y: float in [0.16, 0.36, 0.55]:
		LowPoly.loft(dome, band, [Vector4(y, 0.345 - y * 0.25, 0.345 - y * 0.25, 0), Vector4(y + 0.04, 0.345 - y * 0.25, 0.345 - y * 0.25, 0)], 9)
	LowPoly.box(dome, LowPoly.material("#2a1d12"), Vector3(0.12, 0.08, 0.05), Vector3(0, 0.1, 0.31))
	var bee := LowPoly.material("#ffcf3a", 0.0, 0.4)
	for k in 3:
		var b := LowPoly.box(visual, bee, Vector3(0.05, 0.04, 0.07), Vector3(0, 1.1, 0))
		var orbit := b.create_tween().set_loops()
		var r := 0.55 + float(k) * 0.12
		for step in 6:
			var a := TAU * float(step) / 6.0 + float(k)
			orbit.tween_property(b, "position", Vector3(cos(a) * r, 0.95 + sin(a * 2.0) * 0.15, sin(a) * r), 0.22)


## West expansion: road from the old orchard to the village and the village.
func _village() -> void:
	var c := Data.VILLAGE_CENTER
	_trail(PackedVector3Array([
		Vector3(-110, 0.025, 3), Vector3(-124, 0.025, 9), Vector3(-141, 0.025, 6),
		Vector3(-158, 0.025, 1), Vector3(-171, 0.025, 4), c + Vector3(15, 0.025, 0),
	]))
	_trail(PackedVector3Array([c + Vector3(-12, 0.025, 1), c + Vector3(-24, 0.025, -2), Vector3(-228, 0.025, -6)]))
	# Village square: a broad, lens-shaped patch of trodden earth.
	_trail(PackedVector3Array([
		c + Vector3(-12, 0.024, 0.5), c + Vector3(-7, 0.024, 0), c + Vector3(-2, 0.024, -0.5),
		c + Vector3(3, 0.024, 0), c + Vector3(8, 0.024, 0.5), c + Vector3(13, 0.024, 0),
	]), PackedFloat32Array([2.0, 6.0, 8.2, 8.4, 6.5, 2.0]))
	if not Village.available():
		return
	var village := Village.new()
	village.name = "Village"
	village.position = c
	add_child(village)
	_sign(c + Vector3(19, 0, -3.2), "Vila do Ermo / Ermo Village")
	_sign(Vector3(-114, 0, 7.5), "Vila do Ermo → / Ermo Village →")
	for at: Vector3 in [Vector3(16, 0, 3.2), Vector3(-6, 0, 6.5), Vector3(6, 0, -6.5), Vector3(-7, 0, -6.2)]:
		_lantern(c + at)


func _distance_to_route(at: Vector3) -> float:
	var best := INF
	var point := Vector2(at.x, at.z)
	for trail in _routes:
		for i in range(1, trail.size()):
			var a := Vector2(trail[i - 1].x, trail[i - 1].z)
			var b := Vector2(trail[i].x, trail[i].z)
			best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)))
	return best


func _orchard(bush: Mesh) -> void:
	for i in 12:
		var x := -116.0 + float(i % 4) * 4.8
		var z := -3.0 + floorf(float(i) / 4.0) * 5.4
		var pos := Vector3(x, 0, z)
		_fruit_bush(pos, "OrchardFruit%d" % i, bush)
		if i % 3 != 1:
			_tree(pos + Vector3(-2.3, 0, -1.8), 0, "OrchardTree%d" % i, _random.randf_range(0.74, 0.98))
	var post_mat := LowPoly.material("#614636")
	var rail_mat := LowPoly.material("#866349")
	for line_z: float in [-8.3, 14.0]:
		for i in 9:
			if i in [3, 6]:
				continue
			var x := -120.0 + i * 3.18
			LowPoly.box(self, post_mat, Vector3(0.22, 1.12, 0.23), Vector3(x, 0.54, line_z))
			if i in [2, 5, 8]:
				continue
			for h: float in [0.34, 0.72]:
				LowPoly.box(self, rail_mat, Vector3(3.28, 0.12, 0.13), Vector3(x + 1.59, h, line_z), Vector3(0, 0, -4.0 if i == 4 else 0.0))
			_collision(Vector3(x + 1.59, 0.37, line_z), Vector3(3.22, 0.74, 0.25))
	_sign(Vector3(-97, 0, 6), "Pomar Velho / Old Orchard")
	_lantern(Vector3(-110, 0, 10))
	_lantern(Vector3(-99, 0, 12.5))


func _landmarks() -> void:
	var ruins := WorldTerrain.snap(Vector3(28, 0, 107))
	_waystone_ruin(ruins)
	var sanctuary := Waystone.new()
	sanctuary.name = "Waystone"
	sanctuary.position = Data.WAYSTONE_CENTER
	add_child(sanctuary)
	_trail(PackedVector3Array([
		Vector3(26.6, 0.026, 104.7), Vector3(28, 0.026, 109.2), Vector3(28, 0.026, 113.5),
	]))
	var grove: Array[Vector2] = [
		Vector2(-15.2, -3.7), Vector2(-14.0, 0.5), Vector2(-15.8, 5.6), Vector2(-11.9, 10.8),
		Vector2(-6.1, 13.5), Vector2(-1.2, 14.6), Vector2(3.7, 13.4), Vector2(9.0, 13.1),
		Vector2(12.4, 10.6), Vector2(15.5, 7.6), Vector2(15.7, 3.8), Vector2(13.6, -7.5),
	]
	for i in grove.size():
		var edge := grove[i]
		_tree(Data.WAYSTONE_CENTER + Vector3(edge.x, 0, edge.y), i % 3, "WaystoneGrove%d" % i, lerpf(0.88, 1.22, fposmod(i * 0.63, 1.0)))
	_deposit("crystal", Data.WAYSTONE_CENTER + Vector3(7.5, 0, -6.4), 30)
	_waystone_undergrowth()
	_sign(ruins + Vector3(1.7, 0, -8), "Ruínas do Marco / Waystone Ruins")
	var pond := Vector3(105, 0, 52)
	_water("PondSurface", pond + Vector3.UP * 0.046, Vector2(15.6, 14.6), Vector2(7.48, 6.95), 0.22)
	var pond_shape := CylinderShape3D.new()
	pond_shape.radius = 6.8
	pond_shape.height = 2.35
	var pond_body := StaticBody3D.new()
	pond_body.collision_mask = 0
	pond_body.position = pond + Vector3.UP * 0.75
	var pool := CollisionShape3D.new()
	pool.shape = pond_shape
	pond_body.add_child(pool)
	add_child(pond_body)
	for i in 14:
		var angle := i * TAU / 14.0
		var edge := pond + Vector3(cos(angle) * 8.5, 0, sin(angle) * 8.0)
		if i % 3 == 0:
			_boulder(edge, "PondStone%d" % i, 0.92)
		else:
			_reeds(edge, 40 + i)
	_sign(pond + Vector3(-11, 0, 3.4), "Lagoa das Junças / Sedge Pond")
	var lookout := WorldTerrain.snap(Vector3(105, 0, -92))
	for i in 3:
		var height := 0.68 * (i + 1)
		var top := lookout + Vector3(i * 2.1, height * 0.5, 0)
		var shape := Vector3(2.05, height, 3.8 + i * 0.7)
		LowPoly.box(self, _cave_rock, shape, top)
		_collision(top, shape)
	_lantern(lookout + Vector3(4.2, 2.04, -1.25), false)
	_deposit("copper", lookout + Vector3(-7.5, 0, -4.0), 30)
	_deposit("iron", lookout + Vector3(4.2, 2.04, 0.3), 30, false)
	_sign(lookout + Vector3(-4, 0, 2), "Mirante da Vigia / Ridge Lookout")


func _builder_lookout() -> void:
	var at := WorldTerrain.snap(Data.BUILDER_LOOKOUT)
	var height := Data.RAMP_HEIGHT
	# Taller than a full jump. The open southern edge accepts a player-built
	# ramp; the reward is visible from the approach before solving the climb.
	var platform := Vector3(5, height, 5)
	LowPoly.box(self, _rock_dark, platform - Vector3(0, 0.08, 0), at + Vector3.UP * (height - 0.08) * 0.5)
	_collision(at + Vector3.UP * height * 0.5, platform)
	LowPoly.box(self, _moss, Vector3(4.9, 0.04, 4.9), at + Vector3.UP * (height - 0.06))
	# Weathered masonry courses and paving make this read as a ruined lookout.
	for row in 4:
		for column in 5:
			var tone := _rock if (row + column) % 3 == 0 else _rock_dark
			var offset := -2.0 + column
			for side: float in [-1.0, 1.0]:
				LowPoly.box(self, tone, Vector3(0.96, 0.74, 0.06), at + Vector3(offset, 0.4 + row * 0.8, side * 2.48))
				LowPoly.box(self, tone, Vector3(0.06, 0.74, 0.96), at + Vector3(side * 2.48, 0.4 + row * 0.8, offset))
	for x in 3:
		for z in 3:
			LowPoly.box(self, _rock if (x + z) % 2 == 0 else _rock_dark, Vector3(1.55, 0.04, 1.55), at + Vector3(-1.6 + x * 1.6, height - 0.02, -1.6 + z * 1.6))
	for x: float in [-2.2, 2.2]:
		LowPoly.box(self, _rock, Vector3(0.48, 1.2, 0.48), at + Vector3(x, height + 0.6, -2.1))
	_lantern(at + Vector3(-1.8, height, 0), false)
	var cache := preload("res://scripts/world/lookout_cache.gd").new()
	cache.name = "BuilderLookoutCache"
	cache.position = at + Vector3(0, height, -0.4)
	cache.harvest_yield = 6
	add_child(cache)
	cache.setup("essence", null, null, null, Vector3.ZERO, 1)
	preload("res://scripts/world/structure_models.gd").build("chest", cache.get_node("Visual"), {}, false)
	LowPoly.box(cache.get_node("Visual"), LowPoly.material("#e6c575", 0, 1.2), Vector3(0.16, 0.16, 0.08), Vector3(0, 0.48, 0.43))
	_sign(at + Vector3(-3.5, 0, 6.5), "Mirante do Construtor / Builder's Lookout")
	_sign(at + Vector3(3.2, 0, 6.5), "B: rampa · R: girar · suba até o baú / B: ramp · R: rotate · climb to the cache")
	_trail(PackedVector3Array([Vector3(10, 0.026, 26), at + Vector3(-8, 0.026, 9), at + Vector3(0, 0.026, 9)]))
	# Salvage hints at the solution and supplies exactly one ramp without a station.
	var supplies := ResourceNode.new()
	supplies.name = "LookoutTimber"
	supplies.position = at + Vector3(-4.5, 0, 9)
	supplies.fallen = true
	supplies.interaction_label = "Recolher madeira · B, 9: rampa · R: girar / Gather timber · B, 9: ramp · R: rotate"
	add_child(supplies)
	supplies.setup("wood", null, null, null, Vector3.ZERO, 4)
	for i in 3:
		LowPoly.box(supplies.get_node("Visual"), _bridge_wood, Vector3(1.8, 0.16, 0.22), Vector3(0, 0.1 + i * 0.14, i * 0.12), Vector3(0, i * 12, 0))
	_boulder(at + Vector3(4.5, 0, 9), "LookoutStone", 0.7)


func _water(surface_name: String, at: Vector3, dimensions: Vector2, radii: Vector2, current: float) -> void:
	# Dark wet riverbed beneath the water surface so shallow refraction has depth.
	var bed_mesh: Mesh
	if radii.y > 0.0:
		# A round pond gets a round bed, so no dark corners show past the shore.
		var disc := CylinderMesh.new()
		disc.top_radius = radii.x + 0.15
		disc.bottom_radius = radii.x + 0.15
		disc.height = 0.02
		disc.radial_segments = 40
		bed_mesh = disc
	else:
		var plane := PlaneMesh.new()
		plane.size = dimensions * Vector2(0.96, 1.0)
		bed_mesh = plane
	var bed := MeshInstance3D.new()
	bed.name = surface_name + "Bed"
	bed.position = at - Vector3(0, 0.14, 0)
	bed.mesh = bed_mesh
	if radii.y > 0.0:
		bed.scale = Vector3(1.0, 1.0, (radii.y + 0.15) / (radii.x + 0.15))
	bed.material_override = LowPoly.material("#253632")
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bed)

	var mesh := PlaneMesh.new()
	mesh.size = dimensions
	mesh.subdivide_width = clampi(int(dimensions.x * 2.0), 8, 28)
	mesh.subdivide_depth = clampi(int(dimensions.y * 0.45), 12, 96)
	var material := ShaderMaterial.new()
	material.shader = WATER
	material.set_shader_parameter("water_center", Vector2(at.x, at.z))
	material.set_shader_parameter("water_radii", radii)
	material.set_shader_parameter("current", current)
	var surface := MeshInstance3D.new()
	surface.name = surface_name
	surface.position = at
	surface.mesh = mesh
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)


func _waystone_ruin(center: Vector3) -> void:
	var dressed := LowPoly.material("#797780")
	var pale := LowPoly.material("#8d8983")
	var rune := LowPoly.material("#719a9c", 0.06, 0.28)
	for row in 10:
		for col in 9:
			if _random.randf() < 0.33:
				continue
			var p := center + Vector3((col - 4) * 0.91, 0.038, (row - 4) * 1.03)
			var mat := _rock if (row + col) % 5 == 0 else dressed
			LowPoly.box(self, mat, Vector3(0.87, 0.043, 0.98), p, Vector3(0, _random.randf_range(-3.0, 3.0), 0))
	for side: float in [-1.0, 1.0]:
		var foot := center + Vector3(side * 2.15, 0, 2.2)
		LowPoly.box(self, _rock_dark, Vector3(1.88, 0.24, 1.35), foot + Vector3.UP * 0.12)
		for row in 7:
			for col in 2:
				var offset := (float(col) - 0.5) * 0.71 + 0.11 * side * sin(row * 2.3)
				var p := foot + Vector3(offset, 0.42 + row * 0.45, cos(row * 1.9) * 0.055)
				LowPoly.box(self, pale if (row + col) % 4 == 0 else dressed, Vector3(0.69, 0.42, 1.0), p)
		_collision(foot + Vector3.UP * 1.6, Vector3(1.49, 3.2, 1.02))
		for i in 3:
			var wedge := foot + Vector3(-side * (0.42 + i * 0.58), 3.25 + i * 0.22, 0)
			LowPoly.box(self, pale if i == 2 else dressed, Vector3(0.71, 0.54, 1.08), wedge, Vector3(0, 0, -side * (11.0 + i * 9.0)))
		var edge := center + Vector3(side * 5.3, 0, 3.5)
		for row in 4:
			for i in range(-2, 2 - row / 2):
				LowPoly.box(self, _moss if (i + row) % 3 == 0 else dressed, Vector3(0.98, 0.37, 0.9), edge + Vector3(0.1 * sin(row * 1.4), 0.20 + row * 0.40, i * 1.02 + float(row % 2) * 0.36))
		_collision(edge + Vector3(0, 0.65, -0.45), Vector3(0.9, 1.28, 3.3))
		for i in 5:
			var rubble := edge + Vector3(side * (0.7 + i * 0.49), 0, -1.7 + i * 0.92)
			_boulder(rubble, "RuinRubble%d_%d" % [int(side), i], _random.randf_range(0.24, 0.57))
	LowPoly.box(self, _rock_dark, Vector3(0.9, 0.65, 1.12), center + Vector3(0, 3.84, 2.2), Vector3(0, 0, 4))
	LowPoly.box(self, rune, Vector3(0.26, 0.26, 0.045), center + Vector3(0.03, 3.88, 2.78), Vector3(0, 0, 45))
	_lantern(center + Vector3(3.25, 0, 3.4))
	_lantern(center + Vector3(-3.8, 0, 0.2))
	for i in 7:
		var angle := i * TAU / 7.0 + 0.8
		var at := center + Vector3(cos(angle) * 13.7, 0, sin(angle) * 10.4)
		var court := at - Data.WAYSTONE_CENTER
		if _distance_to_route(at) > 2.75:
			var stature := _random.randf_range(0.89, 1.20)
			if absf(court.x) > 11.4 or absf(court.z) > 10.3:
				_tree(at, 1 + i % 2, "RuinPine%d" % i, stature)


func _waystone_undergrowth() -> void:
	var plant_mat := _ground_foliage_mat(0.065, 0.42)
	var grass: Array[Transform3D] = []
	var ferns: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	var random := RandomNumberGenerator.new()
	random.seed = 863926
	for side: float in [-1.0, 1.0]:
		for i in 55:
			var z := random.randf_range(-7.8, 10.9)
			var x := side * random.randf_range(9.35, 13.8)
			var at := WorldTerrain.snap(Data.WAYSTONE_CENTER + Vector3(x, 0, z), 0.038)
			if _distance_to_route(at) < 1.25:
				continue
			var size := random.randf_range(0.65, 1.42)
			var transform := Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size), at)
			grass.append(transform)
			if i % 3 == 0:
				ferns.append(transform)
			elif i % 7 == 0:
				flowers.append(transform)
	if _use_kenney:
		_add_multimesh("WaystoneGrass", _nature.get_mesh("grass_large.glb", 1.55, "ground", 0.065, 0.42), grass, null, false)
		_add_multimesh("WaystoneFerns", _nature.get_mesh("grass_leafsLarge.glb", 1.75, "ground", 0.070, 0.44), ferns, null, false)
		_add_multimesh("WaystoneFlowers", _nature.get_mesh("flower_yellowA.glb", 2.1, "ground", 0.065, 0.42), flowers, null, false)
	else:
		_add_multimesh("WaystoneGrass", _make_grass_mesh(), grass, plant_mat, false)
		_add_multimesh("WaystoneFerns", _make_fern_mesh(), ferns, plant_mat, false)
		_add_multimesh("WaystoneFlowers", _make_flower_mesh(), flowers, plant_mat, false)


func _reeds(at: Vector3, index: int) -> void:
	at = WorldTerrain.snap(at)
	var patch := ResourceNode.new()
	patch.name = "Reeds_%02d" % index
	patch.position = at
	add_child(patch)
	var shape := CylinderShape3D.new()
	shape.radius = 0.1
	shape.height = 0.1
	patch.setup("fiber", null, null, shape, Vector3(0, 0.05, 0), 2)
	var visual := patch.get_node("Visual") as Node3D
	var blade := LowPoly.material("#82934b")
	for i in 8:
		var tip := Vector3(cos(i * 2.12) * 0.23, _random.randf_range(0.32, 0.72), sin(i * 2.12) * 0.23)
		LowPoly.limb(visual, blade, tip * Vector3(0.4, 0, 0.4), tip, 0.044, 0.005, 3)
		if i % 3 == 0:
			LowPoly.limb(visual, _bark, tip * 0.73, tip + Vector3.UP * 0.09, 0.027, 0.024, 5)


func _deposit(resource: String, at: Vector3, index: int, snap_ground := true) -> void:
	if snap_ground:
		at = WorldTerrain.snap(at, -0.04)
	var node := ResourceNode.new()
	node.name = "%s_%02d" % [resource.capitalize(), index]
	node.position = at
	add_child(node)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 0.66, 1.05)
	node.setup(resource, _stone_mesh, null if _use_rocks else _foliage, shape, Vector3(0, 0.33, 0), 5)
	if resource == "stone":
		return
	var visual := node.get_node("Visual") as Node3D
	var ore := LowPoly.material(Data.RESOURCES[resource]["color"], 0.18, 0.28 if resource == "crystal" else 0.06)
	for i in 5:
		var x := cos(i * 2.4) * 0.54
		var z := sin(i * 2.4) * 0.34
		var height := _random.randf_range(0.40, 0.72) if resource == "crystal" else _random.randf_range(0.16, 0.28)
		var bead := LowPoly.loft(visual, ore, [Vector4(0, 0.14, 0.12, 0), Vector4(height * 0.7, 0.17, 0.14, 0), Vector4(height, 0.015, 0.015, 0)], 5)
		bead.position = Vector3(x, 0.36, z)
		bead.rotation.z = x * 0.5


func _rock_form(at: Vector3, dimensions: Vector3, mat: Material, solid := false) -> void:
	at = WorldTerrain.snap(at)
	if _use_rocks:
		# The rock model carries its own hull; cave walls marked solid also
		# keep their old box, so the galleries stay sealed between rocks.
		_rock_model(at, dimensions, mat, NAN, false)
		if solid:
			_collision(at + Vector3(0, 1.0, 0), Vector3(dimensions.x * 0.89, 2.0, dimensions.z * 0.94))
		return
	var mesh := LowPoly.loft(self, mat, [Vector4(0, 0.88, 0.88, 0), Vector4(0.34, 1, 1, 0), Vector4(0.82, 0.77, 0.69, 0.07), Vector4(1.0, 0.3, 0.46, 0.13)], 6, _random.randf_range(-PI, PI))
	mesh.position = at
	mesh.scale = dimensions * Vector3(0.5, 1.0, 0.5)
	_collision(at + Vector3(0, dimensions.y * 0.5, 0), Vector3(dimensions.x * 0.89, dimensions.y, dimensions.z * 0.94))


## Quaternius rock standing in for an old lofted rock form. The legacy
## material picks the variant: cave materials keep the see-through fade,
## dark ones are shaded, moss ones are greener.
func _rock_model(at: Vector3, dimensions: Vector3, mat: Material, yaw := NAN, snap_ground := true) -> void:
	if snap_ground:
		at = WorldTerrain.snap(at)
	var fade := mat == _cave_rock or mat == _cave_shadow
	var tint := Color("#d8d0bf")
	if mat == _rock_dark or mat == _cave_shadow:
		tint = Color("#a69f92")
	elif mat == _moss:
		tint = Color("#b9c39a")
	# One unit mesh per variant/look, stretched by the node: few shared meshes.
	var variant := _rock_rng.randi_range(0, 2)
	var visual := MeshInstance3D.new()
	visual.mesh = Stylized.rock(variant, Vector3.ONE, fade, tint)
	visual.position = at + Vector3(0, -0.12, 0)
	var spin := _rock_rng.randf() * TAU
	visual.rotation.y = spin if is_nan(yaw) else yaw
	visual.scale = dimensions * Vector3(1.08, 1.0, 1.08)
	add_child(visual)
	_rock_body(visual)


## A rock you can see is a rock you bump into: heroes, enemies, arrows and
## spells stop at a convex hull of the very mesh that is drawn, scaled like it.
func _rock_body(visual: MeshInstance3D) -> void:
	if visual.mesh == null:
		return
	var hull: PackedVector3Array = _rock_hulls.get(visual.mesh, PackedVector3Array())
	if hull.is_empty():
		var convex := visual.mesh.create_convex_shape(true, true) as ConvexPolygonShape3D
		if convex == null:
			return
		hull = convex.points
		_rock_hulls[visual.mesh] = hull
	var scaled := PackedVector3Array()
	scaled.resize(hull.size())
	for i in hull.size():
		scaled[i] = hull[i] * visual.scale
	var shape := ConvexPolygonShape3D.new()
	shape.points = scaled
	var col := CollisionShape3D.new()
	col.shape = shape
	var body := StaticBody3D.new()
	body.name = "RockBody"
	body.set_meta("rock", true)
	body.collision_mask = 0
	body.position = visual.position
	body.rotation = visual.rotation
	body.add_child(col)
	add_child(body)


func _fade_material(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FOLIAGE
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("fade_radius", 2.45)
	mat.set_shader_parameter("fade_strength", 1.0)
	return mat


func _collision(at: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.collision_mask = 0
	body.position = at
	body.add_child(collision)
	add_child(body)


## A good building spot, marked like a surveyed plot: a loose ring of field
## stones and two stakes with a red ribbon (it used to be a flat polygon).
func _plot_patch(at: Vector3, dimensions: Vector3) -> void:
	var stone := LowPoly.material("#8a8c90")
	var ribbon := LowPoly.material("#c4473b")
	# Own generator: the frontier's shared one must keep its sequence, or
	# every tree and vein placed after this would move.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 131.0 + at.z * 7.0)
	for i in 11:
		var angle := float(i) / 11.0 * TAU + rng.randf_range(-0.12, 0.12)
		var edge := at + Vector3(cos(angle) * dimensions.x * 0.5, 0.04, sin(angle) * dimensions.z * 0.5)
		var size := rng.randf_range(0.16, 0.3)
		LowPoly.box(self, stone, Vector3(size * 1.3, size * 0.6, size), edge, Vector3(0, rng.randf() * 90.0, rng.randf_range(-8, 8)))
	for side: float in [-1.0, 1.0]:
		var stake := at + Vector3(side * dimensions.x * 0.5, 0, -dimensions.z * 0.18 * side)
		LowPoly.box(self, _bark, Vector3(0.08, 0.8, 0.08), stake + Vector3(0, 0.4, 0), Vector3(0, 0, side * 6.0))
		LowPoly.box(self, ribbon, Vector3(0.1, 0.06, 0.1), stake + Vector3(0, 0.7, 0))
		LowPoly.box(self, ribbon, Vector3(0.03, 0.2, 0.04), stake + Vector3(0.05, 0.6, 0.02), Vector3(0, 0, 18))


func _lantern(at: Vector3, snap_ground := true) -> void:
	if snap_ground:
		at = WorldTerrain.snap(at)
	LowPoly.box(self, _bark, Vector3(0.13, 1.4, 0.13), at + Vector3(0, 0.7, 0))
	LowPoly.box(self, LowPoly.material("#ffbc66", 0.0, 0.9), Vector3(0.23, 0.28, 0.23), at + Vector3(0, 1.4, 0))
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, 1.45, 0)
	light.light_color = Color("#ffad6a")
	light.light_energy = 1.65
	light.omni_range = 6.8
	add_child(light)
	_lanterns.append(light)


func set_night(amount: float) -> void:
	var wilds := get_node_or_null("Wilds")
	if wilds != null:
		wilds.call("set_night", amount)
	for lamp in _lanterns:
		var cave := lamp.position.z < -23.5 and lamp.position.z >= -50.0 and lamp.position.x > 30.0 and lamp.position.x < 48.0
		lamp.light_energy = lerpf(1.12 if cave else 0.34, 1.85, amount)


func _sign(at: Vector3, title: String) -> void:
	at = WorldTerrain.snap(at)
	LowPoly.box(self, _bark, Vector3(0.15, 1.1, 0.16), at + Vector3(0, 0.55, 0))
	LowPoly.box(self, _bark, Vector3(1.36, 0.34, 0.12), at + Vector3(0, 1.02, 0))
	var label := Label3D.new()
	label.text = title
	label.position = at + Vector3(0, 1.38, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0034
	label.font_size = 32
	label.modulate = Color("#f5d99d")
	add_child(label)


## Batched MultiMesh ground cover across the open frontier (no collisions, 4 draw calls).
func _scatter_foliage(meshes: MeshBuilder) -> void:
	var tufts: Array[Transform3D] = []
	var ferns: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var plots: Array[Vector3] = [
		Vector3(-33, 0, -7), Vector3(-58, 0, 16), Vector3(22, 0, -14), Vector3(13.2, 0, 33.7),
	]
	var step := 3.4
	var x := -60.0
	while x <= 60.0:
		var z := -60.0
		while z <= 60.0:
			var px := x + _random.randf_range(-1.4, 1.4)
			var pz := z + _random.randf_range(-1.4, 1.4)
			z += step
			# Keep clearing, river bed, and rocky cave interior clear.
			if maxf(absf(px), absf(pz)) < 17.5:
				continue
			if px > -51.5 and px < -38.5:
				continue
			if px > 27.5 and px < 50.5 and pz > -50.5 and pz < -23.0:
				continue
			var on_plot := false
			for plot in plots:
				if absf(px - plot.x) < 4.6 and absf(pz - plot.z) < 4.2:
					on_plot = true
					break
			if on_plot:
				continue
			var roll := _random.randf()
			if roll < 0.42:
				for k in _random.randi_range(2, 5):
					var s := _random.randf_range(0.85, 1.45)
					var gx := px + _random.randf_range(-0.9, 0.9)
					var gz := pz + _random.randf_range(-0.9, 0.9)
					var gy := WorldTerrain.height_at(gx, gz)
					if WorldTerrain.slope_deg(gx, gz) <= 36.0 and gy >= -0.05:
						tufts.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(s, s * _random.randf_range(0.85, 1.3), s)), Vector3(gx, gy, gz)))
				if _random.randf() < 0.35:
					var fs := _random.randf_range(0.9, 1.35)
					var fy0 := WorldTerrain.height_at(px, pz)
					if WorldTerrain.slope_deg(px, pz) <= 36.0 and fy0 >= -0.05:
						flowers.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * fs), Vector3(px, fy0, pz)))
			elif roll < 0.64:
				for k in _random.randi_range(1, 2):
					var s := _random.randf_range(0.85, 1.4)
					var fx := px + _random.randf_range(-0.6, 0.6)
					var fz := pz + _random.randf_range(-0.6, 0.6)
					var fy := WorldTerrain.height_at(fx, fz)
					if WorldTerrain.slope_deg(fx, fz) <= 36.0 and fy >= -0.05:
						ferns.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * s), Vector3(fx, fy, fz)))
			elif roll < 0.74:
				var s := _random.randf_range(0.68, 1.22)
				var sy := WorldTerrain.height_at(px, pz)
				if WorldTerrain.slope_deg(px, pz) <= 32.0 and sy >= -0.05:
					shrubs.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * s), Vector3(px, sy, pz)))
		x += step

	if _use_kenney:
		_add_multimesh("FrontierGrass", _nature.get_mesh("grass_large.glb", 1.65, "ground", 0.070, 0.44), tufts, null, false)
		_add_multimesh("FrontierFerns", _nature.get_mesh("grass_leafsLarge.glb", 1.85, "ground", 0.072, 0.46), ferns, null, false)
		_add_multimesh("FrontierFlowers", _nature.get_mesh("flower_yellowA.glb", 2.15, "ground", 0.065, 0.42), flowers, null, false)
		_add_multimesh("FrontierShrubs", _nature.get_mesh("plant_bushDetailed.glb", 2.05, "ground", 0.045, 0.32), shrubs, null, true)
	else:
		var veg_mat := _ground_foliage_mat(0.070, 0.44)
		_add_multimesh("FrontierGrass", _make_grass_mesh(), tufts, veg_mat, false)
		_add_multimesh("FrontierFerns", _make_fern_mesh(), ferns, veg_mat, false)
		_add_multimesh("FrontierFlowers", _make_flower_mesh(), flowers, veg_mat, false)
		var shrub_mat := _ground_foliage_mat(0.045, 0.30)
		_add_multimesh("FrontierShrubs", meshes.build(&"Shrub", 9123, Color("#466e36")), shrubs, shrub_mat, true)


func _ground_foliage_mat(wind: float, bend: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_FOLIAGE
	mat.set_shader_parameter("wind_strength", wind)
	mat.set_shader_parameter("bend_strength", bend)
	return mat


func _add_multimesh(node_name: String, mesh: Mesh, frames: Array[Transform3D], mat: Material, shadows: bool) -> void:
	# Wider curved clumps must leave the full path walkable and readable.
	if "Grass" in node_name or "Fern" in node_name or "Shrub" in node_name or "Flower" in node_name:
		frames = frames.filter(func(frame: Transform3D) -> bool: return _distance_to_route(frame.origin) > 2.55)
	if frames.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = frames.size()
	for i in frames.size():
		mm.set_instance_transform(i, frames[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _make_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_col := Color("#3d682b")
	var tip_col := Color("#9bb356")
	for i in 5:
		var a := TAU * i / 5.0 + 0.35
		var lean := Vector3(sin(a), 0, cos(a)) * 0.14
		var side := Vector3(cos(a), 0, -sin(a)) * 0.05
		var h := 0.36 + 0.11 * float(i % 3)
		st.set_normal(Vector3.UP)
		st.set_color(base_col)
		st.add_vertex(lean * 0.28 - side)
		st.set_color(base_col)
		st.add_vertex(lean * 0.28 + side)
		st.set_color(tip_col)
		st.add_vertex(lean + Vector3(0, h, 0))
	return st.commit()


func _make_fern_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_a := Color("#345c26")
	var col_b := Color("#669444")
	for i in 6:
		var a := TAU * i / 6.0
		var dir := Vector3(sin(a), 0, cos(a))
		var side := Vector3(cos(a), 0, -sin(a))
		var mid := dir * 0.32 + Vector3(0, 0.34, 0)
		var tip := dir * 0.62 + Vector3(0, 0.16, 0)
		for tri: Array in [
			[Vector3.ZERO, col_a, mid - side * 0.10, col_b, mid + side * 0.10, col_b],
			[mid - side * 0.10, col_b, tip, col_b.lightened(0.15), mid + side * 0.10, col_b],
		]:
			st.set_normal(Vector3.UP)
			st.set_color(tri[1]); st.add_vertex(tri[0])
			st.set_color(tri[3]); st.add_vertex(tri[2])
			st.set_color(tri[5]); st.add_vertex(tri[4])
	return st.commit()


func _make_flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := Color("#467532")
	var petal := Color("#f3d262")
	st.set_normal(Vector3.UP)
	for v: Vector3 in [Vector3(-0.018, 0, 0), Vector3(0.018, 0, 0), Vector3(0, 0.32, 0)]:
		st.set_color(stem); st.add_vertex(v)
	var c := Vector3(0, 0.32, 0)
	for i in 5:
		var a0 := TAU * i / 5.0
		var a1 := a0 + TAU / 10.0
		var a2 := a0 + TAU / 5.0
		for v: Vector3 in [c, c + Vector3(sin(a0), 0, cos(a0)) * 0.04, c + Vector3(sin(a1), 0.012, cos(a1)) * 0.095]:
			st.set_color(petal); st.add_vertex(v)
		for v: Vector3 in [c, c + Vector3(sin(a1), 0.012, cos(a1)) * 0.095, c + Vector3(sin(a2), 0, cos(a2)) * 0.04]:
			st.set_color(petal); st.add_vertex(v)
	return st.commit()


## Rock crags, carved rest-ledge stones, and summit cairns for future climbing plateaus.
func _climbing_landmarks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40917
	var cairn_rune := LowPoly.material("#69c7c2", 0.08, 0.55)
	var cliff_mat := _rock_dark
	for idx in WorldTerrain.CLIMB_FORMATIONS.size():
		var f: Dictionary = WorldTerrain.CLIMB_FORMATIONS[idx]
		var center2: Vector2 = f["center"]
		var summit := Vector3(center2.x, float(f["summit_h"]), center2.y)
		for k in 8:
			var ang := float(k) * TAU / 8.0 + rng.randf_range(-0.18, 0.18)
			var base_r := lerpf(float(f["shelf_top"]), float(f["shelf_base"]), 0.62)
			var bx := center2.x + cos(ang) * base_r
			var bz := center2.y + sin(ang) * base_r
			_rock_model(Vector3(bx, 0, bz), Vector3(rng.randf_range(2.6, 3.8), rng.randf_range(1.6, 2.6), rng.randf_range(2.4, 3.4)), cliff_mat, ang)
		for k in 6:
			var ang := float(k) * TAU / 6.0 + 0.35 + rng.randf_range(-0.15, 0.15)
			var ledge_r := lerpf(float(f["summit_top"]), float(f["summit_base"]), 0.55)
			var lx := center2.x + cos(ang) * ledge_r
			var lz := center2.y + sin(ang) * ledge_r
			_rock_model(Vector3(lx, float(f["shelf_h"]), lz), Vector3(rng.randf_range(2.0, 3.0), rng.randf_range(1.8, 2.7), rng.randf_range(2.0, 2.8)), _rock, ang, false)
		LowPoly.box(self, cliff_mat, Vector3(1.1, 0.42, 1.1), summit + Vector3(0, 0.21, 0))
		LowPoly.box(self, _rock, Vector3(0.68, 1.35, 0.68), summit + Vector3(0, 1.05, 0), Vector3(0, idx * 22.0, 0))
		_collision(summit + Vector3(0, 0.85, 0), Vector3(1.1, 1.7, 1.1))
		LowPoly.box(self, cairn_rune, Vector3(0.24, 0.24, 0.72), summit + Vector3(0, 1.28, 0), Vector3(0, idx * 22.0, 45))
		var deposit_kind := "crystal" if idx % 2 == 0 else "iron"
		_deposit(deposit_kind, summit + Vector3(1.9, 0.0, 1.2), 40 + idx, false)
		var foot := WorldTerrain.snap(Vector3(center2.x, 0.0, center2.y + float(f["shelf_base"]) + 1.8))
		_sign(foot, "%s (Escalada em breve) / %s (Climbing soon)" % [f["name_pt"], f["name_en"]])
