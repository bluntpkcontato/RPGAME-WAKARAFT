@tool
extends Node3D

const MeshBuilder = preload("res://scripts/world/woodland_meshes.gd")
const ResourceNode = preload("res://scripts/world/resource_node.gd")
const FOLIAGE_SHADER = preload("res://shaders/foliage_fade.gdshader")
const PALETTE_VARIANTS := 2
const TREE_SPOTS: Array[Vector2] = [
	Vector2(-9, -5), Vector2(-9.4, -0.5), Vector2(-10.6, 4.85), Vector2(-12.7, 9.2),
	Vector2(-13.3, -7.8), Vector2(-12.2, -12.7), Vector2(-8, -10), Vector2(-4.5, -10.6),
	Vector2(-5.4, -13.4), Vector2(-1.5, -13.3), Vector2(3.2, -10.8), Vector2(6, -12.45),
	Vector2(7.5, -7.8), Vector2(10.3, -4.9), Vector2(12.1, -8.7), Vector2(12.5, -12.1),
	Vector2(13.2, 2.15), Vector2(10.8, 8.7), Vector2(-13.1, 12.9), Vector2(9.4, 13.3),
]
const TREE_KINDS: Array[StringName] = [
	&"Oak", &"PineHigh", &"PineShort", &"PineHigh", &"PineShort", &"Oak", &"PineShort",
	&"PineHigh", &"Deadwood", &"PineShort", &"Oak", &"PineHigh", &"PineShort",
	&"Deadwood", &"PineHigh", &"Oak", &"PineShort", &"PineShort", &"PineHigh", &"Deadwood",
]
const EDGE_SPOTS: Array[Vector2] = [
	Vector2(-18,-13), Vector2(-17.2,-8.6), Vector2(-19,-4), Vector2(-18,1), Vector2(-18,6),
	Vector2(-19,11), Vector2(-16.5,15), Vector2(-16,-19), Vector2(-11,-18.2), Vector2(-6.8,-17.8),
	Vector2(-2,-18.2), Vector2(2,-17), Vector2(6,-17.4), Vector2(10.5,-19), Vector2(15.8,-16.5),
	Vector2(20,-12), Vector2(17,-7.2), Vector2(19,-2), Vector2(18,4.7), Vector2(20,8.4),
	Vector2(18,13), Vector2(16.2,16.8), Vector2(10.8,18), Vector2(5.9,18.7), Vector2(-3.1,17.9),
	Vector2(-8,17.7), Vector2(-12.5,18.8),
]
const BOULDER_SPOTS: Array[Vector2] = [
	Vector2(-8.1, 2.1), Vector2(5.62, -5.65), Vector2(8.3, -0.4),
	Vector2(-10.3, -8.35), Vector2(6.9, 8.15), Vector2(-1.3, -9.8),
]
const CLEARING_SHRUBS: Array[Vector2] = [
	Vector2(-7.9, -2.3), Vector2(-7.1, 3.7), Vector2(-5.2, 6.9),
	Vector2(5.5, -1.9), Vector2(6.25, 3.0), Vector2(4.9, 6.4),
	Vector2(-8.6, -6.2), Vector2(-4.2, -8.8), Vector2(4.6, -8.5),
	Vector2(8.8, -4.4), Vector2(8.9, 4.8), Vector2(-1.4, 8.9),
]

@export var world_seed := 42907
@export_range(0.2, 1.0, 0.05) var edge_density := 1.0
@export_range(0.0, 1.0, 0.05) var shrub_density := 0.92
@export var pine_color := Color("#2a4d35")
@export var oak_color := Color("#466933")
@export var shrub_color := Color("#3f5d2f")
## Trees and boulders inside the clearing can be harvested in game.
@export var harvestable_inside := true

var _random := RandomNumberGenerator.new()
var _batches: Dictionary = {}
var _colliders: StaticBody3D


func _ready() -> void:
	_random.seed = world_seed
	_colliders = StaticBody3D.new()
	_colliders.name = "WoodlandColliders"
	_colliders.collision_mask = 0
	add_child(_colliders)
	var harvest := harvestable_inside and not Engine.is_editor_hint()
	for i in TREE_SPOTS.size():
		var point := TREE_SPOTS[i]
		var kind := TREE_KINDS[i]
		var size := _random.randf_range(0.82, 1.09)
		if harvest:
			_harvestable_tree(i, kind, point, size)
		else:
			_place(kind, point, size, 0.105)
			_tree_collider(point, 0.31 if kind == &"Oak" or kind == &"Deadwood" else 0.23, size)
		_shrubs_at(point, 3)

	for i in EDGE_SPOTS.size():
		var point := EDGE_SPOTS[i]
		if _random.randf() > edge_density:
			continue
		var kind := TREE_KINDS[i % TREE_KINDS.size()]
		_place(kind, point, _random.randf_range(0.90, 1.29), 0.12)
		_shrubs_at(point, 2)

	for i in BOULDER_SPOTS.size():
		_rock_cluster(BOULDER_SPOTS[i], i % 3 != 2, i if harvest else -1)
	for point: Vector2 in CLEARING_SHRUBS:
		if _random.randf() <= shrub_density:
			_place(&"Shrub", point, _random.randf_range(0.52, 0.94), 0.08)

	_flush_batches()


func _shrubs_at(point: Vector2, attempts: int) -> void:
	for _i in attempts:
		if _random.randf() <= shrub_density:
			var offset := Vector2.from_angle(_random.randf_range(0.0, TAU))
			offset *= _random.randf_range(1.0, 2.1)
			_place(&"Shrub", point + offset, _random.randf_range(0.54, 1.07), 0.075)


func _rock_cluster(center: Vector2, mossy: bool, harvest_index := -1) -> void:
	var scale := _random.randf_range(0.76, 1.18)
	if harvest_index >= 0:
		_harvestable_rock(harvest_index, mossy, center, scale)
	else:
		var yaw := _place(&"MossyStone" if mossy else &"Stone", center, scale, 0.07)
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.40, 0.62, 1.0) * scale
		_add_collider(shape, Vector3(center.x, shape.size.y * 0.5, center.y), yaw)
	for i in _random.randi_range(2, 4):
		var offset := Vector2.from_angle(_random.randf_range(0.0, TAU))
		offset *= _random.randf_range(0.65, 1.22) * scale
		var kind := &"MossyStone" if mossy and i == 0 else &"Stone"
		_place(kind, center + offset, _random.randf_range(0.16, 0.42) * scale, 0.16)


# Trees and boulders inside the playable area become harvestable nodes. Names
# are stable so the server can address them on every peer.
func _harvestable_tree(index: int, kind: StringName, point: Vector2, size: float) -> void:
	var node := ResourceNode.new()
	node.name = "Harvest_Tree_%02d" % index
	add_child(node)
	var lean := 0.105
	var euler := Vector3(_random.randf_range(-lean, lean), _random.randf_range(0.0, TAU), _random.randf_range(-lean, lean))
	node.transform = Transform3D(Basis.from_euler(euler).scaled(Vector3.ONE * size), Vector3(point.x, 0, point.y))
	var leaves := oak_color if kind == &"Oak" else pine_color
	var mesh := MeshBuilder.new().build(kind, world_seed + index * 97, leaves)
	var shape := CylinderShape3D.new()
	shape.radius = 0.31 if kind == &"Oak" or kind == &"Deadwood" else 0.23
	shape.height = 1.65
	node.setup("wood", mesh, _vertex_material(_random.randf_range(0.84, 1.0)), shape, Vector3(0, 0.825, 0), 4 if kind != &"Deadwood" else 3)


func _harvestable_rock(index: int, mossy: bool, center: Vector2, scale: float) -> void:
	var node := ResourceNode.new()
	node.name = "Harvest_Rock_%02d" % index
	add_child(node)
	var lean := 0.07
	var euler := Vector3(_random.randf_range(-lean, lean), _random.randf_range(0.0, TAU), _random.randf_range(-lean, lean))
	node.transform = Transform3D(Basis.from_euler(euler).scaled(Vector3.ONE * scale), Vector3(center.x, 0, center.y))
	var mesh := MeshBuilder.new().build(&"MossyStone" if mossy else &"Stone", world_seed + 5000 + index * 31, shrub_color)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.40, 0.62, 1.0)
	node.setup("stone", mesh, _vertex_material(_random.randf_range(0.86, 1.0)), shape, Vector3(0, 0.31, 0), 5)


## Vertex-colored material whose canopy dithers away around the local player
## (shaders/foliage_fade.gdshader), so heroes stay visible under the trees.
func _vertex_material(tone: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE_SHADER
	material.set_shader_parameter("tint", Color(tone, tone, tone))
	return material


func _tree_collider(point: Vector2, radius: float, scale: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius * scale
	shape.height = 1.65
	_add_collider(shape, Vector3(point.x, shape.height * 0.5, point.y), 0.0)


func _add_collider(shape: Shape3D, center: Vector3, yaw: float) -> void:
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	collider.rotation.y = yaw
	_colliders.add_child(collider)


func _place(kind: StringName, point: Vector2, size: float, max_lean: float) -> float:
	var variant := _random.randi_range(0, PALETTE_VARIANTS - 1)
	var key := String(kind) + str(variant)
	var yaw := _random.randf_range(0.0, TAU)
	var euler := Vector3(_random.randf_range(-max_lean, max_lean), yaw, _random.randf_range(-max_lean, max_lean))
	var basis := Basis.from_euler(euler).scaled(Vector3.ONE * size)
	var frame := Transform3D(basis, Vector3(point.x, 0, point.y))
	var tone := _random.randf_range(0.81, 1.0)
	if not _batches.has(key):
		_batches[key] = {"kind": kind, "variant": variant, "instances": [], "colors": PackedColorArray()}
	var batch: Dictionary = _batches[key]
	batch["instances"].append(frame)
	var colors: PackedColorArray = batch["colors"]
	colors.append(Color(tone, tone, tone, 1.0))
	batch["colors"] = colors
	return yaw


func _flush_batches() -> void:
	var builder := MeshBuilder.new()
	var material := _vertex_material(1.0)
	for key: String in _batches:
		var batch: Dictionary = _batches[key]
		var kind: StringName = batch["kind"]
		var leaves := pine_color
		if kind == &"Oak":
			leaves = oak_color
		elif kind == &"Shrub":
			leaves = shrub_color
		if batch["variant"] == 1:
			leaves = leaves.lerp(Color("#7d8052"), 0.23)
		var instances: Array = batch["instances"]
		var colors: PackedColorArray = batch["colors"]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = builder.build(kind, world_seed + key.hash(), leaves)
		multimesh.instance_count = instances.size()
		for i in instances.size():
			multimesh.set_instance_transform(i, instances[i])
			multimesh.set_instance_color(i, colors[i])
		var visuals := MultiMeshInstance3D.new()
		visuals.name = key
		visuals.material_override = material
		visuals.multimesh = multimesh
		add_child(visuals)
	_batches.clear()
