extends RefCounted
## Peças que o Modo Criador põe no mundo. A frente de cada peça é +Z e o pé fica em y = 0.
## Nunca mude um código já usado: ele está gravado no mundo salvo. Peça nova é só uma linha.

const Craft = preload("res://scripts/world/village_craft.gd")
const CastleKit = preload("res://scripts/world/castle_kit.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const SnowKit = preload("res://scripts/world/snow_kit.gd")
const Structures = preload("res://scripts/world/structure_models.gd")

const KIT := "res://assets/third_party/quaternius-village/%s.gltf"
const SURVIVAL := "res://assets/third_party/kenney/survival-kit/%s.glb"
const TRIPO := "res://assets/world/incoming_tripo/%s.glb"

## [código, nome, jeito de fazer, dados, colisão]
## colisão: "" nenhuma, "box" caixa, "mesh" a forma exata (porta aberta, escada, piso),
## "trunk" só o tronco, "own" a peça já traz a dela.
const GROUPS := [
	["Casas / Houses", [
		["casa_pequena", "Casa pequena / Small house", "house", [2, 3, "plaster", 1], "own"],
		["casa_sobrado", "Sobrado / Two-storey house", "house", [3, 3, "plaster", 2], "own"],
		["casa_grande", "Casa grande / Large house", "house", [4, 3, "plaster", 2], "own"],
		["casa_tijolo", "Casa de tijolo / Brick house", "house", [3, 3, "brick", 1], "own"],
		["casa_tijolo_2", "Sobrado de tijolo / Brick two-storey", "house", [4, 3, "brick", 2], "own"],
		["chale", "Chalé / Cottage", "scene", [TRIPO, "cottage_house", 1.0], "mesh"],
		["ferraria", "Casa da forja / Forge house", "scene", [TRIPO, "forge_house", 1.0], "mesh"],
		["forja", "Forja aberta / Open smithy", "craft", ["smithy"], "own"],
	]],
	["Castelo / Castle", [
		["torre", "Torre / Tower", "castle", ["tower", 1.7, 6.0, 4.6], "own"],
		["torre_alta", "Torre alta / Tall tower", "castle", ["tower", 2.4, 11.0, 6.0], "own"],
		["muralha", "Muralha 6 m / Rampart 6 m", "castle", ["wall", 6.0], "own"],
		["muralha_12", "Muralha 12 m / Rampart 12 m", "castle", ["wall", 12.0], "own"],
		["coluna", "Coluna / Column", "castle", ["column", 4.0, 0.35], "box"],
		["cavaleiro", "Estátua de cavaleiro / Knight statue", "castle", ["knight"], "box"],
		["cipreste", "Cipreste / Cypress", "castle", ["cypress", 5.0], "trunk"],
	]],
	["Paredes / Walls", [
		["parede", "Parede de reboco / Plaster wall", "scene", [KIT, "Wall_Plaster_Straight", 1.0], "mesh"],
		["parede_vigas", "Parede com vigas / Timbered wall", "scene", [KIT, "Wall_Plaster_WoodGrid", 1.0], "mesh"],
		["parede_janela", "Parede com janela / Window wall", "kit", [["Wall_Plaster_Window_Wide_Round"], ["Window_Wide_Round1"]], "mesh"],
		["parede_porta", "Parede com vão de porta / Doorway wall", "scene", [KIT, "Wall_Plaster_Door_Round", 1.0], "mesh"],
		["tijolo", "Parede de tijolo / Brick wall", "scene", [KIT, "Wall_UnevenBrick_Straight", 1.0], "mesh"],
		["tijolo_janela", "Tijolo com janela / Brick window", "kit", [["Wall_UnevenBrick_Window_Wide_Round"], ["Window_Wide_Round1"]], "mesh"],
		["tijolo_porta", "Tijolo com vão de porta / Brick doorway", "scene", [KIT, "Wall_UnevenBrick_Door_Round", 1.0], "mesh"],
		["arco", "Arco / Arch", "scene", [KIT, "Wall_Arch", 1.0], "mesh"],
		["quina", "Quina de madeira / Wood corner", "scene", [KIT, "Corner_Exterior_Wood", 1.0], "mesh"],
		["quina_tijolo", "Quina de tijolo / Brick corner", "scene", [KIT, "Corner_Exterior_Brick", 1.0], "mesh"],
		["porta", "Porta / Door", "scene", [KIT, "Door_1_Round", 1.0], "mesh"],
	]],
	["Piso e teto / Floor, roof", [
		["piso", "Piso de madeira / Wood floor", "scene", [KIT, "Floor_WoodDark", 1.0], "mesh"],
		["piso_claro", "Piso claro / Light floor", "scene", [KIT, "Floor_WoodLight", 1.0], "mesh"],
		["piso_tijolo", "Piso de tijolo / Brick floor", "scene", [KIT, "Floor_UnevenBrick", 1.0], "mesh"],
		["escada", "Escada de pedra / Stone stairs", "scene", [KIT, "Stairs_Exterior_Straight", 1.0], "mesh"],
		["escada_dentro", "Escada de madeira / Wood stairs", "scene", [KIT, "Stair_Interior_Solid", 1.0], "mesh"],
		["sacada", "Sacada / Balcony", "scene", [KIT, "Balcony_Simple_Straight", 1.0], "mesh"],
		["telhado_4x4", "Telhado 4x4 / Roof 4x4", "scene", [KIT, "Roof_RoundTiles_4x4", 1.0], "mesh"],
		["telhado_4x6", "Telhado 4x6 / Roof 4x6", "scene", [KIT, "Roof_RoundTiles_4x6", 1.0], "mesh"],
		["telhado_6x8", "Telhado 6x8 / Roof 6x8", "scene", [KIT, "Roof_RoundTiles_6x8", 1.0], "mesh"],
		["telhado_torre", "Telhado de torre / Tower roof", "scene", [KIT, "Roof_Tower_RoundTiles", 1.0], "mesh"],
		["oitao_4", "Oitão 4 m / Gable 4 m", "scene", [KIT, "Roof_Front_Brick4", 1.0], "mesh"],
		["oitao_6", "Oitão 6 m / Gable 6 m", "scene", [KIT, "Roof_Front_Brick6", 1.0], "mesh"],
		["chamine", "Chaminé / Chimney", "scene", [KIT, "Prop_Chimney", 1.0], "mesh"],
	]],
	["Objetos / Props", [
		["chafariz", "Chafariz / Fountain", "craft", ["fountain"], "own"],
		["poco", "Poço / Well", "craft", ["well"], "own"],
		["lampiao", "Lampião / Lamp post", "craft", ["lamp"], "own"],
		["banca_pocoes", "Banca de poções / Potion stall", "craft", ["stall", "#b8463c", "potions"], "own"],
		["banca_comida", "Banca de comida / Food stall", "craft", ["stall", "#3f6f9a", "food"], "own"],
		["mesa", "Mesa de taverna / Tavern table", "craft", ["table"], "own"],
		["barril", "Barril / Barrel", "craft", ["barrel"], "box"],
		["saco", "Saco / Sack", "craft", ["sack"], "box"],
		["caixote", "Caixote / Crate", "scene", [KIT, "Prop_Crate", 1.0], "box"],
		["carroca", "Carroça / Wagon", "scene", [KIT, "Prop_Wagon", 1.0], "box"],
		["bau", "Baú de enfeite / Decorative chest", "structure", ["chest"], "own"],
		["fogueira", "Fogueira de enfeite / Decorative campfire", "structure", ["campfire"], "box"],
		["barraca", "Barraca / Tent", "scene", [SURVIVAL, "tent", 4.0], "box"],
		["cerca", "Cerca de madeira / Wooden fence", "scene", [KIT, "Prop_WoodenFence_Single", 1.0], "box"],
		["grade", "Grade de ferro / Iron fence", "scene", [KIT, "Prop_MetalFence_Simple", 1.0], "box"],
		["rampa", "Rampa de madeira / Wooden ramp", "structure", ["ramp"], "own"],
	]],
	["Natureza / Nature", [
		["arvore", "Árvore / Tree", "nature", ["CommonTree_1", 6.0, true], "trunk"],
		["arvore_2", "Árvore larga / Wide tree", "nature", ["CommonTree_3", 7.0, true], "trunk"],
		["pinheiro", "Pinheiro / Pine", "nature", ["Pine_1", 7.0, true], "trunk"],
		["pinheiro_2", "Pinheiro alto / Tall pine", "nature", ["Pine_3", 9.0, true], "trunk"],
		["arvore_seca", "Árvore seca / Dead tree", "nature", ["DeadTree_1", 5.0, true], "trunk"],
		["arvore_torta", "Árvore torta / Twisted tree", "nature", ["TwistedTree_1", 7.0, true], "trunk"],
		["arbusto", "Arbusto / Bush", "nature", ["Bush_Common", 0.9, false], ""],
		["arbusto_flor", "Arbusto florido / Flowering bush", "nature", ["Bush_Common_Flowers", 0.9, false], ""],
		["flores", "Flores / Flowers", "nature", ["Flower_3_Group", 0.5, false], ""],
		["samambaia", "Samambaia / Fern", "nature", ["Fern_1", 0.6, false], ""],
		["pedra", "Pedra / Rock", "nature", ["Rock_Medium_1", 1.2, false], "mesh"],
		["pedra_2", "Pedra grande / Large rock", "nature", ["Rock_Medium_2", 2.6, false], "mesh"],
		["pinheiro_neve", "Pinheiro nevado / Snowy pine", "snow", ["pine", 6.0], "trunk"],
		["arvore_gelo", "Árvore de gelo / Frost tree", "snow", ["frost_tree", 5.0], "trunk"],
		["cristais", "Cristais de gelo / Ice shards", "snow", ["shards", 1.6], "mesh"],
	]],
]

static var _rows := {}
static var _warm := {}


static func row(id: String) -> Array:
	if _rows.is_empty():
		for group: Array in GROUPS:
			for entry: Array in group[1]:
				_rows[entry[0]] = entry
	return _rows.get(id, [])


static func title(id: String) -> String:
	var found := row(id)
	return str(found[1]) if not found.is_empty() else id


## Monta a peça. `home` está na árvore e na origem: algumas receitas só funcionam assim.
## A primeira de cada tipo é feita; as outras são cópias, com as mesmas malhas.
static func build(id: String, home: Node3D) -> Node3D:
	var entry := row(id)
	if entry.is_empty():
		return null
	if not is_instance_valid(_warm.get(id)):
		var made := _make(entry, home)
		if made == null:
			return null
		_warm[id] = made
	return (_warm[id] as Node3D).duplicate() as Node3D


## Solta os moldes ao fechar o jogo ou a partida.
static func forget() -> void:
	for node: Variant in _warm.values():
		if is_instance_valid(node):
			(node as Node).free()
	_warm.clear()


static func _make(entry: Array, home: Node3D) -> Node3D:
	var root := Node3D.new()
	home.add_child(root)
	var data: Array = entry[3]
	match str(entry[2]):
		"scene":
			_scene(root, str(data[0]) % data[1], float(data[2]))
		"kit":
			for part: Array in data:
				_scene(root, KIT % part[0], 1.0)
		"house":
			var maker: Node3D = load("res://scripts/world/creator_house.gd").new()
			home.add_child(maker)
			root.add_child(maker.call("make", data[0], data[1], data[2], data[3]))
			home.remove_child(maker)
			maker.free()
		"craft":
			_craft(root, data)
			Craft.bake(root)
		"castle":
			_castle(root, data)
			Craft.bake(root)
		"nature":
			var leaf := MeshInstance3D.new()
			leaf.mesh = Stylized.mesh(data[0], data[1], data[2])
			root.add_child(leaf)
		"snow":
			var ice := MeshInstance3D.new()
			ice.mesh = SnowKit.pine(7, data[1], float(data[1]) * 0.3) if data[0] == "pine" \
					else (SnowKit.frost_tree(7, data[1]) if data[0] == "frost_tree" else SnowKit.shards(7, data[1]))
			ice.material_override = SnowKit.mat("#ffffff", 1.0, 1.0 if data[0] == "shards" else 0.0)
			root.add_child(ice)
		"structure":
			var built := Structures.build(data[0], root, {}, false)
			if built["shape"] != null:
				_body(root, built["shape"], built["offset"])
	_collide(root, str(entry[4]))
	home.remove_child(root)
	return root


static func _scene(root: Node3D, path: String, size: float) -> void:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.scale = Vector3.ONE * size
	root.add_child(node)


static func _craft(root: Node3D, data: Array) -> void:
	match str(data[0]):
		"smithy": Craft.smithy(root, Vector3.ZERO, 0.0)
		"fountain": Craft.fountain(root, Vector3.ZERO)
		"well": Craft.well(root, Vector3.ZERO)
		"lamp": Craft.lamp_post(root, Vector3.ZERO, Vector3(0, 0, 5))
		"stall": Craft.stall(root, Vector3.ZERO, 0.0, data[1], data[2])
		"table": Craft.tavern_table(root, Vector3.ZERO)
		"barrel": Craft.barrel(root, Vector3.ZERO)
		"sack": Craft.sack(root, Vector3.ZERO)


static func _castle(root: Node3D, data: Array) -> void:
	match str(data[0]):
		"tower":
			var r := float(data[1])
			var h := float(data[2])
			CastleKit.tower(root, Vector3.ZERO, r, h, {"stone": CastleKit.SAND, "roof": data[3], "flag": true, "windows": 4})
			var round := CylinderShape3D.new()
			round.radius = r
			round.height = h
			_body(root, round, Vector3(0, h * 0.5, 0))
		"wall":
			var half := float(data[1]) * 0.5
			CastleKit.rampart(root, Vector3(-half, 0, 0), Vector3(half, 0, 0), 3.6, 1.25, CastleKit.SAND, Callable(), true)
		"column": CastleKit.column(root, Vector3.ZERO, data[1], data[2])
		"knight": CastleKit.knight_statue(root, Vector3.ZERO, 0.0)
		"cypress": CastleKit.cypress(root, Vector3.ZERO, data[1])


static func _body(root: Node3D, shape: Shape3D, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at
	body.add_child(col)
	root.add_child(body)


static func _collide(root: Node3D, how: String) -> void:
	if how.is_empty() or how == "own":
		return
	var box := bounds(root)
	match how:
		"box":
			var shape := BoxShape3D.new()
			shape.size = box.size
			_body(root, shape, box.get_center())
		"trunk":
			var trunk := CylinderShape3D.new()
			trunk.radius = clampf(box.size.y * 0.05, 0.2, 0.5)
			trunk.height = 2.4
			_body(root, trunk, Vector3(0, 1.2, 0))
		"mesh":
			for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				if mi.mesh == null:
					continue
				var faces := mi.mesh.get_faces()
				if faces.is_empty():
					continue
				var shape := ConcavePolygonShape3D.new()
				shape.backface_collision = true
				shape.set_faces((root.global_transform.affine_inverse() * mi.global_transform) * faces)
				_body(root, shape, Vector3.ZERO)


## Tudo o que se vê em `root`, no espaço dele (ou do mundo).
static func bounds(root: Node3D, world := false) -> AABB:
	var out := AABB()
	var first := true
	var frame := Transform3D.IDENTITY if world else root.global_transform.affine_inverse()
	var parts: Array = root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		parts.append(root)
	for part: GeometryInstance3D in parts:
		if part is Label3D or not part.visible or part is GPUParticles3D or part is CPUParticles3D:
			continue
		var box := part.get_aabb()
		if box.size.length_squared() < 0.0001:
			continue
		box = frame * part.global_transform * box
		out = box if first else out.merge(box)
		first = false
	return out
