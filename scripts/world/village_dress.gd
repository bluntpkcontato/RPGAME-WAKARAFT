extends Node3D
## Capricho da vila: canteiros em volta da praça, avenida do castelo com lampiões e ciprestes,
## toldos listrados nas portas e árvores de sombra nos gramados. É filho da Village.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Kit = preload("res://scripts/world/castle_kit.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")

const PLAZA := Vector3(-1.0, 0, 0.5)      # Village.PLAZA_CENTER
const LAMPS := [Vector3(10.4, 0, -18.6), Vector3(10.4, 0, -30.4), Vector3(3.6, 0, -33.6)]
const CYPRESSES := [Vector3(10.8, 0, -34.2), Vector3(-5.8, 0, -43.4), Vector3(6.6, 0, -42.0), Vector3(20.4, 0, -44.6), Vector3(-17.6, 0, -44.4)]
const TREES := [
	[Vector3(-34.5, 0, -27.0), "CommonTree_1", 6.6], [Vector3(-35.0, 0, -42.5), "CommonTree_3", 7.2], [Vector3(-26.5, 0, -44.0), "Pine_2", 7.6],
	[Vector3(23.5, 0, -45.0), "Pine_4", 7.2], [Vector3(20.6, 0, -21.6), "CommonTree_2", 5.8], [Vector3(-35.5, 0, 2.6), "CommonTree_5", 6.4],
]


## O que os aldeões precisam contornar: [centro, raio] (village_life.gd).
static func obstacles() -> Array:
	var out: Array = []
	for at: Vector3 in LAMPS:
		out.append([at, 0.7])
	for at: Vector3 in CYPRESSES:
		out.append([at, 1.0])
	for tree: Array in TREES:
		out.append([tree[0], 1.2])
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		out.append([PLAZA + Vector3(cos(a), 0, sin(a)) * 4.9, 1.5])
	return out


func _ready() -> void:
	WorldBuild.begin(self)
	var root := Craft.node(self)
	for k in 4:
		_flower_arc(root, TAU * (k + 0.5) / 4.0)
	await WorldBuild.breathe()
	for at: Vector3 in LAMPS:
		Craft.lamp_post(root, at, Vector3(7, 0, at.z))
	for at: Vector3 in CYPRESSES:
		Kit.cypress(root, at + Vector3(0, _ground(at) - 0.1, 0), 4.6)
		Craft.solid(root, at + Vector3(0, _ground(at) + 1.0, 0), Vector3(0.7, 2.0, 0.7))
	await WorldBuild.breathe()
	_awnings(root)
	Craft.bake(root)
	await WorldBuild.breathe()
	for tree: Array in TREES:
		var mesh := Stylized.mesh(tree[1], tree[2], true)
		if mesh == null:
			continue
		var at: Vector3 = tree[0] + Vector3(0, _ground(tree[0]), 0)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = at
		mi.rotation.y = at.x * 1.7
		add_child(mi)
		Craft.solid(self, at + Vector3(0, 1.0, 0), Vector3(0.8, 2.0, 0.8))
	WorldBuild.done(self)


func _ground(at: Vector3) -> float:
	return WorldTerrain.height_at(global_position.x + at.x, global_position.z + at.z) - global_position.y


## Canteiro curvo atrás de cada banco do chafariz.
func _flower_arc(root: Node3D, middle: float) -> void:
	var span := 0.36
	var ring := Craft.node(root, PLAZA)
	var low := middle - span
	var high := middle + span
	Craft.ring_plank(ring, Kit.trim(), 4.5, 5.3, low, high, 0.0, 0.36)
	Craft.ring_plank(ring, Craft.mat("", "#4a3423"), 4.62, 5.18, low + 0.025, high - 0.025, 0.3, 0.09)
	var blooms := ["#ef7d9d", "#fff2e0", "#f4c84a", "#e2586f", "#b58be6"]
	for i in 11:
		var a := lerpf(low + 0.05, high - 0.05, i / 10.0)
		for row in 2:
			var r := 4.76 + row * 0.28
			var at := PLAZA + Vector3(cos(a) * r, 0.44, sin(a) * r)
			Craft.ball(root, Craft.mat("", ["#3f8a3f", "#4f9c46"][(i + row) % 2]), at, 0.17, Vector3(1.1, 0.8, 1.1))
			for f in 3:
				var b := f * 2.1 + i
				Craft.ball(root, Craft.mat("", blooms[(i + row * 2) % 5]), at + Vector3(cos(b) * 0.09, 0.13 + 0.02 * f, sin(b) * 0.09), 0.065)
	var spot := PLAZA + Vector3(cos(middle), 0, sin(middle)) * 4.85
	var body := Craft.node(root, spot, -middle)
	Craft.solid(body, Vector3(0, 0.25, 0), Vector3(0.8, 0.5, 3.4))


## Toldo listrado sobre a porta das casas de moradia.
func _awnings(root: Node3D) -> void:
	var village: GDScript = load("res://scripts/world/village.gd")
	var colors := ["#c23b45", "#2f8f96", "#d9963a", "#4a6fc4"]
	var n := 0
	for recipe: Array in village.HOUSES:
		if str(recipe[6]) != "Casa":
			continue
		n += 1
		if n % 3 == 0:
			continue
		var half := Vector2(float(recipe[1]), float(recipe[2]))
		var door_x := -half.x + 2.0 * (float(int(recipe[1]) / 2) + 0.5)
		var house := Craft.node(root, recipe[0], float(recipe[3]))
		var stripes := 7
		var wide := 1.75
		for i in stripes:
			var x0 := door_x - wide * 0.5 + wide * i / stripes
			var x1 := x0 + wide / stripes
			var hex: String = colors[n % 4] if i % 2 == 0 else "#fbf1dc"
			var rows: Array = []
			for k in 6:
				var t := k / 4.0
				var y := 2.86 - 0.5 * minf(t, 1.0) - (0.24 if k == 5 else 0.0)
				var z := half.y + 0.1 + 1.05 * minf(t, 1.0)
				rows.append([Vector3(x0, y, z), Vector3((x0 + x1) * 0.5, y - (0.06 if k == 5 else 0.0), z), Vector3(x1, y, z)])
			Craft.cloth(house, Craft.mat("cloth", hex), rows)
		for s: float in [-1.0, 1.0]:
			var x := door_x + s * wide * 0.5
			Craft.tube(house, Craft.mat("iron", "#2f3034"), [Vector3(x, 1.95, half.y + 0.05), Vector3(x, 2.34, half.y + 1.1)], 0.025, 5)
