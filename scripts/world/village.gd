extends Node3D
## Vila do Ermo: a small medieval village in the west strip of the map, built
## from the Quaternius Medieval Village MegaKit (CC0) on its 2 m grid.
##
## Purely visual plus static colliders; no network state. Every peer builds the
## same village from the constants below. NPC spots are Marker3D nodes in the
## "npc_spots" group (meta "role"), ready for the NPCs to be placed later.

const KIT := "res://assets/third_party/quaternius-village/"
const GameData = preload("res://scripts/game/game_data.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const NATURE := "res://assets/third_party/quaternius-nature/"
const LowPoly = preload("res://scripts/core/low_poly.gd")
const VillageNpc = preload("res://scripts/world/village_npc.gd")
const VillageDog = preload("res://scripts/world/village_dog.gd")
const WildPlaces = preload("res://scripts/world/wild_places.gd")
const CookingSpit = preload("res://scripts/world/cooking_spit.gd")
const ResourceNode = preload("res://scripts/world/resource_node.gd")
const CELL := 2.0
const WALL_H := 3.12

## House recipes: [center offset from the village center, width cells,
## depth cells, yaw (door side faces local +Z), style, floors, name].
const HOUSES := [
	[Vector3(-13, 0, -12), 2, 3, 0.0, "plaster", 1, "Casa do Ancião"],
	[Vector3(0, 0, -15), 3, 2, 0.0, "brick", 2, "Taverna"],
	[Vector3(13, 0, -12), 2, 2, 0.0, "plaster", 1, "Casa"],
	[Vector3(-14, 0, 12), 3, 2, PI, "plaster", 1, "Ferraria"],
	[Vector3(1, 0, 15), 2, 2, PI, "brick", 1, "Casa"],
	[Vector3(14, 0, 13), 2, 3, PI, "plaster", 2, "Mercado"],
]

## [offset from village center, role id, label]
const NPC_SPOTS := [
	[Vector3(-13, 0, -6.2), "elder", "Ancião / Elder"],
	[Vector3(0, 0, -9.4), "innkeeper", "Taverneira / Innkeeper"],
	[Vector3(-14, 0, 6.4), "blacksmith", "Ferreiro / Blacksmith"],
	[Vector3(14, 0, 7.4), "merchant", "Mercador / Merchant"],
	[Vector3(3.5, 0, 2.5), "villager", "Aldeã / Villager"],
	[Vector3(26, 0, -2.5), "guard", "Guarda / Guard"],
]

static var _scenes: Dictionary = {}
static var _stone_mats: Dictionary = {}
var _rng := RandomNumberGenerator.new()


static func available() -> bool:
	return ResourceLoader.exists(KIT + "Wall_Plaster_Straight.gltf")


func _ready() -> void:
	_rng.seed = 7311
	if not available():
		return
	_square()
	for recipe: Array in HOUSES:
		_house(recipe[0], recipe[1], recipe[2], recipe[3], recipe[4], recipe[5], recipe[6])
	_props()
	_details()
	_outskirts()
	_npc_spots()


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
	_piece(file, Vector3(0, top, 0), yaw, house)
	var gable_w := across
	var gable_off := float(along) * 0.5
	var gable := "Roof_Front_Brick%d" % gable_w
	if ResourceLoader.exists(KIT + gable + ".gltf"):
		var axis_yaw := yaw
		_piece(gable, Vector3(0, top, gable_off).rotated(Vector3.UP, axis_yaw), axis_yaw, house)
		_piece(gable, Vector3(0, top, -gable_off).rotated(Vector3.UP, axis_yaw), axis_yaw + PI, house)
	if w * d >= 6:
		_piece("Prop_Chimney" if style == "brick" else "Prop_Chimney2", Vector3(float(width_m) * 0.25, top + 0.4, -float(depth_m) * 0.15), 0.0, house)


# --- Square, props, NPC spots -------------------------------------------------

func _square() -> void:
	# The square itself is trodden earth (a wide trail drawn by the frontier).
	# Stepping stones lead from each door to the middle.
	if not Stylized.available():
		return
	var stones := ["RockPath_Round_Small_1", "RockPath_Round_Small_2", "RockPath_Round_Small_3", "RockPath_Round_Thin", "RockPath_Round_Wide"]
	for recipe: Array in HOUSES:
		var door: Vector3 = recipe[0] + Vector3(0, 0, float(recipe[2]) + 0.8).rotated(Vector3.UP, recipe[3])
		var steps := int(door.length() / 1.6)
		for k in range(1, steps - 2):
			var at := door.lerp(Vector3.ZERO, float(k) / float(steps)) + Vector3(_rng.randf_range(-0.35, 0.35), 0.0, _rng.randf_range(-0.35, 0.35))
			_nature_piece(stones[_rng.randi() % stones.size()], at, _rng.randf() * TAU)
	# A big old tree in the middle, flowers and bushes by the walls.
	var tree := MeshInstance3D.new()
	tree.mesh = Stylized.mesh("CommonTree_4", 7.5)
	tree.position = Vector3(-1.5, 0, 1.0)
	add_child(tree)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.45
	trunk.height = 2.0
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	col.shape = trunk
	body.position = tree.position + Vector3(0, 1.0, 0)
	body.add_child(col)
	add_child(body)
	for recipe: Array in HOUSES:
		var half := Vector3(float(recipe[1]), 0, float(recipe[2]))
		for side: float in [-1.0, 1.0]:
			var at: Vector3 = recipe[0] + Vector3(side * (half.x + 0.7), 0, half.z * 0.4).rotated(Vector3.UP, recipe[3])
			var bush := MeshInstance3D.new()
			bush.mesh = Stylized.mesh("Bush_Common_Flowers" if _rng.randf() < 0.5 else "Bush_Common", 0.9, false)
			bush.position = at
			bush.rotation.y = _rng.randf() * TAU
			add_child(bush)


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
		["Prop_Wagon", Vector3(8.5, 0, 3.5), 0.4],
		["Prop_Crate", Vector3(10.2, 0, -5.2), 0.2],
		["Prop_Crate", Vector3(11.3, 0, -4.6), 1.1],
		["Prop_Crate", Vector3(10.7, 1.06, -4.9), 0.6],
		["Prop_Crate", Vector3(-9.6, 0, 6.2), 0.3],
		["Prop_Crate", Vector3(4.2, 0, -9.6), 0.9],
	]
	for p: Array in props:
		var prop := _piece(p[0], p[1], p[2])
		if prop != null and String(p[0]) == "Prop_Crate":
			_fitted_collider(prop)
	_collider(self, Vector3(8.5, 0.75, 3.5 - 1.1), Vector3(2.0, 1.5, 4.0))
	# Garden fence behind the elder's house.
	for i in 5:
		_piece("Prop_WoodenFence_Single", Vector3(-19.0 + float(i) * 2.0, 0, -20.5), 0.0)
	for i in 3:
		_piece("Prop_WoodenFence_Single", Vector3(-20.0, 0, -19.5 + float(i) * 2.0), PI * 0.5)


func _npc_spots() -> void:
	# Villagers who already have art stand on their spot; the rest stay markers.
	for spot: Array in NPC_SPOTS:
		var role: String = spot[1]
		if role in ["blacksmith", "merchant"] and ResourceLoader.exists(VillageNpc.ATLAS_ROOT + ("blacksmith" if role == "blacksmith" else "shopkeeper") + ".png"):
			var npc: Node3D = VillageNpc.new()
			npc.name = "Npc_" + role
			npc.set("role", role)
			npc.set("rest_yaw", atan2(-(-spot[0] as Vector3).x, -(-spot[0] as Vector3).z))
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
	var wood := LowPoly.material("#7a5233")
	var wood_dark := LowPoly.material("#4f3522")
	var stone := LowPoly.material("#8a857b")
	var iron := LowPoly.material("#3d3d42", 0.6)
	_well(Vector3(4.6, 0, -3.0), wood, stone)
	# Market stalls either side of the market door.
	_stall(Vector3(9.6, 0, 8.4), wood, Color("#b8463c"))
	_stall(Vector3(18.6, 0, 8.4), wood, Color("#3f6f9a"))
	# Smithy yard: anvil, a glowing forge and a stack of logs.
	LowPoly.box(self, wood_dark, Vector3(0.6, 0.5, 0.6), Vector3(-17.6, 0.25, 7.6))
	LowPoly.box(self, iron, Vector3(0.95, 0.24, 0.38), Vector3(-17.6, 0.62, 7.6))
	LowPoly.box(self, iron, Vector3(0.3, 0.14, 0.2), Vector3(-18.15, 0.66, 7.6))
	_collider(self, Vector3(-17.6, 0.4, 7.6), Vector3(1.0, 0.8, 0.7))
	LowPoly.box(self, LowPoly.material("#5a554f"), Vector3(1.6, 1.0, 1.3), Vector3(-10.0, 0.5, 8.4))
	LowPoly.box(self, LowPoly.material("#2b2724"), Vector3(1.2, 0.05, 0.9), Vector3(-10.0, 1.01, 8.4))
	LowPoly.box(self, LowPoly.material("#e0561f", 0.0, 1.4), Vector3(0.7, 0.06, 0.5), Vector3(-10.0, 1.04, 8.4))
	var glow := OmniLight3D.new()
	glow.light_color = Color("#ff8a3c")
	glow.light_energy = 1.6
	glow.omni_range = 5.0
	glow.position = Vector3(-10.0, 1.5, 8.4)
	add_child(glow)
	_collider(self, Vector3(-10.0, 0.5, 8.4), Vector3(1.6, 1.0, 1.3))
	for row in 3:
		for k in 4 - row:
			var y := 0.2 + float(row) * 0.34
			var x := -18.4 + (float(k) - float(3 - row) * 0.5) * 0.36
			LowPoly.limb(self, wood, Vector3(x, y, 10.2), Vector3(x, y, 13.6), 0.18, 0.18, 7)
	_collider(self, Vector3(-18.4, 0.55, 11.9), Vector3(1.5, 1.1, 3.4))
	# Tavern terrace: table, benches, barrels.
	LowPoly.box(self, wood, Vector3(2.2, 0.1, 0.9), Vector3(-5.6, 0.78, -10.6))
	for leg: Vector2 in [Vector2(-0.95, -0.35), Vector2(0.95, -0.35), Vector2(-0.95, 0.35), Vector2(0.95, 0.35)]:
		LowPoly.box(self, wood_dark, Vector3(0.1, 0.75, 0.1), Vector3(-5.6 + leg.x, 0.37, -10.6 + leg.y))
	for side: float in [-1.0, 1.0]:
		LowPoly.box(self, wood, Vector3(2.0, 0.08, 0.34), Vector3(-5.6, 0.45, -10.6 + side * 0.85))
		LowPoly.box(self, wood_dark, Vector3(1.8, 0.4, 0.08), Vector3(-5.6, 0.22, -10.6 + side * 0.85))
	_collider(self, Vector3(-5.6, 0.45, -10.6), Vector3(2.2, 0.9, 2.0))
	for at: Vector3 in [Vector3(4.6, 0, -12.6), Vector3(5.5, 0, -12.1), Vector3(4.9, 0, -11.5), Vector3(-15.6, 0, -8.4)]:
		_barrel(at, wood, iron)
	# The tavern's cooking spit by the terrace.
	var spit: Node3D = CookingSpit.new()
	spit.name = "TavernSpit"
	spit.position = Vector3(-9.6, 0, -9.4)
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
		for k in int(hw * 2.0):
			var local := Vector3(-hw + 0.5 + float(k) + _rng.randf_range(-0.2, 0.2), 0, hd + 0.55)
			if absf(local.x) < 0.9:
				continue
			var at: Vector3 = recipe[0] + local.rotated(Vector3.UP, recipe[3])
			if _rng.randf() < 0.55:
				_plant("Flower_3_Group" if _rng.randf() < 0.5 else "Flower_4_Group", at, 0.45, false)
			else:
				_plant("Grass_Common_Short", at, 0.4, false)


func _well(at: Vector3, wood: Material, stone: Material) -> void:
	LowPoly.limb(self, stone, at, at + Vector3(0, 0.85, 0), 1.05, 1.0, 10)
	LowPoly.limb(self, LowPoly.material("#22343a", 0.3), at + Vector3(0, 0.6, 0), at + Vector3(0, 0.86, 0), 0.82, 0.82, 10)
	for side: float in [-1.0, 1.0]:
		LowPoly.box(self, wood, Vector3(0.16, 2.3, 0.16), at + Vector3(side * 0.92, 1.15, 0))
	LowPoly.limb(self, wood, at + Vector3(-0.92, 1.85, 0), at + Vector3(0.92, 1.85, 0), 0.07, 0.07, 6)
	var roof := LowPoly.material("#9c4a32")
	LowPoly.box(self, roof, Vector3(2.4, 0.08, 1.05), at + Vector3(0, 2.52, 0.42), Vector3(-34, 0, 0))
	LowPoly.box(self, roof, Vector3(2.4, 0.08, 1.05), at + Vector3(0, 2.52, -0.42), Vector3(34, 0, 0))
	LowPoly.box(self, LowPoly.material("#6b4a30"), Vector3(0.3, 0.32, 0.3), at + Vector3(0.15, 1.45, 0))
	_collider(self, at + Vector3(0, 0.6, 0), Vector3(2.1, 1.2, 2.1))


func _stall(at: Vector3, wood: Material, cloth: Color) -> void:
	var stripe := LowPoly.material(cloth)
	var pale := LowPoly.material("#efe3c8")
	LowPoly.box(self, wood, Vector3(2.6, 0.9, 1.0), at + Vector3(0, 0.45, 0))
	for corner: Vector2 in [Vector2(-1.25, -0.5), Vector2(1.25, -0.5), Vector2(-1.25, 0.6), Vector2(1.25, 0.6)]:
		LowPoly.box(self, wood, Vector3(0.12, 2.3, 0.12), at + Vector3(corner.x, 1.15, corner.y))
	for k in 6:
		LowPoly.box(self, stripe if k % 2 == 0 else pale, Vector3(0.47, 0.06, 1.7), at + Vector3(-1.175 + float(k) * 0.47, 2.32, 0.05), Vector3(-12, 0, 0))
	# Goods on the counter.
	var goods := [Color("#d9a441"), Color("#7aa04a"), Color("#c4553d"), Color("#8b6bb0")]
	for k in 4:
		LowPoly.box(self, LowPoly.material("#6b4a30"), Vector3(0.5, 0.18, 0.5), at + Vector3(-0.9 + float(k) * 0.6, 0.99, 0))
		LowPoly.box(self, LowPoly.material(goods[k]), Vector3(0.38, 0.12, 0.38), at + Vector3(-0.9 + float(k) * 0.6, 1.12, 0))
	_collider(self, at + Vector3(0, 0.5, 0), Vector3(2.7, 1.0, 1.1))


func _barrel(at: Vector3, wood: Material, iron: Material) -> void:
	LowPoly.limb(self, wood, at, at + Vector3(0, 0.45, 0), 0.34, 0.4, 9)
	LowPoly.limb(self, wood, at + Vector3(0, 0.45, 0), at + Vector3(0, 0.92, 0), 0.4, 0.34, 9)
	for y: float in [0.16, 0.76]:
		LowPoly.limb(self, iron, at + Vector3(0, y, 0), at + Vector3(0, y + 0.06, 0), 0.385, 0.385, 9)
	_collider(self, at + Vector3(0, 0.46, 0), Vector3(0.75, 0.92, 0.75))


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
	var count := 22
	for k in count:
		var angle := TAU * float(k) / float(count) + _rng.randf_range(-0.08, 0.08)
		if absf(angle_difference(angle, 0.0)) < 0.38 or absf(angle_difference(angle, PI)) < 0.38:
			continue
		var radius := _rng.randf_range(24.0, 28.0)
		var at := Vector3(cos(angle) * radius, 0, sin(angle) * radius * 0.92)
		at.y = WorldTerrain.height_at(GameData.VILLAGE_CENTER.x + at.x, GameData.VILLAGE_CENTER.z + at.z) - GameData.VILLAGE_CENTER.y
		var kind: String = kinds[_rng.randi() % kinds.size()]
		var tree_vis := _plant(kind, at, _rng.randf_range(6.0, 8.5), true)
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
