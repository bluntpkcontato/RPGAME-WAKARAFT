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

const FlowerMesh = preload("res://scripts/world/flower_mesh.gd")
const WorldBuild = preload("res://scripts/core/world_build.gd")
const BootCache = preload("res://scripts/core/boot_cache.gd")
const Data = preload("res://scripts/game/game_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const PixelFx = preload("res://scripts/combat/pixel_fx.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const MeshBuilder = preload("res://scripts/world/woodland_meshes.gd")
const WildPlaces = preload("res://scripts/world/wild_places.gd")
const AmbientLife = preload("res://scripts/world/ambient_life.gd")
const MeadowMesh = preload("res://scripts/world/meadow_mesh.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const FarPlaces = preload("res://scripts/world/far_places.gd")
const SwampFlora = preload("res://scripts/world/swamp_flora.gd")
const FOLIAGE = preload("res://shaders/foliage_fade.gdshader")
const GROUND_FOLIAGE = preload("res://shaders/ground_foliage.gdshader")

const SEED := 90317
const CHUNK := 28.0
const HALF := Vector2(148.0, 138.0)
## Borda sul da decoração depois da expansão (o mundo vai até z = 270).
const SOUTH_Z := 258.0
## West edge of decoration (the village strip reaches the world wall at -240).
const WEST_X := -228.0
const GRASS_RANGE := 44.0
const SMALL_RANGE := 48.0
const TREE_RANGE := 110.0
const RIVER_X := -45.0
const POND := Vector3(105, 0, 52)
const HARVEST_CELL_SIZE := 8.0
## Every tree, fallen log, boulder and stone batched in Wilds is destructible
## and harvestable via E or weapon/spell hits (wood or stone).
const HARVESTABLE_RESOURCE := {
	"oak_a": "wood", "oak_b": "wood", "oak_c": "wood",
	"pine_a": "wood", "pine_b": "wood", "pine_c": "wood",
	"blossom": "wood", "autumn": "wood", "birch": "wood",
	"dead": "wood", "log": "wood",
	"boulder": "stone", "stone": "stone",
	"swamp_a": "wood", "swamp_b": "wood", "swamp_c": "wood", "swamp_dead": "wood", "swamp_log": "wood",
	"palm_a": "wood", "palm_b": "wood", "driftwood": "wood", "beach_rock": "stone",
}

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
var _wilds_body: StaticBody3D
var _harvestables := {}      # key -> entry dict
var _harvest_cells := {}     # Vector2i -> Array[String] keys
var _reed: Mesh
var _hidden_reeds := {}   # centro da moita -> [[multimesh, índice, lugar], ...]
var _remains_root: Node3D
## Verdadeiro só enquanto _scatter_far planta; e, depois de tudo plantado, os lugares
## novos deixam de contar como chão livre para cogumelos e colmeias.
var _planting_far := false
var _planted := false
var _state_after := 0      # estado do sorteio depois do mato: o resto do mundo segue dele
var _director: Node


func setup(route_distance: Callable) -> void:
	_route_distance = route_distance


func _ready() -> void:
	WorldBuild.begin(self)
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
	await WorldBuild.breathe()
	_pick_places()
	await WorldBuild.breathe()
	_build_meshes()
	await WorldBuild.breathe()
	await _build_shore_meshes()
	await WorldBuild.breathe()
	_build_far_meshes()
	await WorldBuild.breathe()
	_build_swamp_meshes()
	await WorldBuild.breathe()
	if not _recall_scatter():
		_scatter_all()
	_planted = true
	_rng.state = _state_after
	_flush()
	await WorldBuild.breathe()
	var builder := WildPlaces.new(self, SEED + 7)
	for entry: Array in places:
		var snapped := WorldTerrain.snap(entry[1])
		builder.build(entry[0], snapped)
		await WorldBuild.breathe()
		if entry[0] == "beehives" or entry[0] == "fairy_ring":
			meadow_spots.append(snapped)
	await _build_extra_places()
	await WorldBuild.breathe()
	_life = AmbientLife.new()
	_life.name = "AmbientLife"
	_life.meadow_spots = meadow_spots
	_life.water_spots = water_spots
	add_child(_life)
	if not NetworkManager.dedicated:      # pássaros são só da tela de cada um
		var birds := preload("res://scripts/world/bird_life.gd").new()
		birds.name = "BirdLife"
		birds.setup(self)
		add_child(birds)
	_remains_root = Node3D.new()
	_remains_root.name = "WildRemains"
	add_child(_remains_root)
	WorldBuild.done(self)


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
	var c_lo := _harvest_cell(center - Vector3(radius + 1.0, 0, radius + 1.0))
	var c_hi := _harvest_cell(center + Vector3(radius + 1.0, 0, radius + 1.0))
	for hx in range(c_lo.x, c_hi.x + 1):
		for hz in range(c_lo.y, c_hi.y + 1):
			for key: String in _harvest_cells.get(Vector2i(hx, hz), []):
				var entry: Dictionary = _harvestables[key]
				var pos: Vector3 = entry["pos"]
				if flat.distance_to(Vector2(pos.x, pos.z)) < radius:
					entry["cleared"] = true
					entry["depleted"] = true
					if entry["remains"] != null and is_instance_valid(entry["remains"]):
						(entry["remains"] as Node3D).visible = false


## Modo Criador: tira uma árvore ou pedra do mapa, ou a devolve inteira.
func creator_hide(key: String, hide: bool) -> void:
	if not _harvestables.has(key):
		return
	var entry: Dictionary = _harvestables[key]
	entry["cleared"] = false
	_sync_wild(key, 0 if hide else int(entry["max_hits"]), hide, false)
	if hide:
		_show_remains(entry, false)
		entry["cleared"] = true


## Esconde (ou devolve) os juncos decorativos em volta de uma moita de fibra colhida.
func hide_reeds(center: Vector3, radius: float, hide: bool) -> void:
	if not hide:
		for pair: Array in _hidden_reeds.get(center, []):
			(pair[0] as MultiMesh).set_instance_transform(pair[1], pair[2])
		_hidden_reeds.erase(center)
		return
	if _hidden_reeds.has(center):
		return
	var found: Array = []
	var flat := Vector2(center.x, center.z)
	for cx in range(floori((center.x - radius) / CHUNK), floori((center.x + radius) / CHUNK) + 1):
		for cz in range(floori((center.z - radius) / CHUNK), floori((center.z + radius) / CHUNK) + 1):
			for inst: MultiMeshInstance3D in _chunk_instances.get(Vector2i(cx, cz), []):
				var mm := inst.multimesh
				if mm.mesh != _reed:
					continue
				for i in mm.instance_count:
					var frame := mm.get_instance_transform(i)
					if frame.origin.y > -50.0 and flat.distance_to(Vector2(frame.origin.x, frame.origin.z)) < radius:
						found.append([mm, i, frame])
						mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(frame.origin.x, -100.0, frame.origin.z)))
	_hidden_reeds[center] = found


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
	# Bocas das cavernas e o caminho até elas.
	for spot: Vector4 in [Vector4(90, 0, -38, 11.0), Vector4(94, 0, -34, 7.0), Vector4(72, 0, -29, 3.5), Vector4(84, 0, -34, 4.0), Vector4(56, 0, -26, 3.5),
			Vector4(2, 0, 134, 11.0), Vector4(6, 0, 138, 7.0), Vector4(-134, 0, 182, 11.0), Vector4(-130, 0, 186, 7.0), Vector4(-119, 0, 193, 4.0)]:
		_clear.append(spot)
	_clear.append(Vector4(-105, 0, 4, 13.0))  # orchard rows
	_clear.append(Vector4(Data.VILLAGE_CENTER.x, 0, Data.VILLAGE_CENTER.z, 36.0))  # village
	_clear.append(Vector4(Data.VILLAGE_CENTER.x + 33.0, 0, Data.VILLAGE_CENTER.z + 0.5, 12.0))  # portão leste
	_clear.append(Vector4(Data.VILLAGE_CENTER.x, 0, Data.VILLAGE_CENTER.z - 68.0, 31.0))  # castelo
	_clear.append(Vector4(Data.VILLAGE_CENTER.x + 4.0, 0, Data.VILLAGE_CENTER.z - 40.0, 14.0))  # rua do castelo
	_clear.append(Vector4(POND.x, 0, POND.z, 10.5))
	for rift: Vector3 in Data.RIFTS:
		_clear.append(Vector4(rift.x, 0, rift.z, 6.0))
	for encounter: Dictionary in Data.WILD_ENCOUNTERS:
		if encounter.has("far"):
			continue   # mexer nesta lista mudaria o sorteio do mundo antigo
		var at: Vector3 = encounter["pos"]
		_clear.append(Vector4(at.x, 0, at.z, 5.0))
	for camp: Dictionary in preload("res://scripts/game/territories.gd").CAMPS.values():
		var c: Vector3 = camp["pos"]
		_clear.append(Vector4(c.x, 0, c.z, 10.0))
	for title: String in Data.MAP_LANDMARKS:
		var at: Vector3 = Data.MAP_LANDMARKS[title]
		if title in Data.FAR_LANDMARKS:
			continue
		_clear.append(Vector4(at.x, 0, at.z, 7.0))
	for at: Vector3 in [Vector3(-33, 0, -7), Vector3(-58, 0, 16), Vector3(22, 0, -14), Vector3(13.2, 0, 33.7)]:
		_clear.append(Vector4(at.x, 0, at.z, 6.0))  # building plots
	_clear.append(Vector4(86.0, 0, -8.0, 5.5))  # east meadow glade
	_clear.append(Vector4(64.0, 0, 234.0, 15.0))  # forte da Baixada
	_clear.append(Vector4(-108.0, 0, 214.0, 12.0))  # brejo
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


## Micro-cenários adicionais espalhados pelos espaços vazios do bioma da Terra.
## Roda após _flush() usando clear_area(), sem alterar a semente do mapa original.
func _build_extra_places() -> void:
	var extra_builder := WildPlaces.new(self, SEED + 1901)
	var extra_clear: Array[Vector4] = []
	for entry: Array in WildPlaces.EXTRA_PLACES:
		var kind: String = entry[0]
		var wanted: Vector3 = entry[1]
		var radius: float = entry[2]
		var found := false
		for ring in 10:
			var steps := maxi(1, ring * 6)
			for step in steps:
				var angle := TAU * float(step) / float(steps)
				var at := wanted + Vector3(cos(angle), 0, sin(angle)) * float(ring) * 3.0
				if _extra_free(at, radius, extra_clear):
					var snapped := WorldTerrain.snap(at)
					clear_area(snapped, radius)
					extra_builder.build(kind, snapped)
					await WorldBuild.breathe()
					extra_clear.append(Vector4(snapped.x, 0, snapped.z, radius))
					places.append([kind, snapped])
					if kind in ["herb_garden", "mossy_arch", "stone_cairn"]:
						meadow_spots.append(snapped)
					found = true
					break
			if found:
				break


func _extra_free(at: Vector3, radius: float, extra_clear: Array[Vector4]) -> bool:
	if at.x < -216.0 or at.x > 136.0 or at.z < -205.0 or at.z > 286.0:
		return false
	if absf(at.x - RIVER_X) < 11.5:
		return false
	if not is_nan(WorldTerrain.water_surface_at(at)):
		return false
	if WorldTerrain.height_at(at.x, at.z) < 0.05 or WorldTerrain.slope_deg(at.x, at.z) > 17.5:
		return false
	if FarPlaces.clears_old(at) or FarPlaces.route_distance(at) < radius + 1.5:
		return false
	if not _free_of(at, radius):
		return false
	for c: Vector4 in extra_clear:
		if Vector2(at.x - c.x, at.z - c.z).length() < radius + c.w:
			return false
	if _route_distance.is_valid() and float(_route_distance.call(at)) < radius + 1.5:
		return false
	for lore: Dictionary in preload("res://scripts/game/far_quests.gd").LORE.values():
		var lp: Vector2 = lore["at"]
		if Vector2(at.x - lp.x, at.z - lp.y).length() < 4.8:
			return false
	return true


## Free ground for a plant of this size (metres from routes and water).
func is_free(p: Vector3, route_margin: float) -> bool:
	if p.x < WEST_X or p.x > HALF.x or p.z < -HALF.y or p.z > SOUTH_Z:
		return false
	if absf(p.x - RIVER_X) < 6.2:
		return false
	if _planted and FarPlaces.clears_old(p):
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
	_register("grass", _grass_mesh(Color("#2f4420"), Color("#6f8638"), 0.42), grass, false, GRASS_RANGE, 0.0)
	_register("grass_tall", _grass_mesh(Color("#334321"), Color("#84943f"), 0.60), grass, false, GRASS_RANGE, 0.0)
	_register("grass_dry", _grass_mesh(Color("#544c29"), Color("#a08e50"), 0.46), grass, false, GRASS_RANGE, 0.0)
	_register("grass_dark", _grass_mesh(Color("#223720"), Color("#53702f"), 0.42), grass, false, GRASS_RANGE, 0.0)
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
	_reed = _reed_mesh()
	_register("reed", _reed, _ground_material(0.09, 0.5), false, SMALL_RANGE + 10.0, 0.0)
	_register("lily", _lily_mesh(), LowPoly.material("#6db84a"), false, SMALL_RANGE + 10.0, 0.0)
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


## Sorteia todas as plantas do mapa. O resultado é sempre o mesmo, por isso fica guardado.
func _scatter_all() -> void:
	_scatter_land()
	_dress_river()
	_dress_pond()
	# Litoral e cachoeira (2026-12-20) usam outra semente e devolvem o estado:
	# o resto do mundo continua idêntico.
	var kept := _rng.state
	_rng.seed = SEED + 4242
	_scatter_coast()
	_scatter_falls()
	_rng.seed = SEED + 7070
	_planting_far = true
	_scatter_far()
	_rng.seed = SEED + 8181
	_scatter_swamp()
	_planting_far = false
	_state_after = kept
	BootCache.keep("plantas", [_batches, meadow_spots, water_spots, _state_after])


func _recall_scatter() -> bool:
	var kept: Variant = BootCache.fetch("plantas")
	if not kept is Array or (kept as Array).size() != 4:
		return false
	for kind: String in kept[0]:
		if not _meshes.has(kind):
			return false
	_batches.merge(kept[0], true)
	meadow_spots.assign(kept[1])
	water_spots.assign(kept[2])
	_state_after = kept[3]
	return true


# --- Land ---------------------------------------------------------------------------

func _scatter_land() -> void:
	# Original map first, so its random sequence (and look) stays identical;
	# then the west strip added for the village.
	_scatter_rect(-HALF.x, HALF.x)
	_scatter_rect(WEST_X, -HALF.x - 2.0)
	# Depois, a Baixada do Sul (expansão de 2026-12-15), sem mexer no que já existia.
	_scatter_rect(WEST_X, HALF.x, HALF.y + 2.0, SOUTH_Z)


func _scatter_rect(min_x: float, max_x: float, min_z := -HALF.y, max_z := HALF.y) -> void:
	# Trees on a wider jittered grid so the open world has clean combat sightlines.
	var step := 6.8
	var z := min_z
	while z <= max_z:
		var x := min_x
		while x <= max_x:
			var p := Vector3(x + _rng.randf_range(-2.2, 2.2), 0, z + _rng.randf_range(-2.2, 2.2))
			x += step
			var kind := biome(p)
			var chance: float = {"forest": 0.48, "meadow": 0.025, "grass": 0.045, "rocky": 0.035}[kind]
			# Copses: small groups of trees out in the open grass.
			if kind == "grass" and _forest.get_noise_2d(p.x, p.z) > -0.12:
				chance = 0.18
			if _rng.randf() > chance or not is_free(p, 3.6):
				continue
			_add_tree(p, kind)
		z += step
	# Ground cover on a 2 m grid.
	step = 2.0
	z = min_z
	while z <= max_z:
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
	while z <= SOUTH_Z:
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
	if p.z < -HALF.y or p.z > SOUTH_Z:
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
	if _planting_far and FarPlaces.paved(at):
		return
	if not _planting_far and FarPlaces.clears_old(at):
		_rng.randf()   # gasta o mesmo sorteio: o resto do mundo não muda de lugar
		return
	if not _planting_far and FarPlaces.swamp_at(at.x, at.z) > 0.12:
		# O mato de campo que nascia no Brejo sai; quem já não gastava sorteio segue não gastando.
		var low := kind.begins_with("grass") or kind.begins_with("flower") or kind in ["fern", "shrub", "shrub_berry", "clover"]
		if not (low and _route_distance.is_valid() and float(_route_distance.call(at)) < 2.55):
			_rng.randf()
		return
	if kind not in ["lily", "lily_flower", "swamp_pad"]:
		var gy := WorldTerrain.height_at(at.x, at.z)
		if kind != "reed" and gy < -0.05 and not (_planting_far and FarPlaces.swamp_at(at.x, at.z) > 0.0):
			return
		var is_rock := kind == "stone" or kind == "pebble" or kind.begins_with("rock") or kind == "boulder" or kind == "beach_rock"
		if not is_rock and WorldTerrain.slope_deg(at.x, at.z) > 35.0:
			return
		at.y += gy
	if kind.begins_with("grass") or kind.begins_with("flower") or kind in ["fern", "shrub", "shrub_berry", "clover"]:
		if kind.begins_with("grass"):
			# A broad density field changes clump width/height gradually, avoiding
			# evenly sized spikes across the whole landscape.
			var patch := _meadow.get_noise_2d(at.x * 2.7, at.z * 2.7)
			size *= lerpf(0.60, 1.10, smoothstep(-0.28, 0.25, patch))
		if _route_distance.is_valid() and float(_route_distance.call(at)) < 2.55:
			return
	# Litoral: o que se espalhou (moita, capim) não invade a estrada nem o cais.
	if at.z > SOUTH_Z and kind != "lily" and kind != "lily_flower":
		if WorldTerrain.QUAY.grow(4.5).has_point(Vector2(at.x, at.z)) or _distance_to_harbor_road(at) < 1.8:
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
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Building placement ignores these: decoration gives way to structures.
	body.add_to_group("wilds_colliders")
	add_child(body)
	_wilds_body = body
	var count := 0
	for kind: String in _batches:
		var by_chunk: Dictionary = _batches[kind]
		var harvest_res: String = HARVESTABLE_RESOURCE.get(kind, "")
		for chunk: Vector2i in by_chunk:
			var frames: Array = by_chunk[chunk]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = _meshes[kind]
			var bounds := AABB()
			var mesh_bounds := mm.mesh.get_aabb()
			mm.instance_count = frames.size()
			for i in frames.size():
				mm.set_instance_transform(i, frames[i])
				var part: AABB = (frames[i] as Transform3D) * mesh_bounds
				bounds = part if i == 0 else bounds.merge(part)
				# Each plant a touch lighter, darker, warmer or cooler.
				var shade := _rng.randf_range(0.84, 1.1)
				var warm := _rng.randf_range(-0.05, 0.05)
				mm.set_instance_color(i, Color(shade + warm, shade, shade - warm))
			var inst := MultiMeshInstance3D.new()
			inst.name = "%s_%d_%d" % [kind.replace("#", ""), chunk.x, chunk.y]
			inst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			inst.multimesh = mm
			# Original live geometry plus generous margin for vertex wind and harvest sway.
			# Depleted instances moved underground must not expand the render AABB.
			mm.custom_aabb = bounds.grow(2.0)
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
			for i in frames.size():
				var frame: Transform3D = frames[i]
				var s := frame.basis.get_scale().x
				var col: CollisionShape3D = null
				var col_r := radius
				if col_r <= 0.0 and kind == "stone" and s >= 0.48:
					col_r = 0.50
				elif col_r <= 0.0 and kind in ["log", "driftwood", "swamp_log"]:
					col_r = 0.32
				if col_r > 0.0:
					var shape := CylinderShape3D.new()
					shape.radius = col_r * s
					shape.height = 0.75 if kind in ["stone", "log", "driftwood", "beach_rock", "swamp_log"] else 1.8
					col = CollisionShape3D.new()
					col.shape = shape
					col.position = frame.origin + Vector3(0, shape.height * 0.5, 0)
					body.add_child(col)
					(_chunk_colliders[chunk] as Array).append(col)
				if not harvest_res.is_empty():
					var key := "%s_%d_%d_%d" % [kind, chunk.x, chunk.y, i]
					if col != null:
						col.set_meta("wild_key", key)
					var max_hits := 3 if kind in ["dead", "log", "driftwood", "swamp_dead", "swamp_log"] else (4 if harvest_res == "wood" else (5 if kind == "boulder" and s >= 0.85 else (3 if s >= 0.48 else 1)))
					var interact_r := 1.65 if harvest_res == "wood" else (1.8 if s >= 0.48 else 1.25)
					_harvestables[key] = {
						"key": key,
						"kind": kind,
						"resource": harvest_res,
						"fallen": kind in ["log", "driftwood", "swamp_log"],
						"pos": frame.origin,
						"frame": frame,
						"scale": s,
						"mm": mm,
						"idx": i,
						"collider": col,
						"radius": interact_r,
						"max_hits": max_hits,
						"hits_left": max_hits,
						"depleted": false,
						"cleared": false,
						"remains": null,
					}
					var cell := _harvest_cell(frame.origin)
					if not _harvest_cells.has(cell):
						_harvest_cells[cell] = []
					(_harvest_cells[cell] as Array).append(key)
	# Generation transforms are now in MultiMeshes and harvest records.
	_batches.clear()
	print_verbose("Wilds: %d instances (%d destructible)" % [count, _harvestables.size()])


# --- Destructible / Harvestable Wilds ---------------------------------------------------

func _harvest_cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / HARVEST_CELL_SIZE), floori(at.z / HARVEST_CELL_SIZE))


func _get_director() -> Node:
	if _director == null and is_inside_tree():
		_director = get_tree().get_first_node_in_group("director")
	return _director


## Closest non-depleted tree/log/rock/boulder within interaction reach of `pos`.
func nearest_harvestable(pos: Vector3) -> Dictionary:
	var center := _harvest_cell(pos)
	var best := {}
	var best_dist := INF
	for x in range(-1, 2):
		for z in range(-1, 2):
			for key: String in _harvest_cells.get(center + Vector2i(x, z), []):
				var entry: Dictionary = _harvestables[key]
				if bool(entry["depleted"]) or bool(entry["cleared"]):
					continue
				var d := pos.distance_to(entry["pos"] as Vector3)
				if d <= float(entry["radius"]) and d < best_dist:
					best_dist = d
					best = entry
	return best


func interaction_info_for(entry: Dictionary) -> Dictionary:
	if entry.is_empty() or bool(entry.get("depleted", true)) or _get_director() == null or not bool(_director.call("is_running")):
		return {}
	var res: String = entry["resource"]
	var label := "Quebrar rocha / Mine rock"
	if res == "wood":
		label = "Recolher madeira do tronco / Gather wood from log" if bool(entry["fallen"]) else "Cortar árvore / Chop tree"
	return {
		"kind": "wild_harvest",
		"key": str(entry["key"]),
		"resource": res,
		"pos": entry["pos"],
		"radius": float(entry["radius"]),
		"priority": 0,
		"hold": 0.55,
		"text": label,
		"ok": true,
	}


## Árvore ou pedra de outro mapa (a neve monta as dela) entra na mesma regra de colher, salvar e
## rebrotar. `frame` é o lugar no mundo; `origin`, o do MultiMesh que a desenha.
func adopt(key: String, res: String, frame: Transform3D, origin: Vector3, mm: MultiMesh, idx: int, col: CollisionShape3D, reach: float, hits: int, fallen := false) -> void:
	if col != null:
		col.set_meta("wild_key", key)
	_harvestables[key] = {
		"key": key, "kind": key.get_slice("|", 0), "resource": res, "fallen": fallen, "pos": frame.origin,
		"frame": Transform3D(frame.basis, frame.origin - origin), "scale": frame.basis.get_scale().x,
		"mm": mm, "idx": idx, "collider": col, "radius": reach, "max_hits": hits, "hits_left": hits,
		"depleted": false, "cleared": false, "remains": null, "cold": true,
	}
	var cell := _harvest_cell(frame.origin)
	if not _harvest_cells.has(cell):
		_harvest_cells[cell] = []
	(_harvest_cells[cell] as Array).append(key)


## Há árvore ou pedra de colher a menos de `gap` (m) daqui?
func wild_within(at: Vector3, gap: float) -> bool:
	var center := _harvest_cell(at)
	for x in range(-1, 2):
		for z in range(-1, 2):
			for key: String in _harvest_cells.get(center + Vector2i(x, z), []):
				var other: Vector3 = _harvestables[key]["pos"]
				if Vector2(other.x - at.x, other.z - at.z).length() < gap:
					return true
	return false


func key_for_hit(collider: Object, shape_idx: int) -> String:
	if not collider is StaticBody3D or shape_idx < 0:
		return ""
	var body := collider as StaticBody3D
	var owner_id := body.shape_find_owner(shape_idx)
	if owner_id < 0:
		return ""
	var owner := body.shape_owner_get_owner(owner_id)
	if owner != null and owner.has_meta("wild_key"):
		return str(owner.get_meta("wild_key"))
	return ""


## Harvestable wild trees/rocks inside a melee swing arc (server).
func find_harvestables_in_arc(origin: Vector3, aim: Vector3, reach: float, half_arc_deg: float, limit := 2) -> Array[String]:
	var center := _harvest_cell(origin)
	var found: Array = []
	for x in range(-1, 2):
		for z in range(-1, 2):
			for key: String in _harvest_cells.get(center + Vector2i(x, z), []):
				var entry: Dictionary = _harvestables[key]
				if bool(entry["depleted"]) or bool(entry["cleared"]):
					continue
				var rel := (entry["pos"] as Vector3) - origin
				if not WorldTerrain.level_with(entry["pos"], origin, 2.2):
					continue
				rel.y = 0.0
				var dist := rel.length()
				if dist > reach + 0.65:
					continue
				if dist > 0.35 and rad_to_deg(aim.angle_to(rel)) > half_arc_deg:
					continue
				found.append([dist, key])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var out: Array[String] = []
	for pair: Array in found.slice(0, maxi(limit, 1)):
		out.append(str(pair[1]))
	return out


@rpc("any_peer", "call_local", "reliable")
func request_wild_harvest(key: String) -> void:
	if not multiplayer.is_server() or not _harvestables.has(key) or _get_director() == null or not bool(_director.call("is_running")):
		return
	var entry: Dictionary = _harvestables[key]
	if bool(entry["depleted"]) or bool(entry["cleared"]):
		return
	var sender := multiplayer.get_remote_sender_id()
	var player: Node3D = _director.call("player_for_peer", sender)
	if player == null or not player.call("is_alive"):
		return
	if player.global_position.distance_to(entry["pos"] as Vector3) > float(entry["radius"]) + 1.2:
		return
	hit_from_server(key, player)


func hit_from_server(key: String, player: Node3D) -> bool:
	if not multiplayer.is_server() or not _harvestables.has(key) or _get_director() == null or not bool(_director.call("is_running")):
		return false
	var entry: Dictionary = _harvestables[key]
	if bool(entry["depleted"]) or bool(entry["cleared"]):
		return false
	var res: String = entry["resource"]
	var hits_left := int(entry["hits_left"]) - 1
	var max_hits := int(entry["max_hits"])
	var amount := 1 + (int(_director.call("harvest_bonus", player, res)) if player != null else 0)
	if hits_left <= 0 and max_hits > 1:
		amount += 1
	amount = mini(amount, Data.DROP_MAX)
	_director.call("add_resource", res, amount, (entry["pos"] as Vector3) + Vector3(0, 1.6, 0))
	_sync_wild.rpc(key, hits_left, hits_left <= 0, true)
	return true


## Golpe de arma: lasca e derruba, mas não rende nada (a colheita é só por interação).
func attack_from_server(key: String) -> bool:
	if not multiplayer.is_server() or not _harvestables.has(key) or _get_director() == null or not bool(_director.call("is_running")):
		return false
	var entry: Dictionary = _harvestables[key]
	if bool(entry["depleted"]) or bool(entry["cleared"]):
		return false
	entry["attack_left"] = int(entry.get("attack_left", entry["max_hits"])) - 1
	_sync_wild.rpc(key, int(entry["hits_left"]), int(entry["attack_left"]) <= 0, true, false)
	return true


@rpc("authority", "call_local", "reliable")
func _sync_wild(key: String, hits: int, now_depleted: bool, with_fx: bool, gathered := true) -> void:
	if not _harvestables.has(key):
		return
	var entry: Dictionary = _harvestables[key]
	if bool(entry["cleared"]):
		return
	var was_depleted := bool(entry["depleted"])
	entry["hits_left"] = hits
	entry["depleted"] = now_depleted
	var mm: MultiMesh = entry["mm"]
	var idx: int = int(entry["idx"])
	var pos: Vector3 = entry["pos"]
	var col: CollisionShape3D = entry["collider"]
	var res: String = entry["resource"]
	if now_depleted:
		mm.set_instance_transform(idx, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(pos.x, -100.0, pos.z)))
		if col != null:
			col.set_deferred("disabled", true)
		_show_remains(entry, true)
	else:
		mm.set_instance_transform(idx, entry["frame"] as Transform3D)
		if col != null:
			col.set_deferred("disabled", false)
		_show_remains(entry, false)
	if with_fx:
		var fx_kind := "wood" if res == "wood" else "stone"
		PixelFx.emit(self, pos + Vector3(0, 0.9, 0), fx_kind)
		var sm := get_node_or_null("/root/SoundManager")
		if sm != null:
			sm.call("harvest", res, pos + Vector3(0, 0.9, 0), now_depleted and not was_depleted)
		if not now_depleted:
			var base_frame: Transform3D = entry["frame"]
			var tilt := 0.08 * (1.0 if randf() < 0.5 else -1.0)
			var tween := create_tween()
			tween.tween_method(func(a: float) -> void:
				if not bool(entry["depleted"]) and not bool(entry["cleared"]):
					mm.set_instance_transform(idx, Transform3D(base_frame.basis.rotated(Vector3.FORWARD, a), base_frame.origin))
			, 0.0, tilt, 0.06)
			tween.tween_method(func(a: float) -> void:
				if not bool(entry["depleted"]) and not bool(entry["cleared"]):
					mm.set_instance_transform(idx, Transform3D(base_frame.basis.rotated(Vector3.FORWARD, a), base_frame.origin))
			, tilt, 0.0, 0.12)
		elif gathered and not was_depleted:
			PixelFx.emit(self, pos + Vector3(0, 1.1, 0), "collect")


func _show_remains(entry: Dictionary, show: bool) -> void:
	if not show:
		if entry["remains"] != null and is_instance_valid(entry["remains"]):
			(entry["remains"] as Node3D).visible = false
		return
	if entry["remains"] == null or not is_instance_valid(entry["remains"]):
		if _remains_root == null:
			return
		var stump := Node3D.new()
		stump.position = entry["pos"] as Vector3
		_remains_root.add_child(stump)
		if str(entry["resource"]) == "wood" and not bool(entry["fallen"]):
			var bark := LowPoly.material("#5e422e")
			var ring := LowPoly.material("#c9a77a")
			LowPoly.loft(stump, bark, [Vector4(0.0, 0.26, 0.26, 0), Vector4(0.28, 0.22, 0.22, 0)], 7)
			LowPoly.loft(stump, ring, [Vector4(0.28, 0.2, 0.2, 0), Vector4(0.3, 0.19, 0.19, 0)], 7)
			if entry.has("cold"):
				LowPoly.loft(stump, LowPoly.material("#eef6ff"), [Vector4(-0.1, 0.52, 0.48, 0), Vector4(0.06, 0.34, 0.32, 0), Vector4(0.11, 0.24, 0.24, 0)], 9)
		elif str(entry["resource"]) == "stone" and float(entry["scale"]) >= 0.45:
			var gravel := LowPoly.material("#9db0c8" if entry.has("cold") else "#7d8187")
			for i in 4:
				LowPoly.box(stump, gravel, Vector3(0.22, 0.12, 0.2), Vector3(cos(i * 1.7) * 0.3, 0.05, sin(i * 1.7) * 0.3), Vector3(0, i * 37.0, 8.0))
		entry["remains"] = stump
	(entry["remains"] as Node3D).visible = true


func regrow_all() -> void:
	if not multiplayer.is_server():
		return
	for key: String in _harvestables:
		var entry: Dictionary = _harvestables[key]
		if bool(entry["cleared"]):
			continue
		entry.erase("attack_left")
		if bool(entry["depleted"]) or int(entry["hits_left"]) < int(entry["max_hits"]):
			_sync_wild.rpc(key, int(entry["max_hits"]), false, false)


func reset_all() -> void:
	for key: String in _harvestables:
		var entry: Dictionary = _harvestables[key]
		if bool(entry["cleared"]):
			continue
		entry.erase("attack_left")
		if bool(entry["depleted"]) or int(entry["hits_left"]) < int(entry["max_hits"]):
			_sync_wild(key, int(entry["max_hits"]), false, false)


func depleted_keys() -> Array[String]:
	var out: Array[String] = []
	for key: String in _harvestables:
		var entry: Dictionary = _harvestables[key]
		if bool(entry["depleted"]) and not bool(entry["cleared"]):
			out.append(key)
	return out


func apply_depleted(keys: Array) -> void:
	var wanted := {}
	for k: Variant in keys:
		if k is String:
			wanted[k] = true
	for key: String in _harvestables:
		var entry: Dictionary = _harvestables[key]
		if bool(entry["cleared"]):
			continue
		var dep: bool = wanted.has(key)
		if dep != bool(entry["depleted"]):
			_sync_wild(key, 0 if dep else int(entry["max_hits"]), dep, false)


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
	return FlowerMesh.clump(petal, stem_height)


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


# --- Litoral e cachoeira -------------------------------------------------------------
# A faixa entre a Baixada (z 258) e o mar, e o vale da Cachoeira da Nascente,
# ficavam com o chão liso. Plantas do bioma, nada em trilha, cais, água ou casa.

const FALLS := Vector3(-45, 0, -176)
const FALLS_AREA := Rect2(-96.0, -236.0, 100.0, 98.0)
const HARBOR_ROAD := [Vector3(0, 0, 225), Vector3(10, 0, 250), Vector3(24, 0, 278), Vector3(18, 0, 307)]


## Vegetação dos lugares novos e dos dois cantos do norte, que eram chão liso.
func _build_far_meshes() -> void:
	var leafy := _foliage_material()
	var builder := MeshBuilder.new()
	_register("gold_tree", builder.build(&"Oak", 3517, Color("#b9b83c")), leafy, true, TREE_RANGE, 0.36)
	_register("gold_bush", builder.build(&"Shrub", 3529, Color("#a8b040")), _ground_material(0.045, 0.3), true, SMALL_RANGE + 24.0, 0.0)
	_register("plume", _grass_mesh(Color("#8b8a4a"), Color("#f0e6b4"), 0.95), _ground_material(0.1, 0.45), false, SMALL_RANGE, 0.0)
	if Stylized.available():
		_meshes["gold_tree"] = Stylized.mesh("CommonTree_3", 4.1, true, Color(2.3, 1.9, 0.42))
		_materials["gold_tree"] = null
		_meshes["gold_bush"] = Stylized.mesh("Bush_Common", 1.1, false, Color(1.9, 1.65, 0.45))
		_materials["gold_bush"] = null


func _far_free(p: Vector3, tall: bool) -> bool:
	if WorldTerrain.slope_deg(p.x, p.z) > (24.0 if tall else 33.0) or WorldTerrain.height_at(p.x, p.z) < 0.1:
		return false
	if absf(p.x - RIVER_X) < 6.2 or not FarPlaces.plant_free(p, tall):
		return false
	# Fora dos lugares, as trilhas e clareiras antigas continuam valendo.
	for c: Vector4 in _clear:
		if Vector2(p.x - c.x, p.z - c.z).length() < c.w:
			return false
	return not _route_distance.is_valid() or float(_route_distance.call(p)) >= (3.6 if tall else 1.8)


func _scatter_far() -> void:
	var tree_scale: float = preload("res://scripts/world/nature_assets.gd").TREE_SCALE
	var areas: Array[Rect2] = [Rect2(-226, -221, 130, 83), Rect2(4, -221, 142, 83), Rect2(-226, 78, 72, 72), Rect2(-226, 172, 74, 70)]
	for area in areas:
		var z := area.position.y
		while z <= area.end.y:
			var x := area.position.x
			while x <= area.end.x:
				var p := Vector3(x + _rng.randf_range(-2.0, 2.0), 0, z + _rng.randf_range(-2.0, 2.0))
				x += 6.4
				var site := FarPlaces.site_at(p)
				if site.is_empty() and p.z > -138.0 or not _far_free(p, true):
					continue
				var kind := biome(p)
				var chance: float = {"mist": 0.55, "tower": 0.4, "abbey": 0.3, "mill": 0.4, "pass": 0.48}.get(site, {"forest": 0.48, "meadow": 0.04, "grass": 0.13, "rocky": 0.05}[kind])
				if _rng.randf() > chance:
					continue
				var size := _rng.randf_range(0.85, 1.3) * tree_scale
				match site:
					"mist":
						_put("pine_a" if _rng.randf() < 0.6 else "pine_b", p, size * _rng.randf_range(1.05, 1.35), _rng.randf() * TAU)
						for i in 3:
							_put("fern", _near(p, 1.7), _rng.randf_range(1.0, 1.8), _rng.randf() * TAU)
						if _rng.randf() < 0.3:
							_put("mushroom_red", _near(p, 1.2), _rng.randf_range(1.6, 2.6), 0.0)
					"pass":
						_put(["pine_a", "pine_b", "pine_c"][_rng.randi() % 3], p, size * _rng.randf_range(1.05, 1.3), _rng.randf() * TAU)
					"tower":
						_put(["pine_a", "pine_b", "pine_c", "oak_a", "oak_c"][_rng.randi() % 5], p, size * 0.9, _rng.randf() * TAU)
					"abbey":
						_put(["oak_b", "birch", "blossom"][_rng.randi() % 3], p, size * 0.9, _rng.randf() * TAU)
					"mill":
						_put(["oak_a", "oak_b", "birch", "pine_c"][_rng.randi() % 4], p, size * 0.85, _rng.randf() * TAU)
					_:
						_add_tree(p, kind)
			z += 6.4
		z = area.position.y
		while z <= area.end.y:
			var x := area.position.x
			while x <= area.end.x:
				var p := Vector3(x + _rng.randf_range(-0.9, 0.9), 0, z + _rng.randf_range(-0.9, 0.9))
				x += 2.0
				var site := FarPlaces.site_at(p)
				if site.is_empty() and p.z > -138.0 or not _far_free(p, false):
					continue
				_far_cover(p, site)
			z += 2.0
	_plant_hills(tree_scale)


# --- Brejo ------------------------------------------------------------------------------

func _build_swamp_meshes() -> void:
	var soft := _ground_material(0.05, 0.4)
	for spec: Array in [["swamp_a", "TwistedTree_1", 4.6, Color("#a3a071"), 9, 60], ["swamp_b", "DeadTree_1", 4.2, Color("#a89f88"), 9, 46], ["swamp_c", "TwistedTree_5", 4.9, Color("#b0a673"), 10, 64], ["swamp_dead", "DeadTree_3", 4.4, Color("#9a9482"), 8, 40]]:
		var mesh := SwampFlora.tree(spec[1], spec[2], spec[3], hash(spec[0]) % 9999, spec[4], spec[5]) if Stylized.available() else null
		_register(spec[0], mesh if mesh != null else _meshes["dead"], null if mesh != null else _materials["dead"], true, TREE_RANGE, 0.34)
	_register("swamp_cattail", SwampFlora.cattail(), _ground_material(0.08, 0.5), true, SMALL_RANGE + 16.0, 0.0)
	_register("swamp_sedge", _grass_mesh(Color("#262f17"), Color("#7f8340"), 0.95), soft, false, SMALL_RANGE + 6.0, 0.0)
	_register("swamp_moss", _grass_mesh(Color("#2b3818"), Color("#5f7430"), 0.34), soft, false, GRASS_RANGE, 0.0)
	var painted := StandardMaterial3D.new()
	painted.vertex_color_use_as_albedo = true
	painted.vertex_color_is_srgb = true
	painted.roughness = 0.55
	painted.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rotten := StandardMaterial3D.new()
	rotten.vertex_color_use_as_albedo = true
	rotten.vertex_color_is_srgb = true
	rotten.roughness = 0.95
	_register("swamp_log", SwampFlora.log_(), rotten, true, SMALL_RANGE + 24.0, 0.0)
	_register("swamp_pad", SwampFlora.pad(), painted, false, SMALL_RANGE + 16.0, 0.0)
	_register("swamp_leaf", _fern_mesh(), soft, true, SMALL_RANGE + 10.0, 0.0)
	if Stylized.available():
		_meshes["swamp_leaf"] = Stylized.mesh("Fern_1", 0.62, false, Color("#a9ad78"))
		_materials["swamp_leaf"] = null


## Charcos, ilhotas e lama entre a estrada do sul e a Toca do Brejo. A câmera olha para
## noroeste: árvore grande logo ao sul de trilha taparia o caminho, então ali ela não nasce.
func _scatter_swamp() -> void:
	var tree_scale: float = preload("res://scripts/world/nature_assets.gd").TREE_SCALE
	var c := FarPlaces.SWAMP
	var trunks: Array[Vector2] = []
	var tall := func(p: Vector2, kind: String, size: float) -> void:
		trunks.append(p)
		_put(kind, Vector3(p.x, 0, p.y), size * tree_scale, _rng.randf() * TAU)
	for islet: Vector3 in FarPlaces.SWAMP_ISLETS:
		tall.call(Vector2(islet.x, islet.y), ["swamp_a", "swamp_dead", "swamp_c", "swamp_b"][trunks.size() % 4], _rng.randf_range(0.95, 1.15))
	for i in 420:
		var p := c + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * 33.0
		var pick := _rng.randf()
		var size := _rng.randf_range(0.72, 1.12)
		if trunks.size() >= 27 or FarPlaces.swamp_at(p.x, p.y) < 0.15 or not _swamp_clear(p, 3.4):
			continue
		# Copa na frente da trilha, do ponto de vista da câmera.
		if FarPlaces.swamp_trail(p + Vector2(-4.0, -4.0)) < 3.2 or FarPlaces.swamp_walk(p + Vector2(-4.0, -4.0)) < 3.0:
			continue
		if trunks.any(func(q: Vector2) -> bool: return q.distance_to(p) < 6.4):
			continue
		tall.call(p, ["swamp_dead", "swamp_b", "swamp_a", "swamp_b", "swamp_dead", "swamp_c"][int(pick * 97.0) % 6], size)
	# Saia de cada tronco: folhas largas, cogumelos e às vezes um tronco caído.
	for q: Vector2 in trunks:
		for i in 3:
			_swamp_put("swamp_leaf", q + _around(1.9), _rng.randf_range(0.7, 1.35))
		if _rng.randf() < 0.45:
			for i in 4:
				_swamp_put("mushroom_brown", q + _around(1.3), _rng.randf_range(1.2, 2.2))
		if _rng.randf() < 0.35:
			_swamp_put("swamp_log", q + _around(3.4), _rng.randf_range(0.9, 1.5), 2.2)
	# Chão de lama: capim ralo em moitas; tabua na beira d'água; folhas boiando no fundo.
	var z := c.y - 33.0
	while z <= c.y + 33.0:
		var x := c.x - 33.0
		while x <= c.x + 33.0:
			var p := Vector2(x, z) + _around(0.8)
			var roll := _rng.randf()
			x += 1.5
			if FarPlaces.swamp_at(p.x, p.y) < 0.08:
				continue
			var h := WorldTerrain.height_at(p.x, p.y)
			if h < -0.22:
				if roll < 0.13:
					for i in _rng.randi_range(2, 5):
						var pad := p + _around(0.9)
						if WorldTerrain.height_at(pad.x, pad.y) < -0.12:
							var s := _rng.randf_range(0.55, 1.35)
							_put("swamp_pad", Vector3(pad.x, 0.058 + 0.004 * i, pad.y), s, _rng.randf() * TAU)
							if _rng.randf() < 0.16:
								_put("lily_flower", Vector3(pad.x, 0.07, pad.y), 1.7, _rng.randf() * TAU)
				elif roll > 0.985:
					water_spots.append(Vector3(p.x, 0.05, p.y))
			elif h < 0.09:
				if roll < 0.52:
					for i in _rng.randi_range(1, 3):
						_swamp_put("swamp_cattail", p + _around(0.6), _rng.randf_range(0.75, 1.25), 2.4)
				elif roll < 0.80:
					_swamp_put("swamp_sedge", p, _rng.randf_range(0.9, 1.4))
			else:
				if roll < 0.42:
					for i in 2:
						_swamp_put("swamp_moss", p + _around(0.7), _rng.randf_range(1.0, 1.6))
				elif roll < 0.62:
					_swamp_put("swamp_sedge", p, _rng.randf_range(0.7, 1.25))
				elif roll < 0.67:
					_swamp_put("swamp_leaf", p, _rng.randf_range(0.5, 1.0))
				elif roll < 0.69:
					_swamp_put("stone", p, _rng.randf_range(0.28, 0.45))
				elif roll > 0.99:
					meadow_spots.append(Vector3(p.x, 0, p.y))      # vaga-lumes
		z += 1.5


func _around(spread: float) -> Vector2:
	return Vector2(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread))


func _swamp_put(kind: String, p: Vector2, size: float, margin := 1.9) -> void:
	if _swamp_clear(p, margin):
		_put(kind, Vector3(p.x, 0, p.y), size, _rng.randf() * TAU)


## Longe das trilhas, da passarela, do bote (far_place_swamp.gd) e da boca da Toca.
func _swamp_clear(p: Vector2, margin: float) -> bool:
	return FarPlaces.swamp_trail(p) > margin and FarPlaces.swamp_walk(p) > margin \
			and p.distance_to(Vector2(-134.0, 182.0)) > 9.0 + margin and p.distance_to(FarPlaces.SWAMP_BOAT) > 1.0 + margin


func _far_cover(p: Vector3, site: String) -> void:
	var r := _rng.randf()
	match site:
		"mist":
			for i in _rng.randi_range(3, 5):
				_put("grass_dark" if _rng.randf() < 0.6 else "grass", _near(p, 0.9), _rng.randf_range(1.0, 1.5), _rng.randf() * TAU)
			if r < 0.3:
				_put("fern", _near(p, 0.7), _rng.randf_range(1.0, 1.8), _rng.randf() * TAU)
			elif r < 0.36:
				_put("mushroom_brown", _near(p, 0.7), _rng.randf_range(1.0, 1.9), 0.0)
			elif r < 0.39:
				_put("stone", p, _rng.randf_range(0.3, 0.46), _rng.randf() * TAU)
		"tower", "abbey":
			for i in _rng.randi_range(3, 6):
				_put("grass" if _rng.randf() < 0.6 else "grass_tall", _near(p, 0.95), _rng.randf_range(0.9, 1.3), _rng.randf() * TAU)
			if r < 0.24:
				for i in _rng.randi_range(2, 4):
					_put("flower_#f4f1e6", _near(p, 0.8), _rng.randf_range(1.2, 1.8), _rng.randf() * TAU)
			elif r < 0.29:
				_put("flower_#e2574c" if site == "tower" else "flower_#f3d262", _near(p, 0.8), _rng.randf_range(1.4, 2.0), 0.0)
			elif r < 0.32:
				_put("shrub", p, _rng.randf_range(0.6, 1.0), _rng.randf() * TAU)
		"mill":
			for i in _rng.randi_range(2, 4):
				_put("grass", _near(p, 0.95), _rng.randf_range(0.9, 1.3), _rng.randf() * TAU)
			if r < 0.12:
				_put(["flower_#f3d262", "flower_#6fa8ec", "flower_#f39ac0"][_rng.randi() % 3], _near(p, 0.8), _rng.randf_range(1.3, 1.9), 0.0)
		_:
			_ground_cover(p, biome(p))


## Colinas do Bule: copas douradas em grupos e canteiros brancos sobre a relva aparada.
func _plant_hills(tree_scale: float) -> void:
	for group: Array in [[Vector3(86, 0, 188), 4], [Vector3(82, 0, 208), 4], [Vector3(93, 0, 231), 3], [Vector3(120, 0, 231), 4], [Vector3(136, 0, 206), 4], [Vector3(134, 0, 186), 3], [Vector3(112, 0, 178), 4], [Vector3(96, 0, 177), 3]]:
		for i in int(group[1]):
			var at: Vector3 = group[0] + Vector3(_rng.randf_range(-3.6, 3.6), 0, _rng.randf_range(-3.6, 3.6))
			if FarPlaces.route_distance(at) < 3.0 or Vector2(at.x - 106.0, at.z - 229.0).length() < 9.5:
				continue
			_put("gold_tree" if i < 2 else "gold_bush", at, _rng.randf_range(0.6, 0.85) * tree_scale if i < 2 else _rng.randf_range(1.2, 1.9), _rng.randf() * TAU)
			for k in 3:
				_put("gold_bush", _near(at, 2.4), _rng.randf_range(0.8, 1.5), _rng.randf() * TAU)
				_put("plume", _near(at, 3.2), _rng.randf_range(0.9, 1.4), _rng.randf() * TAU)
	for drift: Vector3 in [Vector3(113, 0, 200), Vector3(122, 0, 207), Vector3(106, 0, 213), Vector3(100, 0, 189), Vector3(116, 0, 222), Vector3(90, 0, 214), Vector3(130, 0, 199)]:
		for i in 46:
			var at := drift + Vector3(_rng.randf_range(-4.5, 4.5), 0, 0).rotated(Vector3.UP, drift.x) + Vector3(_rng.randf_range(-0.9, 0.9), 0, _rng.randf_range(-0.9, 0.9))
			if FarPlaces.route_distance(at) > 1.7:
				_put("flower_#f4f1e6" if i % 5 else "flower_#b78be0", at, _rng.randf_range(1.2, 1.9), _rng.randf() * TAU)


func _build_shore_meshes() -> void:
	var leafy := _foliage_material()
	var painted := StandardMaterial3D.new()
	painted.vertex_color_use_as_albedo = true
	painted.roughness = 0.92
	_register("palm_a", _palm_mesh(71, 6.4, 0.22), leafy, true, TREE_RANGE, 0.34)
	await WorldBuild.breathe()
	_register("palm_b", _palm_mesh(83, 5.2, 0.34), leafy, true, TREE_RANGE, 0.34)
	await WorldBuild.breathe()
	var dune := _ground_material(0.11, 0.5)
	_register("grass_dune", _grass_mesh(Color("#7b7a43"), Color("#dccf8e"), 0.78), dune, false, GRASS_RANGE - 8.0, 0.0)
	await WorldBuild.breathe()
	_register("grass_salt", _grass_mesh(Color("#4f6a3c"), Color("#a9b878"), 0.5), dune, false, GRASS_RANGE - 8.0, 0.0)
	await WorldBuild.breathe()
	_register("shell", _shell_mesh(), painted, false, SMALL_RANGE - 14.0, 0.0)
	await WorldBuild.breathe()
	_register("starfish", _starfish_mesh(), painted, false, SMALL_RANGE - 14.0, 0.0)
	await WorldBuild.breathe()
	_register("driftwood", _driftwood_mesh(), painted, true, SMALL_RANGE + 20.0, 0.0)
	await WorldBuild.breathe()
	_register("beach_rock", _pebble_mesh(), LowPoly.material("#a49a86"), true, TREE_RANGE, 0.0)
	await WorldBuild.breathe()
	_register("beach_plant", _fern_mesh(), _ground_material(0.06, 0.35), true, SMALL_RANGE + 10.0, 0.0)
	await WorldBuild.breathe()
	_register("beach_plant_b", _fern_mesh(), _ground_material(0.06, 0.35), true, SMALL_RANGE + 10.0, 0.0)
	await WorldBuild.breathe()
	_register("moss_rock", _pebble_mesh(), LowPoly.material("#6d7a52"), true, TREE_RANGE, 0.55)
	await WorldBuild.breathe()
	if Stylized.available():
		_meshes["beach_rock"] = Stylized.rock(1, Vector3(1.5, 0.85, 1.25), false, Color("#e2d6bd"))
		_materials["beach_rock"] = null
		_meshes["moss_rock"] = Stylized.rock(2, Vector3(1.7, 1.05, 1.4), false, Color("#9fb27c"))
		_materials["moss_rock"] = null
		_meshes["beach_plant"] = Stylized.mesh("Plant_1", 1.05, false, Color("#c4d68e"))
		_materials["beach_plant"] = null
		_meshes["beach_plant_b"] = Stylized.mesh("Plant_1", 0.65, false, Color("#e6e2a2"))
		_materials["beach_plant_b"] = null


func _distance_to_harbor_road(p: Vector3) -> float:
	var flat := Vector2(p.x, p.z)
	var best := INF
	for i in range(1, HARBOR_ROAD.size()):
		var a := Vector2(HARBOR_ROAD[i - 1].x, HARBOR_ROAD[i - 1].z)
		var b := Vector2(HARBOR_ROAD[i].x, HARBOR_ROAD[i].z)
		best = minf(best, flat.distance_to(Geometry2D.get_closest_point_to_segment(flat, a, b)))
	return best


## Chão seco do litoral, longe de trilha, porto e água.
func shore_free(p: Vector3, margin: float) -> bool:
	if p.x < WEST_X or p.x > HALF.x or p.z <= SOUTH_Z:
		return false
	if p.z > WorldTerrain.coast_z(p.x) - 0.6:
		return false
	var surface := WorldTerrain.water_surface_at(p)
	if not is_nan(surface) and WorldTerrain.height_at(p.x, p.z) < surface + 0.05:
		return false
	if WorldTerrain.is_water_walkway(p):
		return false
	if WorldTerrain.QUAY.grow(4.5).has_point(Vector2(p.x, p.z)):
		return false
	if Vector2(p.x + 15.0, p.z - 301.0).length() < 7.0:  # casa do pescador
		return false
	if absf(p.x - RIVER_X) < river_clear(p.z):
		return false
	for c: Vector4 in _clear:
		if Vector2(p.x - c.x, p.z - c.z).length() < c.w:
			return false
	if _distance_to_harbor_road(p) < margin + 0.6:
		return false
	if _route_distance.is_valid() and float(_route_distance.call(p)) < margin:
		return false
	return true


func river_clear(z: float) -> float:
	return WorldTerrain.river_radius(z) + 1.4


func _scatter_coast() -> void:
	# Árvores (palmeiras) e pedras grandes numa grade larga.
	var z := SOUTH_Z + 2.0
	while z < 340.0:
		var x := WEST_X
		while x <= HALF.x:
			var p := Vector3(x + _rng.randf_range(-2.4, 2.4), 0, z + _rng.randf_range(-2.4, 2.4))
			x += 7.0
			if not shore_free(p, 3.4):
				continue
			var inland := WorldTerrain.coast_z(p.x) - p.z
			var grove := _forest.get_noise_2d(p.x * 1.6, p.z * 1.6)
			var chance := 0.1 + clampf(grove + 0.1, 0.0, 0.5) * 0.6
			if inland < 5.0:
				chance *= 0.25
			elif inland > 48.0:
				chance *= 0.6
			if _rng.randf() < chance:
				var kind: String = "palm_a" if _rng.randf() < 0.55 else "palm_b"
				_put(kind, p, _rng.randf_range(0.85, 1.2), _rng.randf() * TAU)
				# Um ou dois filhotes de palmeira e moita no pé.
				if _rng.randf() < 0.35:
					_put("palm_b", p + Vector3(_rng.randf_range(-2.6, 2.6), 0, _rng.randf_range(-2.6, 2.6)), _rng.randf_range(0.55, 0.75), _rng.randf() * TAU)
				for i in _rng.randi_range(1, 3):
					_put("beach_plant" if _rng.randf() < 0.6 else "beach_plant_b", _near(p, 1.6), _rng.randf_range(0.9, 1.4), _rng.randf() * TAU)
			elif inland < 14.0 and _rng.randf() < 0.06:
				_put("beach_rock", p, _rng.randf_range(0.7, 1.6), _rng.randf() * TAU)
				for i in _rng.randi_range(2, 4):
					_put("pebble", _near(p, 1.4), _rng.randf_range(0.8, 1.7), _rng.randf() * TAU)
			elif inland >= 14.0 and _rng.randf() < 0.035:
				_put("boulder", p, _rng.randf_range(0.6, 1.3), _rng.randf() * TAU)
			elif inland < 22.0 and _rng.randf() < 0.05:
				_put("driftwood", p, _rng.randf_range(0.7, 1.15), _rng.randf() * TAU)
		z += 7.0
	# Cobertura do chão: da areia molhada até o capim da restinga.
	z = SOUTH_Z + 1.0
	while z < 340.0:
		var x := WEST_X
		while x <= HALF.x:
			var p := Vector3(x + _rng.randf_range(-1.0, 1.0), 0, z + _rng.randf_range(-1.0, 1.0))
			x += 2.2
			if not shore_free(p, 1.8):
				continue
			_shore_cover(p, WorldTerrain.coast_z(p.x) - p.z)
		z += 2.2
	# Rochas na linha da água, onde a onda quebra.
	var x := WEST_X
	while x <= HALF.x:
		var at := Vector3(x, 0, WorldTerrain.coast_z(x) - _rng.randf_range(0.5, 2.2))
		x += _rng.randf_range(5.0, 11.0)
		if _rng.randf() < 0.45 and shore_free(at + Vector3(0, 0, -1.0), 2.0) and not WorldTerrain.QUAY.grow(8.0).has_point(Vector2(at.x, at.z)):
			_put("beach_rock", at, _rng.randf_range(0.6, 1.5), _rng.randf() * TAU)
			if _rng.randf() < 0.5:
				_put("beach_rock", _near(at, 1.4), _rng.randf_range(0.35, 0.7), _rng.randf() * TAU)


func _shore_cover(p: Vector3, inland: float) -> void:
	if inland < 4.0:
		# Areia molhada: conchas, estrelas, seixos e madeira que a maré deixou.
		var r := _rng.randf()
		if r < 0.012:
			_put("driftwood", p, _rng.randf_range(0.7, 1.2), _rng.randf() * TAU)
		elif r < 0.03:
			_put("beach_rock", p, _rng.randf_range(0.4, 0.9), _rng.randf() * TAU)
		elif r < 0.2:
			for i in _rng.randi_range(1, 3):
				_put("shell", _near(p, 0.9), _rng.randf_range(0.8, 1.5), _rng.randf() * TAU)
		elif r < 0.25:
			_put("starfish", _near(p, 0.8), _rng.randf_range(0.8, 1.3), _rng.randf() * TAU)
		elif r < 0.34:
			for i in _rng.randi_range(1, 3):
				_put("pebble", _near(p, 0.9), _rng.randf_range(0.6, 1.4), _rng.randf() * TAU)
		return
	var dune := _meadow.get_noise_2d(p.x * 1.4, p.z * 1.4)
	if inland < 16.0:
		# Dunas: touceiras de capim alto e ralo, salpicadas de conchas.
		if dune > -0.15 or _rng.randf() < 0.3:
			for i in _rng.randi_range(1, 3):
				_put("grass_dune", _near(p, 1.0), _rng.randf_range(1.0, 1.6), _rng.randf() * TAU)
		var r := _rng.randf()
		if r < 0.008:
			_put("driftwood", p, _rng.randf_range(0.7, 1.15), _rng.randf() * TAU)
		elif r < 0.08:
			_put("shell", _near(p, 0.9), _rng.randf_range(0.8, 1.4), _rng.randf() * TAU)
		elif r < 0.12:
			_put("beach_plant_b", _near(p, 0.6), _rng.randf_range(0.8, 1.2), _rng.randf() * TAU)
		elif r < 0.15:
			_put("flower_#f3d262", _near(p, 0.6), _rng.randf_range(1.2, 1.7), _rng.randf() * TAU)
		return
	# Restinga: capim salgado, moitas, flores amarelas e brancas, arbustos.
	for i in _rng.randi_range(1, 3):
		_put("grass_salt" if _rng.randf() < 0.6 else "grass_dune", _near(p, 1.0), _rng.randf_range(1.0, 1.55), _rng.randf() * TAU)
	var r := _rng.randf()
	if r < 0.12:
		var colour: String = ["#f3d262", "#f4f1e6", "#f39ac0"][int(floor((dune + 1.0) * 1.5)) % 3]
		for i in _rng.randi_range(2, 4):
			_put("flower_" + colour, _near(p, 0.9), _rng.randf_range(1.3, 1.9), _rng.randf() * TAU)
	elif r < 0.2:
		_put("beach_plant" if _rng.randf() < 0.5 else "shrub", p, _rng.randf_range(0.8, 1.2), _rng.randf() * TAU)
	elif r < 0.23:
		_put("shrub_berry", p, _rng.randf_range(0.7, 1.0), _rng.randf() * TAU)
	elif r < 0.26:
		for i in _rng.randi_range(1, 3):
			_put("pebble", _near(p, 0.8), _rng.randf_range(0.7, 1.5), _rng.randf() * TAU)
	elif r < 0.27 and _rng.randf() < 0.5:
		meadow_spots.append(p)


## Vale da cachoeira: chão seco, fora da água, das trilhas e da passagem atrás da queda.
func falls_free(p: Vector3, margin: float, solid := false) -> bool:
	if not FALLS_AREA.has_point(Vector2(p.x, p.z)):
		return false
	var surface := WorldTerrain.water_surface_at(p)
	var ground := WorldTerrain.height_at(p.x, p.z)
	if not is_nan(surface) and ground < surface + 0.08:
		return false
	# Margem do poço e do rio de cima (a água mede pelo raio do shader).
	if Vector2((p.x - FALLS.x) / 13.0, (p.z + 174.0) / 16.0).length() < 1.0:
		return false
	if Vector2((p.x + 45.0) / 6.8, (p.z + 207.0) / 17.2).length() < 1.0 or (absf(p.x + 45.0) < 5.6 and p.z > -198.0 and p.z < -189.0):
		return false
	if p.z > -178.0 and absf(p.x - RIVER_X) < WorldTerrain.river_radius(p.z) + 0.9:
		return false
	if _in_falls_passage(p, solid):
		return false
	for c: Vector4 in _clear:
		if Vector2(p.x - c.x, p.z - c.z).length() < c.w:
			return false
	if _route_distance.is_valid() and float(_route_distance.call(p)) < margin:
		return false
	return true


## Passagem seca atrás da queda até o baú escondido. Na entrada leste, planta baixa
## pode; pedra e árvore, que barram o caminho, não.
func _in_falls_passage(p: Vector3, solid: bool) -> bool:
	if p.x > -52.0 and p.x < -32.0 and p.z > -190.0 and p.z < -175.0:
		return true
	return solid and p.x >= -32.0 and p.x < -24.0 and p.z > -188.0 and p.z < -176.0


func _scatter_falls() -> void:
	# Árvores do bioma (pinheiros ao norte, carvalhos e bétulas), mais densas longe da água.
	var z := FALLS_AREA.position.y
	while z <= FALLS_AREA.end.y:
		var x := FALLS_AREA.position.x
		while x <= FALLS_AREA.end.x:
			var p := Vector3(x + _rng.randf_range(-2.2, 2.2), 0, z + _rng.randf_range(-2.2, 2.2))
			x += 6.4
			if not falls_free(p, 3.6, true) or WorldTerrain.slope_deg(p.x, p.z) > 24.0:
				continue
			var from_pool := Vector2((p.x - FALLS.x) / 13.0, (p.z + 174.0) / 16.0).length()
			var chance := 0.22 if from_pool < 1.7 else 0.42
			if _rng.randf() > chance:
				continue
			var roll := _rng.randf()
			var tree: String = "pine_a" if roll < 0.3 else ("pine_b" if roll < 0.5 else (["oak_a", "oak_c", "birch"][_rng.randi() % 3] if roll < 0.92 else "dead"))
			_put(tree, p, _rng.randf_range(0.85, 1.3) * preload("res://scripts/world/nature_assets.gd").TREE_SCALE, _rng.randf() * TAU)
			for i in _rng.randi_range(1, 3):
				_put("fern", _near(p, 1.6), _rng.randf_range(0.9, 1.5), _rng.randf() * TAU)
		z += 6.4
	# Chão: musgo, samambaia, capim escuro, flores e cogumelos.
	z = FALLS_AREA.position.y
	while z <= FALLS_AREA.end.y:
		var x := FALLS_AREA.position.x
		while x <= FALLS_AREA.end.x:
			var p := Vector3(x + _rng.randf_range(-0.9, 0.9), 0, z + _rng.randf_range(-0.9, 0.9))
			x += 2.0
			if not falls_free(p, 1.7):
				continue
			var damp := 1.0 - clampf((Vector2((p.x - FALLS.x) / 13.0, (p.z + 174.0) / 16.0).length() - 1.0) / 1.6, 0.0, 1.0)
			for i in _rng.randi_range(2, 4):
				_put("grass_dark" if _rng.randf() < 0.6 else "grass_tall", _near(p, 0.9), _rng.randf_range(0.9, 1.4), _rng.randf() * TAU)
			var r := _rng.randf()
			if r < 0.16 + damp * 0.22:
				_put("fern", _near(p, 0.8), _rng.randf_range(0.9, 1.6), _rng.randf() * TAU)
			elif r < 0.3 + damp * 0.1:
				var colour: String = ["#f4f1e6", "#6fa8ec", "#b78be0", "#f39ac0"][int(floor((_meadow.get_noise_2d(p.x * 2.0, p.z * 2.0) + 1.0) * 2.0)) % 4]
				for i in _rng.randi_range(2, 5):
					_put("flower_" + colour, _near(p, 0.9), _rng.randf_range(1.3, 2.0), _rng.randf() * TAU)
			elif r < 0.36:
				for i in _rng.randi_range(2, 4):
					_put("mushroom_brown" if _rng.randf() < 0.6 else "mushroom_red", _near(p, 0.7), _rng.randf_range(0.8, 1.5), _rng.randf() * TAU)
			elif r < 0.4 and falls_free(p, 2.6, true):
				_put("moss_rock", p, _rng.randf_range(0.5, 1.1), _rng.randf() * TAU)
			elif r < 0.43:
				_put("shrub", p, _rng.randf_range(0.7, 1.1), _rng.randf() * TAU)
			elif r < 0.46 and _rng.randf() < 0.5:
				meadow_spots.append(p)
		z += 2.0
	# Anel do poço: pedras com musgo, juncos e samambaias colados na margem.
	for i in 64:
		var angle := TAU * i / 64.0 + _rng.randf_range(-0.04, 0.04)
		var edge := Vector3(FALLS.x + cos(angle) * 13.4, 0, -174.0 + sin(angle) * 16.4)
		# O lado da queda (paredão e cortina d'água) e a passagem ficam livres.
		if edge.z < -184.0 or _in_falls_passage(edge, true):
			continue
		if _route_distance.is_valid() and float(_route_distance.call(edge)) < 2.6:
			continue
		if edge.z > -168.0 and absf(edge.x - RIVER_X) < WorldTerrain.river_radius(edge.z) + 1.0:
			continue  # a saída do rio fica aberta
		var roll := _rng.randf()
		if roll < 0.35:
			_put("moss_rock", edge, _rng.randf_range(0.6, 1.4), _rng.randf() * TAU)
			_put("fern", edge + (edge - FALLS).normalized() * 1.1, _rng.randf_range(1.0, 1.5), _rng.randf() * TAU)
		elif roll < 0.7:
			for k in _rng.randi_range(2, 4):
				_put("reed", _near(edge, 0.6), _rng.randf_range(0.9, 1.5), _rng.randf() * TAU)
		elif roll < 0.85:
			for k in 3:
				_put("fern", _near(edge + (edge - FALLS).normalized() * 0.8, 0.6), _rng.randf_range(0.9, 1.4), _rng.randf() * TAU)
		else:
			_put("stone", edge, _rng.randf_range(0.32, 0.55), _rng.randf() * TAU)
	for i in 6:
		_lily_cluster(Vector3(FALLS.x + _rng.randf_range(-8.0, 8.0), 0.07, -168.0 + _rng.randf_range(-3.0, 6.0)), _rng.randi_range(2, 4))
		water_spots.append(Vector3(FALLS.x + _rng.randf_range(-6.0, 6.0), 0.05, -170.0 + _rng.randf_range(-4.0, 4.0)))
	# Margens do rio entre o poço e a parte já decorada (z -138).
	z = -166.0
	while z <= -HALF.y:
		for side: float in [-1.0, 1.0]:
			var p := Vector3(RIVER_X + side * (WorldTerrain.river_radius(z) + _rng.randf_range(0.2, 1.4)), 0, z + _rng.randf_range(-0.6, 0.6))
			if _route_distance.is_valid() and float(_route_distance.call(p)) < 3.0:
				continue
			var roll := _rng.randf()
			if roll < 0.45:
				for k in _rng.randi_range(2, 4):
					_put("reed", _near(p, 0.5), _rng.randf_range(0.8, 1.4), _rng.randf() * TAU)
			elif roll < 0.62:
				_put("moss_rock", p, _rng.randf_range(0.4, 0.8), _rng.randf() * TAU)
			else:
				_put("fern", p + Vector3(side * 0.7, 0, 0), _rng.randf_range(0.9, 1.3), _rng.randf() * TAU)
		z += 1.8


## Palmeira em uma malha só, com cores por vértice (a sombra de folhas usa foliage_fade).
func _palm_mesh(seed_value: int, tall: float, lean: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color("#c9a47a").srgb_to_linear()
	var bark_dark := Color("#94714f").srgb_to_linear()
	var path: Array[Vector3] = []
	var radii: Array[float] = []
	var steps := 12
	for i in steps + 1:
		var t := float(i) / steps
		path.append(Vector3(sin(t * 1.4) * tall * lean, t * tall, 0))
		radii.append(lerpf(0.27, 0.13, pow(t, 0.6)))
	var sides := 8
	for i in steps:
		# Cada gomo é um cone que abre em cima: casca em escamas.
		var r0 := radii[i] * 0.9
		var r1 := radii[i + 1] * 1.14
		for s in sides:
			var a0 := TAU * s / sides
			var a1 := TAU * (s + 1) / sides
			var n0 := Vector3(cos(a0), 0, sin(a0))
			var n1 := Vector3(cos(a1), 0, sin(a1))
			var c0 := bark_dark if i % 2 == 0 else bark_dark.lerp(bark, 0.3)
			var quad := [[path[i] + n0 * r0, n0, c0], [path[i + 1] + n0 * r1, n0, bark], [path[i + 1] + n1 * r1, n1, bark],
				[path[i] + n0 * r0, n0, c0], [path[i + 1] + n1 * r1, n1, bark], [path[i] + n1 * r0, n1, c0]]
			for v: Array in quad:
				st.set_normal(v[1]); st.set_color(v[2]); st.add_vertex(v[0])
	var crown := path[steps]
	# Cocos.
	for k in 4:
		var c := crown + Vector3(cos(k * 1.7) * 0.2, -0.22 - 0.04 * k, sin(k * 1.7) * 0.2)
		_blob(st, c, 0.13, Color("#5c3d22").srgb_to_linear())
	# Folhas em V, com folíolos em serra; as de baixo, secas.
	var fronds := 12
	for f in fronds:
		var dry := f >= fronds - 3
		var turn := TAU * f / (fronds - 3) + rng.randf_range(-0.2, 0.2) if not dry else rng.randf() * TAU
		var length := rng.randf_range(2.3, 3.0) * (0.85 if dry else 1.0)
		var lift := 0.25 if dry else (0.55 if f % 2 == 0 else 0.95)
		var droop := 2.6 if dry else 1.9
		var out := Vector3(cos(turn), 0, sin(turn))
		var across := Vector3(-out.z, 0, out.x)
		var base_col := Color("#6e5f2c") if dry else Color(["#2f7a3a", "#3a8a3e", "#347f36"][f % 3])
		var tip_col := Color("#9c8442") if dry else Color("#86b84a")
		var prev: Array = []
		for k in 15:
			var t := k / 14.0
			var mid := crown + out * length * sin(t * 1.25) / sin(1.25) + Vector3(0, lift * sin(t * 1.9) - droop * t * t, 0)
			var wide := 0.42 * pow(sin(clampf(t * 0.95 + 0.05, 0.0, 1.0) * PI), 0.6) * (1.0 if k % 2 == 0 else 0.55)
			var fold := Vector3(0, wide * 0.55, 0)
			var row := [mid + across * wide - fold, mid, mid - across * wide - fold]
			var col := base_col.lerp(tip_col, t * 0.9).srgb_to_linear()
			if not prev.is_empty():
				for side in 2:
					var a: Vector3 = prev[side]
					var b: Vector3 = prev[side + 1]
					var c: Vector3 = row[side + 1]
					var d: Vector3 = row[side]
					var n := (b - a).cross(d - a).normalized()
					if n.y < 0.0:
						n = -n
					for tri: Array in [[a, b, c], [a, c, d], [a, c, b], [a, d, c]]:
						for v: Vector3 in tri:
							st.set_normal(n); st.set_color(col); st.add_vertex(v)
			prev = row
	return st.commit()


func _blob(st: SurfaceTool, at: Vector3, radius: float, color: Color) -> void:
	var rings := 3
	var seg := 6
	for r in rings:
		var v0 := PI * r / rings
		var v1 := PI * (r + 1) / rings
		for s in seg:
			var u0 := TAU * s / seg
			var u1 := TAU * (s + 1) / seg
			var pts: Array[Vector3] = []
			for uv: Vector2 in [Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0)]:
				pts.append(Vector3(sin(uv.y) * cos(uv.x), cos(uv.y), sin(uv.y) * sin(uv.x)))
			for idx: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(pts[idx]); st.set_color(color); st.add_vertex(at + pts[idx] * radius)


## Concha em leque, com estrias.
func _shell_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ribs := 7
	for k in 2:
		var off := Vector3(0.22 * k, 0, 0.12 * k)
		var tone := Color("#f1d9c6") if k == 0 else Color("#e8b7a2")
		for i in ribs:
			var a0 := lerpf(-1.1, 1.1, float(i) / ribs)
			var a1 := lerpf(-1.1, 1.1, float(i + 1) / ribs)
			var p0 := off + Vector3(sin(a0), 0, -cos(a0)) * 0.11
			var p1 := off + Vector3(sin(a1), 0, -cos(a1)) * 0.11
			var hinge := off + Vector3(0, 0.006, 0.015)
			var mid := (p0 + p1) * 0.5 + Vector3(0, 0.035, 0)
			for tri: Array in [[hinge, mid, p0, tone], [hinge, p1, mid, tone.darkened(0.12)]]:
				for idx in 3:
					st.set_color(tri[3]); st.add_vertex(tri[idx])
	st.generate_normals()
	return st.commit()


func _starfish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color("#d2643c")
	var top := Vector3(0, 0.035, 0)
	for i in 5:
		var a := TAU * i / 5.0
		var arm := Vector3(sin(a), 0.005, cos(a)) * 0.15
		var l := Vector3(sin(a - 0.6), 0.012, cos(a - 0.6)) * 0.045
		var r := Vector3(sin(a + 0.6), 0.012, cos(a + 0.6)) * 0.045
		for v: Vector3 in [top, l, arm, top, arm, r]:
			st.set_color(col if v != arm else col.lightened(0.2)); st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Madeira trazida pelo mar: tronco claro, gasto, com um galho quebrado.
func _driftwood_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var bleached := Color("#c2b49b")
	var grain := Color("#9b8b72")
	var sides := 6
	var segments: Array = [[Vector3(-1.3, 0.16, 0), Vector3(0.0, 0.2, 0.08), 0.2, 0.17], [Vector3(0.0, 0.2, 0.08), Vector3(1.25, 0.12, -0.05), 0.17, 0.09],
		[Vector3(0.2, 0.22, 0.05), Vector3(0.75, 0.5, 0.45), 0.07, 0.03]]
	for seg: Array in segments:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var dir := (b - a).normalized()
		var u := dir.cross(Vector3.UP).normalized()
		if u.length() < 0.1:
			u = Vector3.RIGHT
		var w := dir.cross(u).normalized()
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var o0 := (u * cos(a0) + w * sin(a0))
			var o1 := (u * cos(a1) + w * sin(a1))
			var col := grain if i % 2 == 0 else bleached
			for v: Vector3 in [a + o0 * seg[2], b + o0 * seg[3], b + o1 * seg[3], a + o0 * seg[2], b + o1 * seg[3], a + o1 * seg[2]]:
				st.set_color(col); st.add_vertex(v)
	st.generate_normals()
	return st.commit()
