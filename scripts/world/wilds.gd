extends Node3D
## Decorative nature over the whole map, so no part of it reads as an empty
## green plane. Three noise fields split the land into forest, flower meadow,
## open grass and rocky ground; river and pond banks get reeds, cattails,
## stones and lily pads. Nothing here is harvestable or networked: a fixed
## seed gives every peer the same picture, and saves are untouched.
##
## Everything is batched into MultiMesh chunks (CHUNK metres) that the
## renderer culls by distance, so the cost stays near the camera.
## Trees and boulders get static colliders; grass, flowers and pebbles not.

const Data = preload("res://scripts/game/game_data.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const MeshBuilder = preload("res://scripts/world/woodland_meshes.gd")
const WildPlaces = preload("res://scripts/world/wild_places.gd")
const AmbientLife = preload("res://scripts/world/ambient_life.gd")
const MeadowMesh = preload("res://scripts/world/meadow_mesh.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const FOLIAGE = preload("res://shaders/foliage_fade.gdshader")
const GROUND_FOLIAGE = preload("res://shaders/ground_foliage.gdshader")

const SEED := 90317
const CHUNK := 28.0
const HALF := Vector2(148.0, 138.0)
## West edge of decoration (the village strip reaches the world wall at -240).
const WEST_X := -228.0
const GRASS_RANGE := 44.0
const SMALL_RANGE := 48.0
const TREE_RANGE := 110.0
const RIVER_X := -45.0
const POND := Vector3(105, 0, 52)

## Kept clear: camp, landmarks, rift and encounter spots (centre, radius).
var _clear: Array[Vector4] = []
var _rng := RandomNumberGenerator.new()
var _forest := FastNoiseLite.new()
var _meadow := FastNoiseLite.new()
var _rocky := FastNoiseLite.new()
var _route_distance: Callable
## kind -> {Vector2i chunk -> Array[Transform3D]}
var _batches := {}
var _meshes := {}
var _materials := {}
var _shadows := {}
var _ranges := {}
var _colliders := {}

## Places for the ambient life (AmbientLife reads these).
var meadow_spots: Array[Vector3] = []
var water_spots: Array[Vector3] = []
## [kind, position] of each little place actually built.
var places: Array = []
var _life: Node3D
## Vector2i chunk -> MultiMeshInstance3D list and CollisionShape3D list, so
## decoration can be cleared from under a new building.
var _chunk_instances := {}
var _chunk_colliders := {}


func setup(route_distance: Callable) -> void:
	_route_distance = route_distance


func _ready() -> void:
	add_to_group("wilds")
	_rng.seed = SEED
	for noise: FastNoiseLite in [_forest, _meadow, _rocky]:
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_octaves = 3
	_forest.seed = 4411
	_forest.frequency = 0.012
	_meadow.seed = 9127
	_meadow.frequency = 0.02
	_rocky.seed = 2203
	_rocky.frequency = 0.017
	_build_clear_list()
	_pick_places()
	_build_meshes()
	_scatter_land()
	_dress_river()
	_dress_pond()
	_flush()
	var builder := WildPlaces.new(self, SEED + 7)
	for entry: Array in places:
		var snapped := WorldTerrain.snap(entry[1])
		builder.build(entry[0], snapped)
		if entry[0] == "beehives" or entry[0] == "fairy_ring":
			meadow_spots.append(snapped)
	_life = AmbientLife.new()
	_life.name = "AmbientLife"
	_life.meadow_spots = meadow_spots
	_life.water_spots = water_spots
	add_child(_life)


## Hides decoration (and its colliders) inside a circle, e.g. under a new
## structure. Runs the same on every peer, and again when a save loads.
func clear_area(center: Vector3, radius: float) -> void:
	var lo := Vector2i(floori((center.x - radius) / CHUNK), floori((center.z - radius) / CHUNK))
	var hi := Vector2i(floori((center.x + radius) / CHUNK), floori((center.z + radius) / CHUNK))
	var flat := Vector2(center.x, center.z)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var chunk := Vector2i(cx, cz)
			for inst: MultiMeshInstance3D in _chunk_instances.get(chunk, []):
				var mm := inst.multimesh
				for i in mm.instance_count:
					var frame := mm.get_instance_transform(i)
					if flat.distance_to(Vector2(frame.origin.x, frame.origin.z)) < radius:
						mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(frame.origin.x, -100.0, frame.origin.z)))
			for col: CollisionShape3D in _chunk_colliders.get(chunk, []):
				if flat.distance_to(Vector2(col.position.x, col.position.z)) < radius + 0.4:
					col.disabled = true


func set_night(amount: float) -> void:
	if _life != null:
		_life.night = amount


# --- Where things may go ----------------------------------------------------------

func _build_clear_list() -> void:
	_clear.append(Vector4(0, 0, 0, 22.0))  # the camp clearing
	_clear.append(Vector4(Data.BUILDER_LOOKOUT.x, 0, Data.BUILDER_LOOKOUT.z, 10.0))
	_clear.append(Vector4(Data.WAYSTONE_CENTER.x, 0, Data.WAYSTONE_CENTER.z, 17.0))
	_clear.append(Vector4(105, 0, -92, 14.0))  # lookout
	_clear.append(Vector4(38, 0, -36, 19.0))  # cave ridge
	_clear.append(Vector4(-105, 0, 4, 13.0))  # orchard rows
	_clear.append(Vector4(Data.VILLAGE_CENTER.x, 0, Data.VILLAGE_CENTER.z, 30.0))  # village
	_clear.append(Vector4(POND.x, 0, POND.z, 10.5))
	for rift: Vector3 in Data.RIFTS:
		_clear.append(Vector4(rift.x, 0, rift.z, 6.0))
	for encounter: Dictionary in Data.WILD_ENCOUNTERS:
		var at: Vector3 = encounter["pos"]
		_clear.append(Vector4(at.x, 0, at.z, 5.0))
	for at: Vector3 in Data.MAP_LANDMARKS.values():
		_clear.append(Vector4(at.x, 0, at.z, 7.0))
	for at: Vector3 in [Vector3(-33, 0, -7), Vector3(-58, 0, 16), Vector3(22, 0, -14), Vector3(13.2, 0, 33.7)]:
		_clear.append(Vector4(at.x, 0, at.z, 6.0))  # building plots
	_clear.append(Vector4(86.0, 0, -8.0, 5.5))  # east meadow glade
	for climb: Dictionary in WorldTerrain.CLIMB_FORMATIONS:
		var c: Vector2 = climb["center"]
		_clear.append(Vector4(c.x, 0, c.y, float(climb["summit_base"]) + 1.5))


## Moves each place to the nearest free ground and keeps plants out of it.
func _pick_places() -> void:
	for entry: Array in WildPlaces.PLACES:
		var wanted: Vector3 = entry[1]
		var radius: float = entry[2]
		var found := false
		for ring in 12:
			for step in maxi(1, ring * 6):
				var angle := TAU * step / maxi(1, ring * 6)
				var at := wanted + Vector3(cos(angle), 0, sin(angle)) * ring * 3.0
				if is_free(at, radius + 2.5) and _free_of(at, radius) and WorldTerrain.slope_deg(at.x, at.z) < 16.0 and WorldTerrain.height_at(at.x, at.z) >= -0.02:
					places.append([entry[0], WorldTerrain.snap(at)])
					_clear.append(Vector4(at.x, 0, at.z, radius))
					found = true
					break
			if found:
				break


func _free_of(at: Vector3, radius: float) -> bool:
	for c: Vector4 in _clear:
		if Vector2(at.x - c.x, at.z - c.z).length() < radius + c.w:
			return false
	return true


## Free ground for a plant of this size (metres from routes and water).
func is_free(p: Vector3, route_margin: float) -> bool:
	if p.x < WEST_X or p.x > HALF.x or absf(p.z) > HALF.y:
		return false
	if absf(p.x - RIVER_X) < 6.2:
		return false
	for c: Vector4 in _clear:
		if Vector2(p.x - c.x, p.z - c.z).length() < c.w:
			return false
	if _route_distance.is_valid() and float(_route_distance.call(p)) < route_margin:
		return false
	return true


func biome(p: Vector3) -> String:
	var f := _forest.get_noise_2d(p.x, p.z)
	var r := _rocky.get_noise_2d(p.x, p.z)
	var m := _meadow.get_noise_2d(p.x, p.z)
	# The highlands around the lookout are rocky; the north meadow is open.
	if r > 0.34 or Vector2(p.x - 106.0, p.z + 95.0).length() < 40.0:
		return "rocky"
	if f > 0.04:
		return "forest"
	if m > 0.12:
		return "meadow"
	return "grass"


# --- Meshes -----------------------------------------------------------------------

func _build_meshes() -> void:
	var builder := MeshBuilder.new()
	var leafy := _foliage_material()
	# Trees: shapes and greens of the existing woods, plus a few colour notes.
	var trees := {
		"oak_a": builder.build(&"Oak", 3301, Color("#5e8a43")),
		"oak_b": builder.build(&"Oak", 3317, Color("#77964a")),
		"oak_c": builder.build(&"Oak", 3329, Color("#4f7a3e")),
		"pine_a": builder.build(&"PineHigh", 3343, Color("#3f6a50")),
		"pine_b": builder.build(&"PineHigh", 3359, Color("#4b7656")),
		"pine_c": builder.build(&"PineShort", 3371, Color("#5f8556")),
		"blossom": builder.build(&"Oak", 3389, Color("#e59ab3")),
		"autumn": builder.build(&"Oak", 3407, Color("#d28a3c")),
		"birch": builder.build(&"Oak", 3413, Color("#a7c062")),
		"dead": builder.build(&"Deadwood", 3433, Color("#6b5a48")),
	}
	for kind: String in trees:
		_register(kind, trees[kind], leafy, true, TREE_RANGE, 0.36)
	_register("shrub", builder.build(&"Shrub", 3449, Color("#456d35")), _ground_material(0.045, 0.3), true, SMALL_RANGE + 14.0, 0.0)
	_register("shrub_berry", builder.build(&"Shrub", 3461, Color("#3c6431")), _ground_material(0.045, 0.3), true, SMALL_RANGE + 14.0, 0.0)
	_register("boulder", builder.build(&"MossyStone", 3467, Color("#6a7a46")), leafy, true, TREE_RANGE, 0.55)
	_register("stone", builder.build(&"Stone", 3469, Color("#6f7a4a")), leafy, true, SMALL_RANGE + 20.0, 0.0)
	var grass := _ground_material(0.075, 0.46)
	_register("grass", _grass_mesh(Color("#304b26"), Color("#779447"), 0.42), grass, false, GRASS_RANGE, 0.0)
	_register("grass_tall", _grass_mesh(Color("#344927"), Color("#91a756"), 0.65), grass, false, GRASS_RANGE, 0.0)
	_register("grass_dry", _grass_mesh(Color("#5a5430"), Color("#b4a366"), 0.49), grass, false, GRASS_RANGE, 0.0)
	_register("grass_dark", _grass_mesh(Color("#223b29"), Color("#587b3e"), 0.44), grass, false, GRASS_RANGE, 0.0)
	_register("fern", _fern_mesh(), grass, false, SMALL_RANGE, 0.0)
	for colour: String in ["#f3d262", "#f4f1e6", "#b78be0", "#e2574c", "#6fa8ec", "#f39ac0"]:
		_register("flower_" + colour, _flower_mesh(Color(colour)), grass, false, SMALL_RANGE, 0.0)
	_register("mushroom_red", _mushroom_mesh(Color("#c9443a"), Color("#efe3cc")), grass, false, SMALL_RANGE - 10.0, 0.0)
	_register("mushroom_brown", _mushroom_mesh(Color("#9b6a43"), Color("#e7dac0")), grass, false, SMALL_RANGE - 10.0, 0.0)
	_register("pebble", _pebble_mesh(), LowPoly.material("#86827a"), false, SMALL_RANGE - 10.0, 0.0)
	var painted := StandardMaterial3D.new()
	painted.vertex_color_use_as_albedo = true
	painted.roughness = 0.95
	_register("log", _log_mesh(), painted, true, SMALL_RANGE + 20.0, 0.0)
	_register("reed", _reed_mesh(), _ground_material(0.09, 0.5), false, SMALL_RANGE + 10.0, 0.0)
	_register("lily", _lily_mesh(), LowPoly.material("#4d8a3a"), false, SMALL_RANGE + 10.0, 0.0)
	_register("lily_flower", _flower_mesh(Color("#f7b8cf"), 0.03), grass, false, SMALL_RANGE + 10.0, 0.0)
	if Stylized.available():
		_register("clover", Stylized.mesh("Clover_1", 0.16, false), null, false, SMALL_RANGE, 0.0)
		# A coherent family replaces the primitive silhouettes, retaining the
		# original deterministic positions, collision proxies and batch keys.
		var choices := {
			"oak_a": ["CommonTree_1", 4.6], "oak_b": ["CommonTree_2", 4.8],
			"oak_c": ["CommonTree_3", 4.4], "birch": ["CommonTree_2", 4.5],
			"pine_a": ["Pine_1", 5.2], "pine_b": ["Pine_2", 4.9],
			"pine_c": ["Pine_3", 3.8], "dead": ["DeadTree_1", 3.8],
			"autumn": ["TwistedTree_1", 4.3], "blossom": ["CommonTree_3", 4.3],
			"shrub": ["Bush_Common", 0.75], "shrub_berry": ["Bush_Common_Flowers", 0.85],
			"fern": ["Fern_1", 0.4],
		}
		for kind: String in choices:
			var pick: Array = choices[kind]
			var tone := Color("#c1b77e") if kind == "autumn" else Color.WHITE
			_meshes[kind] = Stylized.mesh(pick[0], pick[1], float(pick[1]) > 2.0, tone)
			_materials[kind] = null
		# Boulders and loose stones: mossy Quaternius rocks.
		_meshes["boulder"] = Stylized.rock(2, Vector3(1.6, 0.95, 1.3), false, Color("#b9c39a"))
		_materials["boulder"] = null
		_meshes["stone"] = Stylized.rock(0, Vector3(1.45, 0.78, 1.15), false, Color("#c9c1ad"))
		_materials["stone"] = null
		# Pebbles: textured Quaternius pebbles instead of pale cubes.
		_meshes["pebble"] = Stylized.rock(0, Vector3(0.32, 0.14, 0.26), false, Color("#a39b8a"))
		_materials["pebble"] = null


func _register(kind: String, mesh: Mesh, mat: Material, shadows: bool, visible_to: float, collider: float) -> void:
	_meshes[kind] = mesh
	_materials[kind] = mat
	_shadows[kind] = shadows
	_ranges[kind] = visible_to
	_colliders[kind] = collider
	_batches[kind] = {}


func _foliage_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FOLIAGE
	return mat


func _ground_material(wind: float, bend: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_FOLIAGE
	mat.set_shader_parameter("wind_strength", wind)
	mat.set_shader_parameter("bend_strength", bend)
	return mat


# --- Land ---------------------------------------------------------------------------

func _scatter_land() -> void:
	# Original map first, so its random sequence (and look) stays identical;
	# then the west strip added for the village.
	_scatter_rect(-HALF.x, HALF.x)
	_scatter_rect(WEST_X, -HALF.x - 2.0)


func _scatter_rect(min_x: float, max_x: float) -> void:
	# Trees on a jittered 4.6 m grid, so woods are dense but never clumped.
	var step := 5.2
	var z := -HALF.y
	while z <= HALF.y:
		var x := min_x
		while x <= max_x:
			var p := Vector3(x + _rng.randf_range(-1.9, 1.9), 0, z + _rng.randf_range(-1.9, 1.9))
			x += step
			var kind := biome(p)
			var chance: float = {"forest": 0.72, "meadow": 0.04, "grass": 0.08, "rocky": 0.06}[kind]
			# Copses: small groups of trees out in the open grass.
			if kind == "grass" and _forest.get_noise_2d(p.x, p.z) > -0.12:
				chance = 0.3
			if _rng.randf() > chance or not is_free(p, 3.4):
				continue
			_add_tree(p, kind)
		z += step
	# Ground cover on a 2 m grid.
	step = 2.0
	z = -HALF.y
	while z <= HALF.y:
		var x := min_x
		while x <= max_x:
			var p := Vector3(x + _rng.randf_range(-0.9, 0.9), 0, z + _rng.randf_range(-0.9, 0.9))
			x += step
			if not is_free(p, 1.7):
				continue
			_ground_cover(p, biome(p))
		z += step


func _add_tree(p: Vector3, kind: String) -> void:
	var roll := _rng.randf()
	var tree := "oak_a"
	match kind:
		"forest":
			# Pines toward the north, broadleaf woods in the south.
			var pine := clampf(0.5 - p.z / 280.0, 0.2, 0.8)
			if roll < pine * 0.5:
				tree = "pine_a"
			elif roll < pine:
				tree = "pine_b" if _rng.randf() < 0.6 else "pine_c"
			elif roll < 0.92:
				tree = ["oak_a", "oak_b", "oak_c", "birch"][_rng.randi() % 4]
			else:
				tree = "dead" if _rng.randf() < 0.4 else "autumn"
		"meadow":
			tree = "blossom" if _forest.get_noise_2d(p.x * 3.0, p.z * 3.0) > 0.0 else "birch"
		"rocky":
			tree = "pine_c" if roll < 0.6 else "dead"
		_:
			tree = ["oak_a", "oak_b", "pine_c", "birch", "autumn"][_rng.randi() % 5]
	var size := _rng.randf_range(0.82, 1.32)
	_put(tree, p, size * preload("res://scripts/world/nature_assets.gd").TREE_SCALE, _rng.randf() * TAU)
	# Undergrowth around the trunk.
	if kind == "forest":
		for i in _rng.randi_range(1, 3):
			var at := p + Vector3(_rng.randf_range(-1.6, 1.6), 0, _rng.randf_range(-1.6, 1.6))
			_put("fern", at, _rng.randf_range(0.9, 1.5), _rng.randf() * TAU)
		if _rng.randf() < 0.18:
			var mush := "mushroom_red" if _rng.randf() < 0.4 else "mushroom_brown"
			for i in _rng.randi_range(2, 5):
				_put(mush, p + Vector3(_rng.randf_range(-1.0, 1.0), 0, _rng.randf_range(-1.0, 1.0)), _rng.randf_range(0.8, 1.6), _rng.randf() * TAU)
		if _rng.randf() < 0.05:
			_put("log", p + Vector3(_rng.randf_range(-2.0, 2.0), 0, _rng.randf_range(-2.0, 2.0)), _rng.randf_range(0.8, 1.3), _rng.randf() * TAU)


func _ground_cover(p: Vector3, kind: String) -> void:
	# Low clover ties the taller silhouettes into the soil. It grows in
	# patches, while the established RNG retains deterministic distribution.
	if _meshes.has("clover") and kind in ["grass", "forest"]:
		var cover := _meadow.get_noise_2d(p.x * 2.1, p.z * 2.1)
		if cover > 0.12:
			_put("clover", p, 1.4, p.x + p.z)
	match kind:
		"forest":
			for i in _rng.randi_range(2, 4):
				_put("grass_dark", _near(p, 0.9), _rng.randf_range(0.9, 1.4), _rng.randf() * TAU)
			if _rng.randf() < 0.3:
				_put("fern", _near(p, 0.8), _rng.randf_range(0.8, 1.4), _rng.randf() * TAU)
		"meadow":
			for i in _rng.randi_range(5, 8):
				_put("grass_tall" if _rng.randf() < 0.55 else "grass", _near(p, 0.95), _rng.randf_range(1.0, 1.6), _rng.randf() * TAU)
			# Flowers grow in drifts of one colour.
			var drift := int(floor((_meadow.get_noise_2d(p.x * 2.3, p.z * 2.3) + 1.0) * 3.0)) % 6
			var colour: String = ["#f3d262", "#f4f1e6", "#b78be0", "#e2574c", "#6fa8ec", "#f39ac0"][drift]
			for i in _rng.randi_range(2, 6):
				_put("flower_" + colour, _near(p, 0.95), _rng.randf_range(1.4, 2.2), _rng.randf() * TAU)
			if _rng.randf() < 0.03:
				_put("shrub_berry" if _rng.randf() < 0.5 else "shrub", p, _rng.randf_range(0.7, 1.15), _rng.randf() * TAU)
			if _rng.randf() < 0.02:
				meadow_spots.append(p)
		"rocky":
			for i in _rng.randi_range(1, 3):
				_put("grass_dry" if _rng.randf() < 0.7 else "grass", _near(p, 0.9), _rng.randf_range(0.9, 1.4), _rng.randf() * TAU)
			if _rng.randf() < 0.05:
				_put("flower_#f4f1e6" if _rng.randf() < 0.5 else "flower_#b78be0", _near(p, 0.7), _rng.randf_range(1.2, 1.7), _rng.randf() * TAU)
			if _rng.randf() < 0.32:
				for i in _rng.randi_range(1, 4):
					_put("pebble", _near(p, 0.9), _rng.randf_range(0.6, 1.8), _rng.randf() * TAU)
			if _rng.randf() < 0.07:
				_put("boulder", p, _rng.randf_range(0.7, 1.8), _rng.randf() * TAU)
			elif _rng.randf() < 0.06:
				_put("stone", p, _rng.randf_range(0.35, 0.6), _rng.randf() * TAU)
		_:
			for i in _rng.randi_range(3, 5):
				_put("grass" if _rng.randf() < 0.7 else "grass_tall", _near(p, 0.95), _rng.randf_range(1.0, 1.5), _rng.randf() * TAU)
			var r := _rng.randf()
			if r < 0.12:
				for i in _rng.randi_range(1, 3):
					_put("flower_" + ["#f3d262", "#f4f1e6", "#b78be0"][_rng.randi() % 3], _near(p, 0.8), _rng.randf_range(1.3, 1.9), _rng.randf() * TAU)
			elif r < 0.19:
				_put("shrub", p, _rng.randf_range(0.6, 1.05), _rng.randf() * TAU)
			elif r < 0.23:
				_put("pebble", _near(p, 0.8), _rng.randf_range(0.7, 1.6), _rng.randf() * TAU)
			elif r < 0.245:
				_put("stone", p, _rng.randf_range(0.3, 0.55), _rng.randf() * TAU)
			elif r < 0.26 and _rng.randf() < 0.5:
				meadow_spots.append(p)


func _near(p: Vector3, spread: float) -> Vector3:
	return p + Vector3(_rng.randf_range(-spread, spread), 0, _rng.randf_range(-spread, spread))


# --- Water banks --------------------------------------------------------------------

func _dress_river() -> void:
	var z := -HALF.y
	while z <= HALF.y:
		for side: float in [-1.0, 1.0]:
			# Bank line wobbles like the shader's shoreline (radius 4.72).
			var bank := RIVER_X + side * (4.85 + sin(z * 0.29) * 0.16 * side)
			var p := Vector3(bank + side * _rng.randf_range(0.0, 1.4), 0, z + _rng.randf_range(-0.6, 0.6))
			if not _bank_free(p):
				continue
			var roll := _rng.randf()
			if roll < 0.45:
				for i in _rng.randi_range(2, 4):
					_put("reed", p + Vector3(side * _rng.randf_range(-0.5, 0.6), 0, _rng.randf_range(-0.7, 0.7)), _rng.randf_range(0.8, 1.4), _rng.randf() * TAU)
			elif roll < 0.6:
				_put("stone", p + Vector3(-side * _rng.randf_range(0.2, 0.7), -0.06, 0), _rng.randf_range(0.28, 0.55), _rng.randf() * TAU)
			elif roll < 0.72:
				for i in _rng.randi_range(2, 5):
					_put("pebble", _near(p, 0.7), _rng.randf_range(0.8, 1.8), _rng.randf() * TAU)
			else:
				for i in 3:
					_put("grass_tall", _near(p + Vector3(side * 0.8, 0, 0), 0.7), _rng.randf_range(0.9, 1.3), _rng.randf() * TAU)
			# Lily pads in the calm water near the bank.
			if _rng.randf() < 0.1:
				var pad := Vector3(bank - side * _rng.randf_range(0.6, 1.4), 0.07, p.z)
				_lily_cluster(pad, _rng.randi_range(2, 4))
			if _rng.randf() < 0.05:
				water_spots.append(Vector3(RIVER_X + _rng.randf_range(-2.5, 2.5), 0.05, z))
		z += 1.7


func _bank_free(p: Vector3) -> bool:
	if absf(p.z) > HALF.y:
		return false
	# The bridge and its ford crossings stay readable.
	if _route_distance.is_valid() and float(_route_distance.call(p)) < 3.0:
		return false
	return true


func _dress_pond() -> void:
	for i in 46:
		var angle := float(i) / 46.0 * TAU + _rng.randf_range(-0.05, 0.05)
		var edge := POND + Vector3(cos(angle) * 7.7, 0, sin(angle) * 7.2)
		if Vector2(edge.x - 94.0, edge.z - 48.0).length() < 3.0:
			continue  # leave the trail's shore open
		var roll := _rng.randf()
		if roll < 0.55:
			for k in _rng.randi_range(2, 4):
				_put("reed", _near(edge, 0.5), _rng.randf_range(0.9, 1.5), _rng.randf() * TAU)
		elif roll < 0.75:
			_put("stone", edge + Vector3(0, -0.05, 0), _rng.randf_range(0.3, 0.55), _rng.randf() * TAU)
		else:
			for k in 4:
				_put("flower_#f4f1e6" if _rng.randf() < 0.5 else "grass_tall", _near(edge + (edge - POND).normalized() * 1.2, 0.6), _rng.randf_range(0.9, 1.3), _rng.randf() * TAU)
	for i in 9:
		var angle := _rng.randf() * TAU
		var radius := _rng.randf_range(2.0, 5.6)
		_lily_cluster(POND + Vector3(cos(angle) * radius, 0.07, sin(angle) * radius * 0.92), _rng.randi_range(3, 6))
	for i in 6:
		water_spots.append(POND + Vector3(_rng.randf_range(-4.5, 4.5), 0.05, _rng.randf_range(-4.0, 4.0)))


func _lily_cluster(at: Vector3, count: int) -> void:
	for i in count:
		var pad := at + Vector3(_rng.randf_range(-0.7, 0.7), 0, _rng.randf_range(-0.7, 0.7))
		_put("lily", pad, _rng.randf_range(0.7, 1.25), _rng.randf() * TAU)
		if _rng.randf() < 0.3:
			_put("lily_flower", pad + Vector3(0, 0.01, 0), 1.0, _rng.randf() * TAU)


# --- Batching -------------------------------------------------------------------------

func _put(kind: String, at: Vector3, size: float, yaw: float) -> void:
	if kind != "lily" and kind != "lily_flower":
		var gy := WorldTerrain.height_at(at.x, at.z)
		if kind != "reed" and gy < -0.05:
			return
		var is_rock := kind == "stone" or kind == "pebble" or kind.begins_with("rock") or kind == "boulder"
		if not is_rock and WorldTerrain.slope_deg(at.x, at.z) > 35.0:
			return
		at.y += gy
	if kind.begins_with("grass"):
		# A broad density field changes clump width/height gradually, avoiding
		# evenly sized spikes across the whole landscape.
		var patch := _meadow.get_noise_2d(at.x * 2.7, at.z * 2.7)
		size *= lerpf(0.60, 1.10, smoothstep(-0.28, 0.25, patch))
		if _route_distance.is_valid() and float(_route_distance.call(at)) < 2.1:
			return
	var chunk := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	var by_chunk: Dictionary = _batches[kind]
	if not by_chunk.has(chunk):
		by_chunk[chunk] = []
	var squash := _rng.randf_range(0.9, 1.12)
	(by_chunk[chunk] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size, size * squash, size)), at))


func _flush() -> void:
	var body := StaticBody3D.new()
	body.name = "WildsColliders"
	body.collision_mask = 0
	# Building placement ignores these: decoration gives way to structures.
	body.add_to_group("wilds_colliders")
	add_child(body)
	var count := 0
	for kind: String in _batches:
		var by_chunk: Dictionary = _batches[kind]
		for chunk: Vector2i in by_chunk:
			var frames: Array = by_chunk[chunk]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = _meshes[kind]
			mm.instance_count = frames.size()
			for i in frames.size():
				mm.set_instance_transform(i, frames[i])
				# Each plant a touch lighter, darker, warmer or cooler.
				var shade := _rng.randf_range(0.84, 1.1)
				var warm := _rng.randf_range(-0.05, 0.05)
				mm.set_instance_color(i, Color(shade + warm, shade, shade - warm))
			var inst := MultiMeshInstance3D.new()
			inst.name = "%s_%d_%d" % [kind.replace("#", ""), chunk.x, chunk.y]
			inst.multimesh = mm
			inst.material_override = _materials[kind]
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _shadows[kind] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Chunks are culled by distance from their centre.
			inst.visibility_range_end = float(_ranges[kind]) + CHUNK * 0.7
			inst.visibility_range_end_margin = 6.0
			inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			add_child(inst)
			if not _chunk_instances.has(chunk):
				_chunk_instances[chunk] = []
				_chunk_colliders[chunk] = []
			(_chunk_instances[chunk] as Array).append(inst)
			count += frames.size()
			var radius: float = _colliders[kind]
			if radius > 0.0:
				for frame: Transform3D in frames:
					var shape := CylinderShape3D.new()
					var s := frame.basis.get_scale().x
					shape.radius = radius * s
					shape.height = 1.8
					var col := CollisionShape3D.new()
					col.shape = shape
					col.position = frame.origin + Vector3(0, 0.9, 0)
					body.add_child(col)
					(_chunk_colliders[chunk] as Array).append(col)
	print_verbose("Wilds: %d instances" % count)


# --- Procedural meshes ------------------------------------------------------------------

func _grass_mesh(base: Color, tip: Color, height: float) -> ArrayMesh:
	return MeadowMesh.build(base, tip, height)


func _fern_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_a := Color("#2f5523")
	var col_b := Color("#5f8f40")
	for i in 7:
		var a := TAU * i / 7.0
		var dir := Vector3(sin(a), 0, cos(a))
		var side := Vector3(cos(a), 0, -sin(a))
		var mid := dir * 0.34 + Vector3(0, 0.36, 0)
		var tip := dir * 0.68 + Vector3(0, 0.14, 0)
		for tri: Array in [
			[Vector3.ZERO, col_a, mid - side * 0.11, col_b, mid + side * 0.11, col_b],
			[mid - side * 0.11, col_b, tip, col_b.lightened(0.18), mid + side * 0.11, col_b],
		]:
			st.set_normal(Vector3.UP)
			st.set_color(tri[1]); st.add_vertex(tri[0])
			st.set_color(tri[3]); st.add_vertex(tri[2])
			st.set_color(tri[5]); st.add_vertex(tri[4])
	return st.commit()


## A small bunch: three stems, each with a five-petal head and a bright eye.
func _flower_mesh(petal: Color, stem_height := 0.3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := Color("#467532")
	var eye := Color("#f2c440") if petal.r > 0.9 and petal.g > 0.9 else Color("#fff1a8")
	st.set_normal(Vector3.UP)
	for k in 3:
		var base := Vector3(cos(k * 2.1), 0, sin(k * 2.1)) * 0.07
		var h := stem_height * (0.8 + 0.2 * k)
		var c := base * 1.4 + Vector3(0, h, 0)
		if stem_height > 0.1:
			for v: Vector3 in [base + Vector3(-0.012, 0, 0), base + Vector3(0.012, 0, 0), c]:
				st.set_color(stem); st.add_vertex(v)
		for i in 5:
			var a0 := TAU * i / 5.0 + k
			var a1 := a0 + TAU / 10.0
			var a2 := a0 + TAU / 5.0
			for v: Vector3 in [c, c + Vector3(sin(a0), 0, cos(a0)) * 0.03, c + Vector3(sin(a1), 0.014, cos(a1)) * 0.085]:
				st.set_color(petal); st.add_vertex(v)
			for v: Vector3 in [c, c + Vector3(sin(a1), 0.014, cos(a1)) * 0.085, c + Vector3(sin(a2), 0, cos(a2)) * 0.03]:
				st.set_color(petal.darkened(0.08)); st.add_vertex(v)
		for i in 4:
			var a0 := TAU * i / 4.0
			var a1 := a0 + TAU / 4.0
			for v: Vector3 in [c + Vector3(0, 0.02, 0), c + Vector3(sin(a0), 0.012, cos(a0)) * 0.022, c + Vector3(sin(a1), 0.012, cos(a1)) * 0.022]:
				st.set_color(eye); st.add_vertex(v)
	return st.commit()


func _mushroom_mesh(cap: Color, stem: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var s0 := Vector3(sin(a0), 0, -cos(a0))
		var s1 := Vector3(sin(a1), 0, -cos(a1))
		for v: Vector3 in [s0 * 0.025, s1 * 0.025, s0 * 0.02 + Vector3(0, 0.12, 0), s1 * 0.025, s1 * 0.02 + Vector3(0, 0.12, 0), s0 * 0.02 + Vector3(0, 0.12, 0)]:
			st.set_color(stem); st.add_vertex(v)
		for v: Vector3 in [s0 * 0.09 + Vector3(0, 0.11, 0), s1 * 0.09 + Vector3(0, 0.11, 0), s0 * 0.06 + Vector3(0, 0.17, 0), s1 * 0.09 + Vector3(0, 0.11, 0), s1 * 0.06 + Vector3(0, 0.17, 0), s0 * 0.06 + Vector3(0, 0.17, 0)]:
			st.set_color(cap); st.add_vertex(v)
		for v: Vector3 in [Vector3(0, 0.18, 0), s0 * 0.06 + Vector3(0, 0.17, 0), s1 * 0.06 + Vector3(0, 0.17, 0)]:
			st.set_color(cap.lightened(0.12)); st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _pebble_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var ring: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		ring.append(Vector3(cos(a) * (0.09 + 0.02 * (i % 2)), 0.035, sin(a) * 0.075))
	var top := Vector3(0.01, 0.075, 0)
	for i in 6:
		var a := ring[i]
		var b := ring[(i + 1) % 6]
		for v: Vector3 in [top, b, a]:
			st.add_vertex(v)
		for v: Vector3 in [a, b, Vector3(b.x * 1.1, 0, b.z * 1.1)]:
			st.add_vertex(v)
		for v: Vector3 in [a, Vector3(b.x * 1.1, 0, b.z * 1.1), Vector3(a.x * 1.1, 0, a.z * 1.1)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Fallen log lying along X, with a mossy top.
func _log_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 7
	var length := 2.6
	var radius := 0.24
	var bark := Color("#6b4a33")
	var moss := Color("#5f7c3a")
	var cut := Color("#c79a68")
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(0, sin(a0) * radius + radius, cos(a0) * radius)
		var p1 := Vector3(0, sin(a1) * radius + radius, cos(a1) * radius)
		var col := moss if sin(a0) > 0.45 else bark
		var l := Vector3(-length * 0.5, 0, 0)
		var r := Vector3(length * 0.5, 0, 0)
		for v: Vector3 in [l + p0, r + p0, r + p1, l + p0, r + p1, l + p1]:
			st.set_color(col); st.add_vertex(v)
		var centre := Vector3(0, radius, 0)
		for v: Vector3 in [l + centre, l + p1, l + p0, r + centre, r + p0, r + p1]:
			st.set_color(cut); st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Reeds and cattails: tall thin blades, some with a brown head.
func _reed_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := Color("#4f6a2f")
	var tip := Color("#a6b562")
	var head := Color("#6b4428")
	for i in 6:
		var a := TAU * i / 6.0 + 0.2
		var lean := Vector3(sin(a), 0, cos(a)) * 0.12
		var side := Vector3(cos(a), 0, -sin(a)) * 0.03
		var h := 0.75 + 0.3 * float(i % 3)
		st.set_normal(Vector3.UP)
		st.set_color(base); st.add_vertex(lean * 0.2 - side)
		st.set_color(base); st.add_vertex(lean * 0.2 + side)
		st.set_color(tip); st.add_vertex(lean + Vector3(0, h, 0))
		if i % 2 == 0:
			var top := lean * 0.85 + Vector3(0, h * 0.82, 0)
			for v: Vector3 in [top + Vector3(-0.025, -0.13, 0), top + Vector3(0.025, -0.13, 0), top + Vector3(0, 0.02, 0)]:
				st.set_color(head); st.add_vertex(v)
			for v: Vector3 in [top + Vector3(0, -0.13, -0.025), top + Vector3(0, -0.13, 0.025), top + Vector3(0, 0.02, 0)]:
				st.set_color(head); st.add_vertex(v)
	return st.commit()


## Flat round leaf with a notch, floating on the water.
func _lily_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 10
	st.set_normal(Vector3.UP)
	for i in sides:
		if i == 0:
			continue  # the notch
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		for v: Vector3 in [Vector3.ZERO, Vector3(sin(a1), 0, cos(a1)) * 0.28, Vector3(sin(a0), 0, cos(a0)) * 0.28]:
			st.add_vertex(v)
	return st.commit()
