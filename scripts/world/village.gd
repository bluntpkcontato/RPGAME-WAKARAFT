extends Node3D
## Vila do Ermo: a small medieval village in the west strip of the map, built
## from the Quaternius Medieval Village MegaKit (CC0) on its 2 m grid.
##
## Purely visual plus static colliders; no network state. Every peer builds the
## same village from the constants below. NPC spots are Marker3D nodes in the
## "npc_spots" group (meta "role"), ready for the NPCs to be placed later.

const KIT := "res://assets/third_party/quaternius-village/"
const WorldBuild = preload("res://scripts/core/world_build.gd")
const GameData = preload("res://scripts/game/game_data.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const NATURE := "res://assets/third_party/quaternius-nature/"
const LowPoly = preload("res://scripts/core/low_poly.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Castle = preload("res://scripts/world/village_castle.gd")
const CastleKit = preload("res://scripts/world/castle_kit.gd")
const Dress = preload("res://scripts/world/village_dress.gd")
const Interiors = preload("res://scripts/world/village_interiors.gd")
const ENTERABLE := ["Taverna", "Casa do Ancião", "Quartel", "Mercado"]
const CHURCH_AT := Vector3(-27.0, 0.0, 28.0)
const CHURCH_HALF := Vector2(6.0, 4.8)
const VillageNpc = preload("res://scripts/world/village_npc.gd")
const VillageDog = preload("res://scripts/world/village_dog.gd")
const WildPlaces = preload("res://scripts/world/wild_places.gd")
const CookingSpit = preload("res://scripts/world/cooking_spit.gd")
const ResourceNode = preload("res://scripts/world/resource_node.gd")
const CELL := 2.0
## Praça principal: calçada de pedra, chafariz, bancos, lampiões e o mural.
const PLAZA_CENTER := Vector3(-1.0, 0, 0.5)
const PLAZA_RADIUS := 8.0
const GATE_X := 29.0
const TRIPO_HOUSES := [
	["forge_house", Vector3(-34, 0, -8), Vector2(2.4, 2.3)],
	["cottage_house", Vector3(-34, 0, 16), Vector2(2.5, 4.2)],
]
const VillageGuard = preload("res://scripts/world/village_guard.gd")
const VillageCaptain = preload("res://scripts/world/village_captain.gd")
const VillageMage = preload("res://scripts/world/village_mage.gd")
const QuestBoardSite = preload("res://scripts/world/quest_board_site.gd")
const WALL_TOWERS := [Vector3(-42, 0, 37), Vector3(-42, 0, 7), Vector3(-42, 0, -23), Vector3(-42, 0, -52), Vector3(-18, 0, 37), Vector3(6, 0, 37), Vector3(29, 0, 37), Vector3(29, 0, -33), Vector3(29, 0, -52)]
const WALL_H := 3.12
## Oficina do ferreiro (ao lado da casa, aberta para o leste) e as bancas da feira
## (ao norte da estrada): lugares que a câmera enxerga, sem telhado na frente.
const CASTLE_AT := Vector3(0, WorldTerrain.CASTLE_RISE, -68)
const SMITHY_AT := Vector3(-8.6, 0, 12.4)
const STALLS := [[Vector3(14.0, 0, -4.6), "#b8463c", "potions"], [Vector3(19.4, 0, -4.6), "#3f6f9a", "food"]]

## House recipes: [center offset from the village center, width cells,
## depth cells, yaw (door side faces local +Z), style, floors, name].
const HOUSES := [
	[Vector3(-13, 0, -12), 3, 3, 0.0, "plaster", 1, "Casa do Ancião"],
	[Vector3(0, 0, -16), 4, 3, 0.0, "brick", 2, "Taverna"],
	[Vector3(13, 0, -12), 2, 2, 0.0, "plaster", 1, "Casa"],
	[Vector3(-14, 0, 12), 3, 2, PI, "plaster", 1, "Ferraria"],
	[Vector3(1, 0, 15), 2, 2, PI, "brick", 1, "Casa"],
	[Vector3(14, 0, 13), 3, 3, PI, "plaster", 2, "Mercado"],
	# Anel de fora: a vila cresceu.
	[Vector3(-12, 0, -25), 2, 2, 0.0, "brick", 1, "Casa"],
	[Vector3(0, 0, -27), 4, 3, 0.0, "plaster", 2, "Quartel"],
	[Vector3(13, 0, -25), 2, 2, 0.0, "plaster", 1, "Casa"],
	[Vector3(0, 0, 27), 3, 2, PI, "plaster", 1, "Estalagem"],
	[Vector3(24, 0, -13), 2, 2, -PI * 0.5, "brick", 1, "Casa"],
	[Vector3(24, 0, 14), 2, 2, -PI * 0.5, "plaster", 2, "Casa"],
	# Bairro do castelo (norte), rua do sul e casas do poente.
	[Vector3(-12, 0, -38), 2, 2, 0.0, "plaster", 2, "Casa"],
	[Vector3(-3, 0, -37), 2, 2, 0.0, "brick", 1, "Casa"],
	[Vector3(16, 0, -38), 3, 2, 0.0, "plaster", 1, "Casa"],
	[Vector3(-23, 0, -32), 2, 2, 0.0, "brick", 2, "Casa"],
	[Vector3(25, 0, -30), 2, 2, -PI * 0.5, "plaster", 1, "Casa"],
	[Vector3(-12, 0, 27), 2, 2, PI, "plaster", 1, "Casa"],
	[Vector3(14, 0, 27), 2, 2, PI, "brick", 2, "Casa"],
	[Vector3(-26, 0, -13), 2, 2, PI * 0.5, "plaster", 1, "Casa"],
	[Vector3(-26, 0, 14), 2, 2, PI * 0.5, "brick", 1, "Casa"],
]

## [offset from village center, role id, label]
const NPC_SPOTS := [
	[Vector3(-13, 0, -6.2), "elder", "Ancião / Elder"],
	[Vector3(0, 0, -9.4), "innkeeper", "Taverneira / Innkeeper"],
	[Vector3(-8.7, 0, 12.3), "blacksmith", "Ferreiro / Blacksmith", PI * -0.5],
	[Vector3(16.7, 0, -4.2), "merchant", "Mercador / Merchant", PI],
	[Vector3(3.5, 0, 2.5), "villager", "Aldeã / Villager"],
	[Vector3(26, 0, -2.5), "guard", "Guarda / Guard"],
]

static var _scenes: Dictionary = {}
static var _stone_mats: Dictionary = {}
var _districts := false      # só a Vila do Ermo tem bairros; porto e povoados herdam a telha comum
var _rng := RandomNumberGenerator.new()


static func available() -> bool:
	return ResourceLoader.exists(KIT + "Wall_Plaster_Straight.gltf")


func _ready() -> void:
	_districts = true
	WorldBuild.begin(self)
	_rng.seed = 7311
	if not available():
		WorldBuild.done(self)
		return
	await _square()
	for recipe: Array in HOUSES:
		if str(recipe[6]) in ENTERABLE:
			continue
		_house(recipe[0], recipe[1], recipe[2], recipe[3], recipe[4], recipe[5], recipe[6])
		await WorldBuild.breathe()
	var interiors := Interiors.new()
	interiors.name = "VillageInteriors"
	WorldBuild.reached(0.38)
	add_child(interiors)
	await WorldBuild.settled(interiors)
	_tripo_houses()
	await WorldBuild.breathe()
	_props()
	await WorldBuild.breathe()
	_details()
	await WorldBuild.breathe()
	_outskirts()
	await WorldBuild.breathe()
	var dress := Dress.new()
	dress.name = "Dress"
	add_child(dress)
	await WorldBuild.settled(dress)
	_npc_spots()
	await WorldBuild.breathe()
	var life: Node3D = preload("res://scripts/world/village_life.gd").new()
	life.name = "Life"
	add_child(life)
	await WorldBuild.settled(life)
	var rest := preload("res://scripts/world/npc_rest.gd").new()
	rest.name = "NpcRest"
	add_child(rest)
	WorldBuild.done(self)


# --- Pieces -----------------------------------------------------------------

func _piece(file: String, at: Vector3, yaw := 0.0, parent: Node3D = self, scale_by := Vector3.ONE) -> Node3D:
	if not _scenes.has(file):
		_scenes[file] = load(KIT + file + ".gltf")
	var packed := _scenes[file] as PackedScene
	if packed == null:
		return null
	var node := packed.instantiate() as Node3D
	node.position = at
	node.rotation.y = yaw
	node.scale = scale_by
	parent.add_child(node)
	return node


func _collider(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.position = center
	body.add_child(col)
	parent.add_child(body)


## Box collider fitted to what a placed model draws (crates and the like).
func _fitted_collider(model: Node3D) -> void:
	var bounds := WildPlaces._model_bounds(model, Transform3D.IDENTITY)
	if bounds.size == Vector3.ZERO:
		return
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = (bounds.size * model.scale).max(Vector3.ONE * 0.1)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.transform = Transform3D(model.basis.orthonormalized(), model.transform * bounds.get_center())
	body.add_child(col)
	model.get_parent().add_child(body)


# --- Houses -----------------------------------------------------------------

## A house of `w` x `d` cells (2 m each) centered on `offset`, door in the
## middle of the local +Z wall, windows elsewhere, gabled tile roof.
func _house(offset: Vector3, w: int, d: int, yaw: float, style: String, floors: int, label: String) -> void:
	var house := Node3D.new()
	house.name = "%s_%d" % [label.replace(" ", ""), get_child_count()]
	house.position = offset
	house.rotation.y = yaw
	add_child(house)
	var half_w := float(w) * CELL * 0.5
	var half_d := float(d) * CELL * 0.5
	var wall_set := "Plaster" if style == "plaster" else "UnevenBrick"
	var corner := "Corner_Exterior_Wood" if style == "plaster" else "Corner_Exterior_Brick"
	for level in floors:
		var y := float(level) * WALL_H
		var upper := level > 0
		# Front (+Z) and back (-Z) walls; the wall model's outside faces +Z.
		for i in w:
			var x := -half_w + CELL * (float(i) + 0.5)
			var front := "Wall_%s_Window_Wide_Round" % wall_set
			if not upper and i == w / 2:
				front = "Wall_%s_Door_Round" % wall_set
			elif upper and style == "plaster":
				front = "Wall_Plaster_WoodGrid" if i % 2 == 0 else "Wall_Plaster_Window_Thin_Round"
			_piece(front, Vector3(x, y, half_d), 0.0, house)
			if front.contains("Door"):
				_piece("Door_1_Round", Vector3(x - 0.56, y, half_d - 0.06), 0.0, house)
			elif front.contains("Window_Wide"):
				_piece("Window_Wide_Round1", Vector3(x, y, half_d), 0.0, house)
				if _rng.randf() < 0.5:
					_piece("WindowShutters_Wide_Round_Open", Vector3(x, y, half_d), 0.0, house)
			var back := "Wall_%s_Straight" % wall_set if i % 2 == 0 else "Wall_%s_Window_Wide_Round" % wall_set
			_piece(back, Vector3(-x, y, -half_d), PI, house)
			if back.contains("Window"):
				_piece("Window_Wide_Round1", Vector3(-x, y, -half_d), PI, house)
		# Side walls (+X and -X).
		for j in d:
			var z := -half_d + CELL * (float(j) + 0.5)
			var side := "Wall_%s_Window_Wide_Round" % wall_set if j == d / 2 else "Wall_%s_Straight" % wall_set
			_piece(side, Vector3(half_w, y, -z), PI * 0.5, house)
			_piece(side, Vector3(-half_w, y, z), -PI * 0.5, house)
			if side.contains("Window"):
				_piece("Window_Wide_Round1", Vector3(half_w, y, -z), PI * 0.5, house)
				_piece("Window_Wide_Round1", Vector3(-half_w, y, z), -PI * 0.5, house)
		for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_piece(corner, Vector3(c.x * half_w, y, c.y * half_d), 0.0, house)
		if upper:
			# Floor band between storeys.
			for i in w:
				var x := -half_w + CELL * (float(i) + 0.5)
				_piece("Wall_BottomCover", Vector3(x, y, half_d), 0.0, house)
				_piece("Wall_BottomCover", Vector3(-x, y, -half_d), PI, house)
	_roof(house, w, d, float(floors) * WALL_H, style)
	# Stone border at the foot of the walls.
	for i in w:
		var x := -half_w + CELL * (float(i) + 0.5)
		if i != w / 2:
			_piece("Prop_ExteriorBorder_Straight1", Vector3(x, 0, half_d), 0.0, house)
	_collider(house, Vector3(0, WALL_H * float(floors) * 0.5, 0), Vector3(half_w * 2.0 + 0.3, WALL_H * float(floors), half_d * 2.0 + 0.3))
	if _rng.randf() < 0.7:
		_piece("Prop_Vine%d" % [1, 2, 4, 5, 6, 9][_rng.randi() % 6], Vector3(-half_w + 0.9, WALL_H * float(floors) - 0.2, half_d + 0.12), 0.0, house)
	Craft.bake(house)


## Gabled round-tile roof whose footprint matches the house; brick gables
## close the two ends; a chimney on bigger houses.
func _roof(house: Node3D, w: int, d: int, top: float, style: String) -> void:
	var width_m := w * 2
	var depth_m := d * 2
	# Kit roofs "AxB" span A across and B along the ridge (Z), centered, except
	# 6x4 whose pivot sits at one end. Use the centered ones with the ridge along
	# the longer side, turning the roof 90 degrees for wide houses.
	var across := mini(width_m, depth_m)
	var along := maxi(width_m, depth_m)
	var yaw := 0.0 if width_m <= depth_m else PI * 0.5
	var file := "Roof_RoundTiles_%dx%d" % [across, along]
	if not ResourceLoader.exists(KIT + file + ".gltf"):
		return
	_district_roof(_piece(file, Vector3(0, top, 0), yaw, house), house.position)
	var gable_w := across
	var gable_off := float(along) * 0.5
	var gable := "Roof_Front_Brick%d" % gable_w
	if ResourceLoader.exists(KIT + gable + ".gltf"):
		var axis_yaw := yaw
		_piece(gable, Vector3(0, top, gable_off).rotated(Vector3.UP, axis_yaw), axis_yaw, house)
		_piece(gable, Vector3(0, top, -gable_off).rotated(Vector3.UP, axis_yaw), axis_yaw + PI, house)
	if w * d >= 6:
		_piece("Prop_Chimney" if style == "brick" else "Prop_Chimney2", Vector3(float(width_m) * 0.25, top + 0.4, -float(depth_m) * 0.15), 0.0, house)


## Cada bairro tem a sua telha: azul ao pé do castelo, ameixa no poente, barro no resto.
func _district_roof(roof: Node3D, at: Vector3) -> void:
	var tone := "azul" if at.z < -20.0 else ("ameixa" if at.x < -20.0 else "")
	if not _districts or tone.is_empty() or roof == null:
		return
	for mi: MeshInstance3D in roof.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null or src.albedo_texture == null or not "RoundTiles" in src.albedo_texture.resource_path:
				continue
			var key := "%s|%d" % [tone, src.get_instance_id()]
			if not _stone_mats.has(key):
				var other := src.duplicate() as BaseMaterial3D
				other.albedo_texture = load("res://assets/world/vila/telha_%s_cor.png" % tone)
				_stone_mats[key] = other
			mi.set_surface_override_material(i, _stone_mats[key])


# --- Square, props, NPC spots -------------------------------------------------

func _square() -> void:
	# As ruas de pedra de cada porta até a praça ficam em village_life.gd (A*).
	if not Stylized.available():
		return
	await _plaza()
	for recipe: Array in HOUSES:
		var half := Vector3(float(recipe[1]), 0, float(recipe[2]))
		for side: float in [-1.0, 1.0]:
			var at: Vector3 = recipe[0] + Vector3(side * (half.x + 0.7), 0, half.z * 0.4).rotated(Vector3.UP, recipe[3])
			var bush := MeshInstance3D.new()
			bush.mesh = Stylized.mesh("Bush_Common_Flowers" if _rng.randf() < 0.5 else "Bush_Common", 0.9, false)
			bush.position = at
			bush.rotation.y = _rng.randf() * TAU
			add_child(bush)


func _plaza() -> void:
	# O piso (praça e ruas) é um só, feito em village_life.gd com village_paving.gd.
	Craft.bake(Craft.fountain(self, PLAZA_CENTER))
	await WorldBuild.breathe()
	# Bancos curvos abraçando o chafariz e lampiões de braço em voluta.
	for k in 4:
		var a := TAU * (float(k) + 0.5) / 4.0
		var bench := Craft.node(self)
		Craft.curved_bench(bench, PLAZA_CENTER, 3.55, a)
		Craft.bake(bench)
		await WorldBuild.breathe()
		var at := PLAZA_CENTER + Vector3(cos(a), 0, sin(a)) * (PLAZA_RADIUS - 0.5)
		var post := Craft.node(self)
		Craft.lamp_post(post, at, PLAZA_CENTER)
		Craft.bake(post)
	# Mural de contratos, de frente para quem vem da entrada leste.
	var board: Node3D = QuestBoardSite.new()
	board.name = "QuestBoard"
	board.position = PLAZA_CENTER + Vector3(4.8, 0, -0.8)
	board.rotation.y = PI * 0.5
	add_child(board)
	await WorldBuild.breathe()
	_gate()
	await WorldBuild.breathe()
	_perimeter_wall()
	await WorldBuild.breathe()
	await _guards()
	WorldBuild.reached(0.32)
	var castle := Castle.new()
	castle.position = CASTLE_AT
	add_child(castle)
	await WorldBuild.settled(castle)


func _tripo_houses() -> void:
	for house_data: Array in TRIPO_HOUSES:
		var id: String = house_data[0]
		var center: Vector3 = house_data[1]
		var half: Vector2 = house_data[2]
		var house := (load("res://assets/world/incoming_tripo/%s.glb" % id) as PackedScene).instantiate() as Node3D
		house.name = id
		house.position = center
		house.rotation.y = PI * 0.5  # fachadas voltadas para a rua a leste
		add_child(house)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		if id == "forge_house":
			for side: float in [-1.0, 1.0]:
				var side_col := CollisionShape3D.new()
				var side_box := BoxShape3D.new()
				side_box.size = Vector3(0.45, 3.2, half.y * 2.0)
				side_col.shape = side_box
				side_col.position = Vector3(side * (half.x - 0.2), 1.6, 0)
				body.add_child(side_col)
			var back_col := CollisionShape3D.new()
			var back_box := BoxShape3D.new()
			back_box.size = Vector3(half.x * 2.0, 3.2, 0.45)
			back_col.shape = back_box
			back_col.position = Vector3(0, 1.6, -half.y + 0.2)
			body.add_child(back_col)
		else:
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(half.x * 2.0, 4.0, half.y * 2.0)
			shape.shape = box
			shape.position.y = 2.0
			body.add_child(shape)
		house.add_child(body)


func _ground(x: float, z: float) -> float:
	return WorldTerrain.height_at(GameData.VILLAGE_CENTER.x + x, GameData.VILLAGE_CENTER.z + z) - GameData.VILLAGE_CENTER.y


## Muralha da vila: seis lances de pedra com contrafortes e torres nas quinas e no meio dos lances
## compridos. Perto do castelo ela sobe a colina em degraus.
func _perimeter_wall() -> void:
	var runs := [
		[Vector3(-42, 0, -52), Vector3(-42, 0, 37)],
		[Vector3(-42, 0, 37), Vector3(GATE_X, 0, 37)],
		[Vector3(GATE_X, 0, 37), Vector3(GATE_X, 0, 15)],
		[Vector3(GATE_X, 0, -14), Vector3(GATE_X, 0, -52)],
		[Vector3(-42, 0, -52), Vector3(-19, 0, -52)],
		[Vector3(19, 0, -52), Vector3(GATE_X, 0, -52)],
	]
	var teeth: Array[Transform3D] = []
	for i in runs.size():
		var run := Craft.node(self)
		run.name = "VillageWall%d" % i
		teeth.append_array(CastleKit.rampart(run, runs[i][0], runs[i][1], 3.6, 1.25, CastleKit.SAND, _ground, false))
		Craft.bake(run)
	var tooth := BoxMesh.new()
	tooth.size = Vector3(0.74, 0.66, 0.9)
	tooth.material = CastleKit.surface("pedra", CastleKit.SAND)
	var cap := BoxMesh.new()
	cap.size = Vector3(0.88, 0.14, 1.04)
	cap.material = CastleKit.trim()
	for kind: Array in [["VillageBattlements", tooth, 0.0], ["VillageBattlementCaps", cap, 0.39]]:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = kind[1]
		multi.instance_count = teeth.size()
		for i in teeth.size():
			multi.set_instance_transform(i, teeth[i].translated(Vector3(0, float(kind[2]), 0)))
		var crenels := MultiMeshInstance3D.new()
		crenels.name = kind[0]
		crenels.multimesh = multi
		add_child(crenels)
	var towers := Craft.node(self)
	towers.name = "WallTowers"
	for at: Vector3 in WALL_TOWERS:
		var spot := at + Vector3(0, _ground(at.x, at.z) - 0.05, 0)
		CastleKit.tower(towers, spot, 1.7, 6.0, {"stone": CastleKit.SAND, "roof": 4.6, "flag": true, "windows": 4})
		Craft.solid(towers, spot + Vector3(0, 2.5, 0), Vector3(3.5, 5.0, 3.5))
	Craft.bake(towers)


## Portão leste: torres gêmeas e a casa da guarda por cima da estrada.
func _gate() -> void:
	var g := Craft.node(self, Vector3(GATE_X, 0, PLAZA_CENTER.z), PI * 0.5)      # +Z local = fora da vila
	g.name = "EastGate"
	var stone := CastleKit.surface("pedra", CastleKit.SAND)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 4.4, 0, 0)
		CastleKit.tower(g, at, 1.75, 7.6, {"stone": CastleKit.SAND, "roof": 5.2, "flag": true, "windows": 4})
		Craft.solid(g, at + Vector3(0, 3.1, 0), Vector3(3.5, 6.2, 3.5))
		Castle.hang_banner(g, at + Vector3(0, 6.2, 1.86), 0.0, 1.0, 2.7)
		Castle.hang_banner(g, at + Vector3(-1.86 * side * side, 5.8, 0), -PI * 0.5, 0.9, 2.3)
		Craft.block(g, stone, Vector3(0.5, 4.0, 1.9), Vector3(side * 2.55, 2.0, 0), Vector3.ZERO, 0.04)
		Craft.block(g, stone, Vector3(8.6, 4.2, 1.25), Vector3(side * 10.3, 1.7, 0), Vector3.ZERO, 0.0)
		Craft.block(g, CastleKit.trim(), Vector3(8.6, 0.16, 1.6), Vector3(side * 10.3, 3.82, 0), Vector3.ZERO, 0.05)
		Craft.solid(g, Vector3(side * 10.3, 1.9, 0), Vector3(8.6, 3.8, 1.25))
		CastleKit.panel(g, stone, PackedVector2Array([Vector2(side * 2.8, 3.0), Vector2(side * 2.3, 3.0), Vector2(side * 1.6, 3.7), Vector2(side * 0.8, 4.2), Vector2(side * 2.8, 4.2)]), 1.86)
		for k in 6:
			var x := side * (7.0 + k * 1.35)
			Craft.block(g, stone, Vector3(0.74, 0.66, 0.9), Vector3(x, 4.2, 0), Vector3.ZERO, 0.04)
			Craft.block(g, CastleKit.trim(), Vector3(0.88, 0.14, 1.04), Vector3(x, 4.59, 0), Vector3.ZERO, 0.04)
	Craft.block(g, stone, Vector3(5.8, 2.6, 2.2), Vector3(0, 5.4, 0), Vector3.ZERO, 0.04)
	Craft.block(g, CastleKit.trim(), Vector3(5.9, 0.18, 2.5), Vector3(0, 6.72, 0), Vector3.ZERO, 0.05)
	CastleKit.gabled(g, Vector3(0, 6.95, 0), Vector2(1.15, 2.7), 1.7, CastleKit.ROYAL, true)
	for face: float in [-1.0, 1.0]:
		Craft.tube(g, CastleKit.trim(), Craft.arc_points(Vector3(-2.35, 2.9, face * 1.0), Vector3(0, 5.6, face * 1.0), Vector3(2.35, 2.9, face * 1.0), 18), 0.19, 7)
		for side: float in [-1.0, 1.0]:      # o arco nasce de uma coluna, não do ar
			CastleKit.column(g, Vector3(side * 2.35, 0, face * 1.0), 2.9, 0.2)
		var plank := Vector3(0, 5.5, face * 1.18)
		Craft.block(g, Craft.mat("wood", "#5b3a22"), Vector3(3.9, 0.95, 0.12), plank, Vector3.ZERO, 0.04)
		var sign := Label3D.new()
		sign.text = "Vila do Ermo"
		sign.font_size = 56
		sign.outline_size = 12
		sign.pixel_size = 0.0085
		sign.modulate = Color("#f7e3ad")
		sign.position = plank + Vector3(0, 0, face * 0.08)
		sign.rotation.y = 0.0 if face > 0.0 else PI
		g.add_child(sign)
	Craft.bake(g)


## Guardas patrulham a praça e as ruas; cavaleiros vigiam o portão.
func _guards() -> void:
	var loop := [PLAZA_CENTER + Vector3(10, 0, 0), PLAZA_CENTER + Vector3(0, 0, 10), PLAZA_CENTER + Vector3(-10, 0, 0), PLAZA_CENTER + Vector3(0, 0, -10)]
	var street := [Vector3(GATE_X - 4.0, 0, PLAZA_CENTER.z + 1.2), PLAZA_CENTER + Vector3(9.5, 0, 1.2)]
	var roster := [
		["Guarda", loop, 0, {"skin": "oliva", "hair": "topete", "hair_color": "preto", "beard": "nenhuma", "height": 1.02}],
		["Guarda", loop, 2, {"skin": "morena", "hair_color": "castanho", "height": 0.98}],
		["Guarda", street, 0, {"skin": "clara", "hair_color": "ruivo", "height": 1.0}],
		["Cavaleiro", [Vector3(GATE_X - 2.4, 0, PLAZA_CENTER.z - 2.6)], 0, {"skin": "bronzeada", "hair_color": "grisalho", "height": 1.08, "muscle": 0.8}],
		["Cavaleira", [Vector3(GATE_X - 2.4, 0, PLAZA_CENTER.z + 2.6)], 0, {"skin": "pessego", "hair_color": "loiro", "body_type": "feminino", "height": 1.05, "muscle": 0.6}],
	]
	for i in roster.size():
		var entry: Array = roster[i]
		var guard: Node3D = VillageGuard.new()
		guard.name = "Guard%d" % i
		guard.set("title", entry[0])
		guard.set("route", entry[1])
		guard.set("start", entry[2])
		guard.set("appearance", entry[3])
		guard.set("knight", str(entry[0]).begins_with("Cavaleir"))
		add_child(guard)
		await WorldBuild.breathe()
	# O capitão fica diante do quartel e passa a missão de resgate.
	var captain: Node3D = VillageCaptain.new()
	captain.name = "Captain"
	captain.set("route", [Vector3(3.2, 0, -21.0)])
	captain.set("rest_dir", Vector3(0, 0, 1))
	captain.set("appearance", {"skin": "bronzeada", "hair": "medio", "hair_color": "grisalho", "height": 1.07, "muscle": 0.85})
	add_child(captain)
	await WorldBuild.breathe()
	# Mestre Aldren, o Mago, fica na praça conduzindo a trama "O Selo das Fendas".
	var mage: Node3D = VillageMage.new()
	mage.name = "Mage"
	mage.position = Vector3(-5.8, 0, -4.6)
	mage.set("rest_yaw", -0.65)
	add_child(mage)
	await WorldBuild.breathe()
	# Mestres de classe: duas espadas no quartel, elementos na praça, armas duplas ao lado da feira, a mata na horta.
	for spot: Array in [["master_guardian", Vector3(7.4, 0, -20.4), PI], ["master_arcanist", Vector3(-9.6, 0, 2.6), -PI * 0.5], ["master_ranger", Vector3(23.2, 0, -3.4), PI], ["master_druid", Vector3(-22.2, 0, -12.0), PI]]:
		var master: Node3D = preload("res://scripts/world/class_master.gd").new()
		master.name = str(spot[0]).to_pascal_case()
		master.set("master", spot[0])
		master.set("rest_yaw", spot[2])
		master.position = spot[1]
		add_child(master)
		await WorldBuild.breathe()


func _nature_piece(file: String, at: Vector3, yaw: float) -> void:
	var packed := load(NATURE + file + ".gltf") as PackedScene
	if packed == null:
		return
	var node := packed.instantiate() as Node3D
	node.position = at
	node.rotation.y = yaw
	add_child(node)
	# The kit's path stones are near-white; weather them to the trodden earth.
	for m: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if not src is BaseMaterial3D:
				continue
			if not _stone_mats.has(src):
				var dark := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
				dark.albedo_color = (src as BaseMaterial3D).albedo_color * Color(0.6, 0.57, 0.52)
				_stone_mats[src] = dark
			mi.set_surface_override_material(i, _stone_mats[src])


func _props() -> void:
	var props := [
		["Prop_Wagon", Vector3(18.5, 0, 5.5), 0.4],
		["Prop_Crate", Vector3(-9.6, 0, 6.2), 0.3],
		["Prop_Crate", Vector3(4.2, 0, -9.6), 0.9],
	]
	for p: Array in props:
		var prop := _piece(p[0], p[1], p[2])
		if prop != null and String(p[0]) == "Prop_Crate":
			_fitted_collider(prop)
	_collider(self, Vector3(18.5, 0.75, 5.5 - 1.1), Vector3(2.0, 1.5, 4.0))
	# Garden fence behind the elder's house.
	for i in 5:
		_piece("Prop_WoodenFence_Single", Vector3(-19.0 + float(i) * 2.0, 0, -20.5), 0.0)
	for i in 3:
		_piece("Prop_WoodenFence_Single", Vector3(-20.0, 0, -19.5 + float(i) * 2.0), PI * 0.5)


func _npc_spots() -> void:
	VillageNpc.place_service(self, "keeper", Vector3(9.5, 0, -4.9))      # abre a fileira da feira: baú, poções e comida
	# Villagers who already have art stand on their spot; the rest stay markers.
	for spot: Array in NPC_SPOTS:
		var role: String = spot[1]
		if role in ["blacksmith", "merchant"] and ResourceLoader.exists(VillageNpc.ATLAS_ROOT + ("blacksmith" if role == "blacksmith" else "shopkeeper") + ".png"):
			var npc: Node3D = VillageNpc.new()
			npc.name = "Npc_" + role
			npc.set("role", role)
			npc.set("rest_yaw", float(spot[3]) if spot.size() > 3 else atan2((spot[0] as Vector3).x, (spot[0] as Vector3).z))
			npc.position = spot[0]
			add_child(npc)
	if ResourceLoader.exists(VillageNpc.ATLAS_ROOT + "dog.png"):
		var dog: Node3D = VillageDog.new()
		dog.name = "Dog"
		dog.position = Vector3(3.0, 0, 4.5)
		add_child(dog)
	for spot: Array in NPC_SPOTS:
		var marker := Marker3D.new()
		marker.name = "NpcSpot_%s" % spot[1]
		marker.position = spot[0]
		marker.set_meta("role", spot[1])
		marker.set_meta("label", spot[2])
		marker.add_to_group("npc_spots")
		add_child(marker)


# --- Life around the houses ---------------------------------------------------

func _details() -> void:
	var wood := LowPoly.wood_material("#7a5233")
	Craft.bake(Craft.well(self, Vector3(4.6, 0, -3.0)))
	for entry: Array in STALLS:
		Craft.bake(Craft.stall(self, entry[0], 0.0, entry[1], entry[2]))
	Craft.bake(Craft.smithy(self, SMITHY_AT, PI * 0.5))
	# Lenha empilhada ao lado da casa do ferreiro.
	for row in 3:
		for k in 4 - row:
			var y := 0.2 + float(row) * 0.34
			var x := -18.4 + (float(k) - float(3 - row) * 0.5) * 0.36
			LowPoly.limb(self, wood, Vector3(x, y, 10.2), Vector3(x, y, 13.6), 0.18, 0.18, 7)
	_collider(self, Vector3(-18.4, 0.55, 11.9), Vector3(1.5, 1.1, 3.4))
	# Tavern terrace: table, benches, barrels.
	var terrace := Craft.node(self)
	Craft.tavern_table(terrace, Vector3(-5.6, 0, -10.6))
	for at: Vector3 in [Vector3(4.6, 0, -12.6), Vector3(5.5, 0, -12.1), Vector3(4.9, 0, -11.5), Vector3(-16.8, 0, -8.4)]:
		Craft.barrel(terrace, at)
		_collider(self, at + Vector3(0, 0.46, 0), Vector3(0.75, 0.92, 0.75))
	Craft.bake(terrace)
	# The tavern's cooking spit by the terrace.
	var spit: Node3D = CookingSpit.new()
	spit.name = "TavernSpit"
	spit.position = Vector3(-8.0, 0, -9.4)
	add_child(spit)
	# Vegetable garden inside the elder's fence.
	for row in 3:
		for k in 6:
			var at := Vector3(-18.6 + float(k) * 1.2, 0, -19.4 + float(row) * 1.25)
			_plant("Plant_1" if (row + k) % 3 else "Plant_7", at, 0.55, false)
	# Flowers along the front walls; tufts of grass at their feet.
	for recipe: Array in HOUSES:
		var hw := float(recipe[1])
		var hd := float(recipe[2])
		var door_clear := 1.6 if str(recipe[6]) in ENTERABLE else 0.9
		for k in int(hw * 2.0):
			var local := Vector3(-hw + 0.5 + float(k) + _rng.randf_range(-0.2, 0.2), 0, hd + 0.55)
			if absf(local.x) < door_clear:
				continue
			var at: Vector3 = recipe[0] + local.rotated(Vector3.UP, recipe[3])
			if _rng.randf() < 0.55:
				_plant("Flower_3_Group" if _rng.randf() < 0.5 else "Flower_4_Group", at, 0.45, false)
			else:
				_plant("Grass_Common_Short", at, 0.4, false)


func _plant(file: String, at: Vector3, height: float, tree: bool) -> MeshInstance3D:
	var m := Stylized.mesh(file, height, tree)
	if m == null:
		return null
	var node := MeshInstance3D.new()
	node.mesh = m
	node.position = at
	node.rotation.y = _rng.randf() * TAU
	add_child(node)
	return node


## A loose ring of trees frames the village; the two road openings stay clear.
func _outskirts() -> void:
	var kinds := ["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_5", "Pine_2", "Pine_4"]
	var count := 30
	for k in count:
		var angle := TAU * float(k) / float(count) + _rng.randf_range(-0.08, 0.08)
		if absf(angle_difference(angle, 0.0)) < 0.38 or absf(angle_difference(angle, PI)) < 0.38:
			continue
		var radius := _rng.randf_range(37.0, 41.0)
		var at := Vector3(cos(angle) * radius, 0, sin(angle) * radius * 0.92)
		if at.z < -24.0 and at.x > -30.0 and at.x < 30.0:
			continue   # o bairro do castelo fica ao norte
		if (at.x > -40.5 and at.x < -19.0 and at.z > 21.0 and at.z < 35.5) or Vector2(at.x - 21.5, at.z - 25.0).length() < 5.5:
			continue   # preserva o adro da igreja e a pérgola sudeste
		at.y = WorldTerrain.height_at(GameData.VILLAGE_CENTER.x + at.x, GameData.VILLAGE_CENTER.z + at.z) - GameData.VILLAGE_CENTER.y
		var kind: String = kinds[_rng.randi() % kinds.size()]
		var tall := _rng.randf_range(6.0, 8.5)
		# Dentro da muralha sul ou da casa do poente não nasce árvore (o sorteio segue igual).
		if k in [7, 8, 13]:
			_rng.randf()
			if _rng.randf() < 0.6:
				for skip in 3:
					_rng.randf()
			continue
		var tree_vis := _plant(kind, at, tall, true)
		if tree_vis != null:
			var trunk_shape := CylinderShape3D.new()
			trunk_shape.radius = 0.42
			trunk_shape.height = 2.0
			ResourceNode.wrap_visual(tree_vis, "wood", "VillageTree_%02d" % k, trunk_shape, Vector3(0, 1.0, 0), 4)
		else:
			_collider(self, at + Vector3(0, 1.0, 0), Vector3(0.8, 2.0, 0.8))
		if _rng.randf() < 0.6:
			var bush_at := at + Vector3(_rng.randf_range(-1.8, 1.8), 0, _rng.randf_range(-1.8, 1.8))
			bush_at.y = WorldTerrain.height_at(GameData.VILLAGE_CENTER.x + bush_at.x, GameData.VILLAGE_CENTER.z + bush_at.z) - GameData.VILLAGE_CENTER.y
			_plant("Bush_Common", bush_at, 0.9, false)
