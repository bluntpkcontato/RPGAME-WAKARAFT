extends RefCounted
## Masmorra do Forte Caído: guarita, bloco de celas, arsenal e o salão do Comandante.
## Pedra escura do forte, ferro, fogo de braseiro e as lanças de gelo que o Dragão deixou.
## Usa o mapa de CaveMaps e as regras de CaveScene; aqui fica só o que é próprio do forte.
##
## Marcas só daqui:  j grade de cela   J porta aberta da cela   l catre   T mesa   r armeiro   s espadas fincadas
##   h monte de caveiras   k estátua de guarda   i gaiola
## A câmera olha do sudeste: parede ao norte e a oeste é alta, a da frente é baixa.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Maps = preload("res://scripts/world/cave_maps.gd")
const CaveScene = preload("res://scripts/world/cave_scene.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Kit = preload("res://scripts/world/snow_kit.gd")
const Ice = preload("res://scripts/world/snow_ice.gd")
const IceCave = preload("res://scripts/world/cave_ice.gd")
const FireShader = preload("res://shaders/fort_fire.gdshader")
const StainShader = preload("res://shaders/fort_stain.gdshader")
const BONES := "res://assets/props/fort/fort_bones.glb"
const CELL := Maps.CELL
const STONES := ["#565e6e", "#4a5262", "#626a79", "#505868"]
const TRIM := "#7f899b"
const IRON := "#343b49"
const WOOD := "#5a4238"
const RAG := "#6e2230"
const COURSE := 0.84
const COURSES := 4


static func _stone(rng: RandomNumberGenerator, snow := 0.35) -> ShaderMaterial:
	return Kit.mat(STONES[rng.randi() % STONES.size()], snow)


static func build(parent: Node3D, id: String) -> Node3D:
	var cave: Dictionary = Maps.CAVES[id]
	var root := Node3D.new()
	root.name = "Gallery_%s" % id
	parent.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var stone := Node3D.new()
	stone.name = "Stone"
	root.add_child(stone)
	CaveScene._floor(root, id)
	CaveScene._colliders(root, id)
	# O que é juntado durante a montagem e vira um desenho só no fim.
	var kit := {"fires": [], "lights": [], "stains": [], "skulls": [], "bones": []}
	_walls(root, stone, id, rng, kit)
	await WorldBuild.breathe()
	var solid := Node3D.new()
	solid.name = "Furniture"
	root.add_child(solid)
	for row in Maps.rows(id):
		await WorldBuild.breathe()
		for col in Maps.cols(id):
			var at := Maps.to_world(id, col, row)
			match Maps.tile(id, col, row):
				"f":
					_brazier(root, stone, at, cave, rng, kit)
				"p": _pillar(stone, at, rng)
				"o":
					_fallen(stone, at, rng)
					_stain(kit, at + Vector3(rng.randf_range(-0.3, 0.3), 0, 0.2), 0, rng.randf_range(2.6, 3.4), 1.0, rng)
				"h": _heap(at, rng, kit)
				"k": _statue(root, stone, solid, at)
				"i": _gibbet(stone, solid, at, rng, kit)
				"s": _planted(stone, at, rng)
				"b": IceCave._supplies(stone, at, rng)
				"j": _bars(stone, solid, at)
				"J": _cell_door(stone, at)
				"l": _bunk(stone, solid, at, Maps.tile(id, col - 1, row) == "#", rng)
				"T": _table(stone, solid, at)
				"r": _rack(stone, solid, at, rng)
				"U": CaveScene._stairs(root, stone, at, cave)
				"C": CaveScene._hoard(stone, at, rng)
	_carpet(stone, id, rng)
	await WorldBuild.breathe()
	# Luar que entra pelo teto aberto do salão: a luta precisa ser lida.
	for spot: Vector2i in [Vector2i(8, 3), Vector2i(15, 3), Vector2i(8, 8), Vector2i(15, 8), Vector2i(11, 5), Vector2i(11, 15), Vector2i(11, 24), Vector2i(11, 30)]:
		CaveScene._light(root, Maps.to_world(id, spot.x, spot.y) + Vector3(0, 4.6, 0), Color("#a9cdf5"), 1.7 if spot.y > 10 else 2.3, 11.0)
	_spears(root, id, rng)
	await WorldBuild.breathe()
	_dress_floor(stone, id, rng, kit)
	await WorldBuild.breathe()
	_lay_bones(root, kit)
	await WorldBuild.breathe()
	_lay_stains(root, kit["stains"])
	await WorldBuild.breathe()
	_fire(root, kit["fires"], kit["lights"])
	await WorldBuild.breathe()
	IceCave._motes(root, id)
	Craft.bake(stone)
	await WorldBuild.breathe()
	return root


# --- Paredes -----------------------------------------------------------------------------

## Fiadas de blocos escuros. Todos os blocos de um tom são um desenho só.
static func _walls(root: Node3D, stone: Node3D, id: String, rng: RandomNumberGenerator, kit: Dictionary) -> void:
	var frames: Array = [[], [], [], []]
	var put := func(at: Vector3, size: Vector3) -> void:
		var tilt := Basis.from_euler(Vector3(0, deg_to_rad(rng.randf_range(-1.6, 1.6)), 0))
		(frames[rng.randi() % 4] as Array).append(Transform3D(tilt.scaled_local(size), at))
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			if Maps.tile(id, col, row) != "#" or not CaveScene._touches(id, col, row, false):
				continue
			var c := Maps.to_world(id, col, row)
			if CaveScene._in_front(id, col, row):
				# Muro desabado: pedras de tamanhos e alturas diferentes, sem fileira certinha.
				var split := rng.randf_range(-0.35, 0.35)
				for s: float in [-0.5, 0.5]:
					var cut := split if s < 0.0 else -split
					for piece: Array in [[-1.0, cut], [cut, 1.0]]:
						var long: float = piece[1] - piece[0]
						var tall := rng.randf_range(0.46, 0.76)
						put.call(c + Vector3(s, tall * 0.5, (float(piece[0]) + float(piece[1])) * 0.5), Vector3(0.96, tall, long - 0.03))
				if rng.randf() < 0.30 and not CaveScene._near_trial(id, col, row):   # fiada que ainda resistiu
					var side := -0.5 if rng.randf() < 0.5 else 0.5
					put.call(c + Vector3(side, 0.84, rng.randf_range(-0.3, 0.3)), Vector3(0.94, 0.36, rng.randf_range(0.9, 1.3)))
				elif rng.randf() < 0.55:
					_stain(kit, c + Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)), 3, 1.9, 1.0, rng)
					var top: Transform3D = kit["stains"].back()[0]
					top.origin.y = 0.785
					kit["stains"].back()[0] = top
				continue
			for k in COURSES:
				var y := COURSE * (k + 0.5)
				if k % 2 == 0:
					for s: float in [-0.5, 0.5]:
						put.call(c + Vector3(s, y, rng.randf_range(-0.03, 0.03)), Vector3(0.98, COURSE * 0.97, 1.98))
				else:
					put.call(c + Vector3(0, y, rng.randf_range(-0.03, 0.03)), Vector3(1.22, COURSE * 0.97, 1.98))
					for s: float in [-0.81, 0.81]:
						put.call(c + Vector3(s, y, 0), Vector3(0.36, COURSE * 0.97, 1.98))
			# Capeamento com neve que caiu pelas frestas.
			Craft.block(stone, Kit.mat(TRIM, 0.95), Vector3(CELL * 1.02, 0.24, CELL * 1.02), c + Vector3(0, COURSE * COURSES + 0.10, 0), Vector3.ZERO, 0.05)
			if Maps.tile(id, col, row + 1) != "#":
				_wall_dressing(stone, row, col, c + Vector3(0, 0, CELL * 0.5), 0.0, rng, kit)
			if Maps.tile(id, col + 1, row) != "#":
				_wall_dressing(stone, row, row, c + Vector3(CELL * 0.5, 0, 0), PI * 0.5, rng, kit)
	var sample := Node3D.new()
	var block := Craft.block(sample, Kit.mat(STONES[0], 0.35), Vector3.ONE, Vector3.ZERO, Vector3.ZERO, 0.05).mesh
	sample.free()
	for tone in 4:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = block
		mm.instance_count = (frames[tone] as Array).size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, frames[tone][i])
		var node := MultiMeshInstance3D.new()
		node.name = "Blocks%d" % tone
		node.multimesh = mm
		node.material_override = Kit.mat(STONES[tone], 0.30)
		root.add_child(node)


## Face das paredes altas (sul e leste, as que a câmera vê). `step` conta as células ao longo dela.
static func _wall_dressing(stone: Node3D, row: int, step: int, at: Vector3, yaw: float, rng: RandomNumberGenerator, kit: Dictionary) -> void:
	var n := Craft.node(stone, at, yaw)
	var place := Transform3D(Basis(Vector3.UP, yaw), at)
	var o := Vector3.ZERO
	# Contraforte entre um trecho e outro.
	if step % 2 == 0:
		for k in 4:
			Craft.block(n, _stone(rng, 0.3), Vector3(0.62 - k * 0.05, 0.82, 0.40 - k * 0.05), Vector3(-1.0, 0.42 + k * 0.84, 0.10), Vector3(0, rng.randf_range(-2, 2), 0), 0.06)
		Craft.block(n, Kit.mat(TRIM, 0.95), Vector3(0.72, 0.20, 0.50), Vector3(-1.0, 3.42, 0.10), Vector3.ZERO, 0.04)
	Craft.block(n, Kit.mat(TRIM, 0.7), Vector3(2.0, 0.22, 0.22), Vector3(0, 0.11, 0.05), Vector3.ZERO, 0.04)
	var hall := row <= 10
	var jail := row >= 19 and row <= 26
	var pick := step % 3
	if jail:
		if pick == 0:
			_window(n)
		else:
			_chains(n, o + Vector3(0.1, 0, 0.06), rng)
		if rng.randf() < 0.75:
			_wall_stain(kit, place, rng)
	elif pick == 0:
		_banner(n, o + Vector3(0, 0, 0.10), rng)
	elif pick == 1:
		_sconce(n, kit, place)
	else:
		_arms(n, hall)
		if not hall and rng.randf() < 0.6:
			_wall_stain(kit, place, rng)
	if rng.randf() < 0.45:
		Ice.fringe(n, Vector3(-0.8, COURSE * COURSES, 0.08), Vector3(0.9, COURSE * COURSES, 0.08), rng.randf_range(0.3, 0.7), rng, 0.3)


static func _wall_stain(kit: Dictionary, place: Transform3D, rng: RandomNumberGenerator) -> void:
	var size := rng.randf_range(1.3, 1.8)
	var turn := place.basis * Basis(Vector3.RIGHT, PI * 0.5)
	kit["stains"].append([Transform3D(turn.scaled_local(Vector3(size, 1, size)), place * Vector3(rng.randf_range(0.0, 0.3), rng.randf_range(1.1, 1.5), 0.075)), Color(rng.randf(), 2.0, 1.0, 1.0)])


## Fresta gradeada com a noite azul por trás.
static func _window(n: Node3D) -> void:
	Craft.block(n, Craft.mat("glow", "#3f7fc0", 0.55), Vector3(0.72, 0.86, 0.04), Vector3(0.05, 2.35, 0.03), Vector3.ZERO, 0.01)
	for part: Array in [[Vector3(1.0, 0.16, 0.20), Vector3(0.05, 1.86, 0.08)], [Vector3(1.0, 0.18, 0.18), Vector3(0.05, 2.86, 0.07)], [Vector3(0.16, 0.9, 0.16), Vector3(-0.38, 2.35, 0.07)], [Vector3(0.16, 0.9, 0.16), Vector3(0.48, 2.35, 0.07)]]:
		Craft.block(n, Kit.mat(TRIM, 0.6), part[0], part[1], Vector3.ZERO, 0.03)
	for i in 3:
		Craft.tube(n, Kit.mat(IRON, 0.2), [Vector3(-0.17 + i * 0.22, 1.92, 0.09), Vector3(-0.17 + i * 0.22, 2.8, 0.09)], 0.03, 5)


## Escudo da guarnição sobre duas espadas cruzadas.
static func _arms(n: Node3D, grand: bool) -> void:
	var y := 2.05
	for s: float in [-1.0, 1.0]:
		var sword := Craft.node(n, Vector3(0.05, y, 0.12))
		sword.rotation.z = s * 0.82
		Craft.block(sword, Kit.mat("#a9bad0", 0.0), Vector3(0.11, 1.25, 0.03), Vector3(0, 0.12, 0), Vector3.ZERO, 0.01)
		Craft.block(sword, Kit.mat("#a87c40", 0.0), Vector3(0.36, 0.07, 0.06), Vector3(0, -0.52, 0), Vector3.ZERO, 0.015)
		Craft.tube(sword, Kit.mat("#4a2c30", 0.0), [Vector3(0, -0.55, 0), Vector3(0, -0.80, 0)], 0.032, 6)
	var shield := Craft.node(n, Vector3(0.05, y, 0.17))
	shield.rotation.x = PI * 0.5
	var r := 0.48 if grand else 0.40
	Craft.lathe(shield, Kit.mat(RAG if grand else "#3a4a68", 0.0), [Vector2(r, 0.0), Vector2(r * 0.94, 0.06), Vector2(r * 0.3, 0.13), Vector2(0.0, 0.14)], Vector3.ZERO, 16)
	Craft.tube(shield, Kit.mat("#7f8da4", 0.0), Craft.circle_points(Vector3(0, 0.03, 0), r, 0.0, TAU, 18), 0.045, 5)
	Craft.lathe(shield, Kit.mat("#c0924e", 0.0), [Vector2(0.14, 0.10), Vector2(0.10, 0.19), Vector2(0.0, 0.23)], Vector3.ZERO, 10)


## Tocha de parede.
static func _sconce(n: Node3D, kit: Dictionary, place: Transform3D) -> void:
	var iron := Kit.mat(IRON, 0.2)
	Craft.block(n, iron, Vector3(0.22, 0.5, 0.07), Vector3(0.05, 1.75, 0.05), Vector3.ZERO, 0.02)
	Craft.tube(n, iron, [Vector3(0.05, 1.62, 0.07), Vector3(0.05, 1.58, 0.28), Vector3(0.05, 1.78, 0.38)], 0.035, 6)
	Craft.tube(n, Kit.mat(WOOD, 0.0), [Vector3(0.05, 1.60, 0.34), Vector3(0.05, 2.08, 0.42)], [0.045, 0.065], 7)
	Craft.lathe(n, iron, [Vector2(0.06, 0.0), Vector2(0.13, 0.12), Vector2(0.10, 0.12), Vector2(0.0, 0.05)], Vector3(0.05, 1.98, 0.41), 8)
	kit["fires"].append([place * Vector3(0.05, 2.05, 0.43), 0.42])


## Pano rasgado da guarnição, com o escudo bordado.
static func _banner(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	Craft.tube(stone, Kit.mat(IRON, 0.5), [at + Vector3(-0.72, 3.05, 0.05), at + Vector3(0.72, 3.05, 0.05)], 0.045, 6)
	for k in 4:
		var x := -0.56 + k * 0.28
		var drop := rng.randf_range(1.5, 2.3)
		Craft.cloth(stone, Craft.mat("cloth", RAG if k % 2 == 0 else "#571a28"), [
			[at + Vector3(x, 3.03, 0.05), at + Vector3(x + 0.285, 3.03, 0.05)],
			[at + Vector3(x, 3.03 - drop * 0.5, 0.12), at + Vector3(x + 0.285, 3.03 - drop * 0.5, 0.10)],
			[at + Vector3(x + 0.06, 3.03 - drop, 0.06), at + Vector3(x + 0.20, 3.03 - drop * 0.93, 0.08)]])
	Craft.block(stone, Craft.mat("solid_iron", "#b98d4c"), Vector3(0.34, 0.34, 0.03), at + Vector3(0, 2.35, 0.15), Vector3(0, 0, 45), 0.01)
	Craft.block(stone, Kit.mat("#3a4a68", 0.0), Vector3(0.20, 0.20, 0.03), at + Vector3(0, 2.35, 0.17), Vector3(0, 0, 45), 0.01)


static func _chains(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var iron := Kit.mat(IRON, 0.25)
	for s: float in [-0.35, 0.35]:
		Craft.block(stone, iron, Vector3(0.16, 0.16, 0.08), at + Vector3(s, 1.9, 0), Vector3.ZERO, 0.02)
		var links := rng.randi_range(4, 7)
		for i in links:
			Craft.tube(stone, iron, Craft.circle_points(Vector3.ZERO, 0.055, 0.0, TAU, 7), 0.016, 4, at + Vector3(s, 1.78 - i * 0.10, 0.03))
		Craft.tube(stone, iron, Craft.circle_points(Vector3.ZERO, 0.10, 0.0, TAU, 9), 0.024, 5, at + Vector3(s, 1.72 - links * 0.10, 0.03))


# --- Celas ---------------------------------------------------------------------------------

## Grade de ferro no sentido norte-sul (o corredor corre entre as celas).
static func _bars(stone: Node3D, solid: Node3D, at: Vector3) -> void:
	var iron := Kit.mat(IRON, 0.35)
	for i in 5:
		var z := -0.8 + i * 0.4
		Craft.tube(stone, iron, [at + Vector3(0, 0, z), at + Vector3(0, 2.5, z)], 0.05, 6)
	for y: float in [0.25, 1.35, 2.35]:
		Craft.block(stone, iron, Vector3(0.10, 0.12, CELL), at + Vector3(0, y, 0), Vector3.ZERO, 0.02)
	Craft.solid(solid, at + Vector3(0, 1.3, 0), Vector3(0.3, 2.6, CELL))


## Porta que alguém arrombou por dentro: batente e folha caída para o corredor.
static func _cell_door(stone: Node3D, at: Vector3) -> void:
	var iron := Kit.mat(IRON, 0.35)
	for z: float in [-0.95, 0.95]:
		Craft.block(stone, iron, Vector3(0.18, 2.6, 0.16), at + Vector3(0, 1.3, z), Vector3.ZERO, 0.02)
	Craft.block(stone, iron, Vector3(0.18, 0.18, CELL), at + Vector3(0, 2.55, 0), Vector3.ZERO, 0.02)
	var leaf := Craft.node(stone, at + Vector3(0.0, 0, -0.88), -0.35)
	for i in 4:
		Craft.tube(leaf, iron, [Vector3(0.25 + i * 0.36, 0.1, 0), Vector3(0.25 + i * 0.36, 2.35, 0)], 0.042, 6)
	for y: float in [0.2, 1.3, 2.3]:
		Craft.block(leaf, iron, Vector3(1.5, 0.11, 0.09), Vector3(0.75, y, 0), Vector3.ZERO, 0.02)


static func _bunk(stone: Node3D, solid: Node3D, at: Vector3, west: bool, rng: RandomNumberGenerator) -> void:
	var n := Craft.node(stone, at + Vector3(-0.35 if west else 0.35, 0, 0), rng.randf_range(-0.05, 0.05))
	var wood := Kit.mat(WOOD, 0.4)
	for x: float in [-0.48, 0.48]:
		for z: float in [-0.82, 0.82]:
			Craft.block(n, wood, Vector3(0.12, 0.62, 0.12), Vector3(x, 0.31, z), Vector3.ZERO, 0.02)
	Craft.block(n, wood, Vector3(1.05, 0.10, 1.76), Vector3(0, 0.42, 0), Vector3.ZERO, 0.02)
	Craft.block(n, Craft.mat("cloth", "#8c8470"), Vector3(0.92, 0.14, 1.60), Vector3(0, 0.53, 0), Vector3(0, 1.5, 0), 0.05)
	Craft.block(n, Craft.mat("cloth", "#4a5a78"), Vector3(0.98, 0.10, 0.92), Vector3(0.03, 0.61, 0.32), Vector3(0, -4, 2), 0.04)
	Craft.ball(n, Craft.mat("cloth", "#b9b29e"), Vector3(0, 0.66, -0.58), 1.0, Vector3(0.34, 0.11, 0.19))
	Craft.solid(solid, at + Vector3(-0.35 if west else 0.35, 0.4, 0), Vector3(1.1, 0.8, 1.8))


# --- Guarita e arsenal --------------------------------------------------------------------

static func _table(stone: Node3D, solid: Node3D, at: Vector3) -> void:
	var n := Craft.node(stone, at, 0.12)
	var wood := Kit.mat(WOOD, 0.25)
	Craft.block(n, wood, Vector3(1.9, 0.12, 1.05), Vector3(0, 0.82, 0), Vector3.ZERO, 0.03)
	for x: float in [-0.78, 0.78]:
		for z: float in [-0.38, 0.38]:
			Craft.block(n, wood, Vector3(0.13, 0.8, 0.13), Vector3(x, 0.4, z), Vector3.ZERO, 0.02)
	# O mapa da ronda, a caneca e a última vela, tudo do jeito que ficou.
	Craft.block(n, Craft.mat("cloth", "#d8c9a0"), Vector3(0.85, 0.015, 0.58), Vector3(-0.2, 0.89, 0.04), Vector3(0, 9, 0), 0.004)
	Craft.block(n, Craft.mat("cloth", "#8c3038"), Vector3(0.30, 0.018, 0.03), Vector3(-0.25, 0.90, 0.02), Vector3(0, 40, 0), 0.004)
	Craft.lathe(n, Kit.mat("#6b788e", 0.0), [Vector2(0.09, 0.0), Vector2(0.10, 0.22), Vector2(0.08, 0.22), Vector2(0.07, 0.04), Vector2(0.0, 0.04)], Vector3(0.52, 0.88, -0.18), 10)
	Craft.lathe(n, Craft.mat("", "#e9e0c4"), [Vector2(0.05, 0.0), Vector2(0.045, 0.16), Vector2(0.0, 0.17)], Vector3(0.62, 0.88, 0.22), 8)
	Craft.lathe(n, Craft.mat("glow", "#ffb055", 2.4), [Vector2(0.004, 0.0), Vector2(0.03, 0.05), Vector2(0.0, 0.14)], Vector3(0.62, 1.05, 0.22), 6)
	Craft.block(n, wood, Vector3(0.5, 0.09, 0.5), Vector3(0.1, 0.46, 0.95), Vector3(0, 20, 0), 0.02)
	for a in 4:
		var q := a * PI * 0.5 + 0.7
		Craft.tube(n, wood, [Vector3(0.1 + cos(q) * 0.17, 0.44, 0.95 + sin(q) * 0.17), Vector3(0.1 + cos(q) * 0.23, 0.0, 0.95 + sin(q) * 0.23)], 0.035, 5)
	Craft.solid(solid, at + Vector3(0, 0.5, 0), Vector3(1.9, 1.0, 1.1))


## Armeiro encostado a oeste: lanças, espadas e um escudo.
static func _rack(stone: Node3D, solid: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var n := Craft.node(stone, at + Vector3(-0.62, 0, 0), PI * 0.5)
	var wood := Kit.mat(WOOD, 0.35)
	var steel := Kit.mat("#9fb0c6", 0.05)
	for x: float in [-0.85, 0.85]:
		Craft.block(n, wood, Vector3(0.14, 1.7, 0.16), Vector3(x, 0.85, 0), Vector3.ZERO, 0.02)
	for y: float in [0.45, 1.45]:
		Craft.block(n, wood, Vector3(1.85, 0.12, 0.2), Vector3(0, y, 0.02), Vector3.ZERO, 0.02)
	for i in 4:
		var x := -0.6 + i * 0.4
		var lean := rng.randf_range(-0.05, 0.05)
		if i % 2 == 0:
			Craft.tube(n, wood, [Vector3(x, 0.05, 0.22), Vector3(x + lean, 2.25, 0.14)], 0.032, 6)
			Craft.lathe(n, steel, [Vector2(0.035, 0.0), Vector2(0.085, 0.12), Vector2(0.0, 0.42)], Vector3(x + lean, 2.22, 0.14), 4)
		else:
			Craft.block(n, steel, Vector3(0.12, 1.05, 0.035), Vector3(x, 0.72, 0.2), Vector3(-4, 0, 0), 0.012)
			Craft.block(n, Kit.mat("#8a6a3c", 0.0), Vector3(0.36, 0.07, 0.08), Vector3(x, 1.28, 0.17), Vector3.ZERO, 0.02)
			Craft.tube(n, Kit.mat("#4a2c30", 0.0), [Vector3(x, 1.3, 0.17), Vector3(x, 1.56, 0.16)], 0.03, 6)
	Craft.solid(solid, at + Vector3(-0.6, 0.9, 0), Vector3(0.5, 1.8, 1.9))


## Soldado que não levantou: ossos sobre a capa, com elmo, escudo e espada ao lado.
static func _fallen(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var n := Craft.node(stone, at, rng.randf() * TAU)
	var bone := Kit.mat("#c9bd9f", 0.0)
	var iron := Kit.mat("#7f8da4", 0.15)
	Craft.cloth(n, Craft.mat("cloth", RAG), [
		[Vector3(-0.75, 0.03, -0.42), Vector3(-0.72, 0.05, 0.05), Vector3(-0.8, 0.03, 0.46)],
		[Vector3(0.0, 0.04, -0.5), Vector3(0.0, 0.07, 0.0), Vector3(0.05, 0.04, 0.52)],
		[Vector3(0.62, 0.03, -0.36), Vector3(0.55, 0.05, 0.04), Vector3(0.66, 0.03, 0.3)]])
	Craft.tube(n, bone, [Vector3(-0.35, 0.13, 0), Vector3(0.05, 0.17, 0.02), Vector3(0.42, 0.14, 0)], 0.04, 5)
	for i in 4:
		var x := 0.02 + i * 0.12
		var r := 0.24 - absf(i - 1.5) * 0.03
		for s: float in [-1.0, 1.0]:
			Craft.tube(n, bone, [Vector3(x, 0.17, 0), Vector3(x + 0.02, 0.30, s * r * 0.7), Vector3(x + 0.03, 0.15, s * r)], [0.03, 0.028, 0.018], 5)
	for limb: Array in [[Vector3(-0.38, 0.10, 0.10), Vector3(-0.78, 0.13, 0.18), Vector3(-1.12, 0.06, 0.08)], [Vector3(-0.38, 0.10, -0.10), Vector3(-0.74, 0.10, -0.30), Vector3(-1.06, 0.06, -0.40)],
			[Vector3(0.42, 0.12, 0.22), Vector3(0.30, 0.08, 0.56), Vector3(0.02, 0.06, 0.72)], [Vector3(0.42, 0.12, -0.22), Vector3(0.62, 0.08, -0.52), Vector3(0.40, 0.06, -0.80)]]:
		Craft.tube(n, bone, limb, [0.045, 0.04, 0.032], 5)
		for p: Vector3 in limb:
			Craft.ball(n, bone, p, 0.055)
	Craft.ball(n, bone, Vector3(0.70, 0.16, 0.05), 0.16, Vector3(1.1, 0.95, 0.9))
	for s: float in [-1.0, 1.0]:
		Craft.ball(n, Craft.mat("", "#17131a"), Vector3(0.79, 0.24, 0.05 + s * 0.06), 0.045)
	Craft.lathe(n, iron, [Vector2(0.24, 0.0), Vector2(0.25, 0.05), Vector2(0.20, 0.17), Vector2(0.10, 0.25), Vector2(0.0, 0.28)], Vector3(1.08, 0.02, -0.28), 10)
	Craft.lathe(n, Kit.mat("#8c3441", 0.1), [Vector2(0.40, 0.02), Vector2(0.38, 0.08), Vector2(0.12, 0.13), Vector2(0.0, 0.17)], Vector3(-0.1, 0.03, 0.98), 14)
	Craft.tube(n, iron, Craft.circle_points(Vector3(-0.1, 0.08, 0.98), 0.40, 0.0, TAU, 14), 0.035, 5)
	Craft.block(n, Kit.mat("#b9c8dc", 0.0), Vector3(0.95, 0.03, 0.10), Vector3(0.35, 0.05, -0.98), Vector3(0, 14, 0), 0.01)
	Craft.block(n, Kit.mat("#a87c40", 0.0), Vector3(0.06, 0.06, 0.32), Vector3(-0.13, 0.05, -0.86), Vector3(0, 14, 0), 0.01)


## Espadas da guarda fincadas no chão, com um elmo pendurado numa delas.
static func _planted(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var steel := Kit.mat("#a9bad0", 0.0)
	for i in 3:
		var n := Craft.node(stone, at + Vector3(-0.55 + i * 0.55, 0, rng.randf_range(-0.45, 0.45)), rng.randf_range(-0.6, 0.6))
		n.rotation_degrees.z = rng.randf_range(-12, 12)
		Craft.block(n, steel, Vector3(0.13, 0.95, 0.035), Vector3(0, 0.42, 0), Vector3.ZERO, 0.012)
		Craft.block(n, Kit.mat("#a87c40", 0.0), Vector3(0.42, 0.07, 0.08), Vector3(0, 0.92, 0), Vector3.ZERO, 0.02)
		Craft.tube(n, Kit.mat("#4a2c30", 0.0), [Vector3(0, 0.94, 0), Vector3(0, 1.2, 0)], 0.032, 6)
		Craft.ball(n, Kit.mat("#a87c40", 0.0), Vector3(0, 1.23, 0), 0.055)
		if i == 1:
			Craft.lathe(n, Kit.mat("#7f8da4", 0.5), [Vector2(0.21, 0.0), Vector2(0.22, 0.05), Vector2(0.18, 0.16), Vector2(0.09, 0.23), Vector2(0.0, 0.26)], Vector3(0, 1.14, 0), 10)


# --- Fogo -----------------------------------------------------------------------------------

## Bacia de ferro batido em três pés, cheia de lenha e carvão em brasa.
static func _brazier(root: Node3D, stone: Node3D, at: Vector3, cave: Dictionary, rng: RandomNumberGenerator, kit: Dictionary) -> void:
	var iron := Kit.mat("#41424f", 0.10)
	var brass := Kit.mat("#b0803e", 0.0)
	var base: Material = kit["base"] if kit.has("base") else _stone(rng, 0.5)
	Craft.lathe(stone, base, [Vector2(1.0, 0.0), Vector2(0.96, 0.14), Vector2(0.80, 0.20), Vector2(0.0, 0.20)], at, 8)
	Craft.lathe(stone, iron, [Vector2(0.0, 0.66), Vector2(0.22, 0.67), Vector2(0.52, 0.82), Vector2(0.72, 1.06), Vector2(0.80, 1.20), Vector2(0.74, 1.21), Vector2(0.60, 1.04), Vector2(0.0, 0.98)], at, 16)
	Craft.tube(stone, brass, Craft.circle_points(at + Vector3(0, 1.20, 0), 0.78, 0.0, TAU, 20), 0.048, 6)
	Craft.tube(stone, iron, Craft.circle_points(at + Vector3(0, 0.42, 0), 0.40, 0.0, TAU, 14), 0.032, 5)
	var spin := rng.randf() * TAU
	for i in 3:
		var a := spin + TAU * i / 3.0
		var way := Vector3(cos(a), 0, sin(a))
		Craft.tube(stone, iron, [at + way * 0.64 + Vector3(0, 1.02, 0), at + way * 0.50 + Vector3(0, 0.66, 0), at + way * 0.40 + Vector3(0, 0.42, 0), at + way * 0.60 + Vector3(0, 0.24, 0), at + way * 0.76 + Vector3(0, 0.22, 0)], [0.05, 0.06, 0.05, 0.05, 0.07], 6)
	for i in 6:                     # garras na borda, abertas para fora
		var a := spin + TAU * (i + 0.5) / 6.0
		var way := Vector3(cos(a), 0, sin(a))
		Craft.tube(stone, iron, [at + way * 0.76 + Vector3(0, 1.16, 0), at + way * 0.94 + Vector3(0, 1.32, 0), at + way * 0.93 + Vector3(0, 1.56, 0)], [0.055, 0.042, 0.004], 5)
	Craft.lathe(stone, Craft.mat("glow", "#ff5a14", 1.5), [Vector2(0.62, 1.07), Vector2(0.40, 1.15), Vector2(0.0, 1.20)], at, 12)
	for i in 16:
		var a := rng.randf() * TAU
		var far := sqrt(rng.randf()) * 0.52
		var hot := i % 3 == 0
		CaveScene.rock(stone, Craft.mat("glow", "#ff8a2a", 2.0) if hot else Craft.mat("", "#1d1518"), at + Vector3(cos(a) * far, 1.10 + (0.52 - far) * 0.16, sin(a) * far), rng.randf_range(0.07, 0.13), rng.randf_range(0.08, 0.15), rng)
	for i in 4:
		var a := spin + i * 0.85
		var way := Vector3(cos(a), 0, sin(a))
		Craft.tube(stone, Craft.mat("", "#2a1a16"), [at + way * 0.58 + Vector3(0, 1.17, 0), at - way * 0.34 + Vector3(0, 1.42 + i * 0.03, 0)], [0.075, 0.055], 6)
	kit["fires"].append([at + Vector3(0, 1.12, 0), 1.0])
	CaveScene._light(root, at + Vector3(0, 2.3, 0), Color(cave["flame"]), 3.6, 11.0)
	kit["lights"].append(root.get_child(root.get_child_count() - 1))


## Todas as chamas num desenho só, fagulhas num emissor só e luz que respira.
static func _fire(root: Node3D, fires: Array, lights: Array) -> void:
	if fires.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = fires.size() * 3
	var box := AABB(fires[0][0], Vector3.ZERO)
	var mouths := PackedVector3Array()
	for i in fires.size():
		var at: Vector3 = fires[i][0]
		var size: float = fires[i][1]
		box = box.expand(at)
		var layers := [Color(rng.randf(), 4.4, 4.4, 1.0), Color(rng.randf(), 2.0, 2.35, 0.0), Color(rng.randf(), 1.45, 1.35, 0.0)]
		for k in 3:
			var c: Color = layers[k]
			many.set_instance_transform(i * 3 + k, Transform3D(Basis.IDENTITY, at + Vector3(0, [0.7, 0.0, 0.02][k], [0.0, 0.0, 0.16][k]) * size))
			many.set_instance_custom_data(i * 3 + k, Color(c.r, c.g * size, c.b * size, c.a))
		if size > 0.9:
			mouths.append(at + Vector3(0, 0.3, 0))
	var bed := MultiMeshInstance3D.new()
	bed.name = "Fire"
	bed.multimesh = many
	var mat := ShaderMaterial.new()
	mat.shader = FireShader
	mat.render_priority = 1
	bed.material_override = mat
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bed.custom_aabb = box.grow(4.0)
	root.add_child(bed)
	if not mouths.is_empty():
		var p := CPUParticles3D.new()
		p.name = "Sparks"
		p.amount = mouths.size() * 12
		p.lifetime = 2.2
		p.preprocess = 2.2
		p.randomness = 0.6
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		p.emission_points = mouths
		p.direction = Vector3.UP
		p.spread = 24.0
		p.gravity = Vector3(0.25, 0.5, 0.1)
		p.initial_velocity_min = 0.7
		p.initial_velocity_max = 1.7
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.2
		var fade := Curve.new()
		fade.add_point(Vector2(0, 1))
		fade.add_point(Vector2(0.6, 0.8))
		fade.add_point(Vector2(1, 0))
		p.scale_amount_curve = fade
		var quad := QuadMesh.new()
		quad.size = Vector2(0.085, 0.085)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		glow.albedo_color = Color(1.8, 0.75, 0.15)
		var dot := GradientTexture2D.new()
		dot.width = 16
		dot.height = 16
		dot.fill = GradientTexture2D.FILL_RADIAL
		dot.fill_from = Vector2(0.5, 0.5)
		dot.fill_to = Vector2(1.0, 0.5)
		dot.gradient = Gradient.new()
		dot.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		dot.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.albedo_texture = dot
		quad.material = glow
		p.mesh = quad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(p)
	var breath := Breath.new()
	breath.name = "Breath"
	breath.lights = lights
	root.add_child(breath)


## A luz do fogo treme de leve; cada braseiro no seu tempo.
class Breath extends Node:
	var lights: Array = []
	var _base := PackedFloat32Array()

	func _ready() -> void:
		for light: OmniLight3D in lights:
			_base.append(light.light_energy)

	func _process(_delta: float) -> void:
		var here := get_viewport().get_camera_3d()
		if here == null:
			return
		var t := Time.get_ticks_msec() * 0.001
		for i in lights.size():
			var light: OmniLight3D = lights[i]
			if light.global_position.distance_squared_to(here.global_position) < 6400.0:
				light.light_energy = _base[i] * (0.92 + 0.07 * sin(t * 9.0 + i * 2.1) + 0.06 * sin(t * 15.7 + i * 4.3) * sin(t * 2.3 + i))


# --- Ossos e sangue ----------------------------------------------------------------------------

static func _stain(kit: Dictionary, at: Vector3, kind: int, size: float, force: float, rng: RandomNumberGenerator, yaw := INF, long := 1.0) -> void:
	var turn := Basis(Vector3.UP, rng.randf() * TAU if yaw == INF else yaw)
	var lift: float = 0.030 + 0.0015 * float(kit["stains"].size() % 9)
	kit["stains"].append([Transform3D(turn.scaled_local(Vector3(size * long, 1, size)), Vector3(at.x, lift, at.z)), Color(rng.randf(), float(kind), long, force)])


static func _lay_stains(root: Node3D, stains: Array) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	many.mesh = plane
	many.instance_count = stains.size()
	for i in stains.size():
		many.set_instance_transform(i, stains[i][0])
		many.set_instance_custom_data(i, stains[i][1])
	var node := MultiMeshInstance3D.new()
	node.name = "Stains"
	node.multimesh = many
	var mat := ShaderMaterial.new()
	mat.shader = StainShader
	mat.render_priority = -2      # os avisos de golpe ficam sempre por cima
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


static func _skull(kit: Dictionary, at: Vector3, size: float, rng: RandomNumberGenerator, tilt := 0.35) -> void:
	# A maioria encara a câmera (sudeste): de costas é só uma bola.
	var turn := Basis.from_euler(Vector3(rng.randf_range(-tilt, tilt), PI * 0.25 + rng.randf_range(-1.1, 1.1), rng.randf_range(-tilt, tilt)))
	kit["skulls"].append(Transform3D(turn.scaled_local(Vector3.ONE * size), at))


static func _bone(kit: Dictionary, at: Vector3, rng: RandomNumberGenerator, tilt := 0.0) -> void:
	var turn := Basis.from_euler(Vector3(0, rng.randf() * TAU, rng.randf_range(-tilt, tilt)))
	kit["bones"].append(Transform3D(turn.scaled_local(Vector3.ONE * rng.randf_range(0.9, 1.3)), at))


static func _heap(at: Vector3, rng: RandomNumberGenerator, kit: Dictionary) -> void:
	for i in 14:
		var a := rng.randf() * TAU
		_bone(kit, at + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.3, 0.95) + Vector3(0, rng.randf_range(0.0, 0.16), 0), rng, 0.4)
	for layer: Array in [[9, 0.56, 0.0], [5, 0.29, 0.20], [2, 0.12, 0.40]]:
		for i in int(layer[0]):
			var a := TAU * (i + rng.randf_range(-0.2, 0.2)) / float(layer[0]) + float(layer[2])
			_skull(kit, at + Vector3(cos(a) * float(layer[1]), float(layer[2]), sin(a) * float(layer[1])), rng.randf_range(0.86, 1.06), rng)
	_stain(kit, at + Vector3(0.3, 0, 0.4), 0, 3.0, 1.0, rng)


static func _lay_bones(root: Node3D, kit: Dictionary) -> void:
	var scene := (load(BONES) as PackedScene).instantiate()
	for pair: Array in [["skull", kit["skulls"]], ["bone", kit["bones"]]]:
		var source := scene.find_child(pair[0], true, false) as MeshInstance3D
		var spots: Array = pair[1]
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = source.mesh
		many.instance_count = spots.size()
		for i in spots.size():
			many.set_instance_transform(i, spots[i])
		var node := MultiMeshInstance3D.new()
		node.name = "Loose_%s" % pair[0]
		node.multimesh = many
		node.material_override = Kit.mat("#ffffff", 0.12)
		root.add_child(node)
	scene.free()


## Entulho, lajes soltas, geada nos cantos, crânios perdidos e os rastros que contam a história.
static func _dress_floor(stone: Node3D, id: String, rng: RandomNumberGenerator, kit: Dictionary) -> void:
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			if Maps.tile(id, col, row) != "." or CaveScene._near_trial(id, col, row):
				continue
			var at := Maps.to_world(id, col, row)
			var wall := Vector3.ZERO
			for way: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				if Maps.tile(id, col + way.x, row + way.y) == "#":
					wall += Vector3(way.x, 0, way.y)
			if wall != Vector3.ZERO:
				if rng.randf() < 0.55:
					_stain(kit, at + wall * 0.7, 3, rng.randf_range(2.4, 3.6), 1.0, rng)
				if rng.randf() < 0.42:
					for i in rng.randi_range(2, 5):
						CaveScene.rock(stone, _stone(rng, 0.5), at + wall * rng.randf_range(0.45, 0.8) + Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7)) * 0.6, rng.randf_range(0.09, 0.28), rng.randf_range(0.08, 0.26), rng)
				if rng.randf() < 0.20:
					_skull(kit, at + wall * 0.6, rng.randf_range(0.85, 1.0), rng, 0.5)
					_bone(kit, at + wall * 0.35, rng)
			elif rng.randf() < 0.10 and not (row < 11 and col in [10, 11, 12, 13]):      # laje que levantou com o gelo
				Craft.block(stone, Kit.mat("#333a49", 0.0), Vector3(rng.randf_range(0.7, 1.1), 0.09, rng.randf_range(0.6, 0.9)), at + Vector3(rng.randf_range(-0.5, 0.5), 0.02, rng.randf_range(-0.5, 0.5)), Vector3(rng.randf_range(-3, 3), rng.randf() * 90, rng.randf_range(-3, 3)), 0.03)
			elif rng.randf() < 0.05:
				_stain(kit, at, 0, rng.randf_range(1.2, 2.0), 0.9, rng)
	# coluna, linha, de -> para: das celas para o corredor, do corredor para o salão.
	for t: Array in [[7.5, 21.0, 11.0, 19.5], [15.5, 22.0, 12.0, 24.5], [11.0, 27.0, 12.0, 23.0], [11.5, 17.6, 12.0, 14.0], [13.0, 12.5, 12.2, 8.5], [8.0, 31.0, 11.0, 29.0], [7.0, 7.5, 9.6, 5.6]]:
		var from := _spot(id, t[0], t[1])
		var to := _spot(id, t[2], t[3])
		var way := to - from
		_stain(kit, (from + to) * 0.5, 1, 1.35, 0.95, rng, atan2(-way.z, way.x), way.length() / 1.35)
		_stain(kit, from, 0, rng.randf_range(1.8, 2.4), 1.0, rng)


static func _spot(id: String, col: float, row: float) -> Vector3:
	return Maps.to_world(id, 0, 0) + Vector3(col, 0, row) * CELL


## Guarda de pedra no pedestal: o próprio Soldado Congelado, parado e esculpido.
static func _statue(root: Node3D, stone: Node3D, solid: Node3D, at: Vector3) -> void:
	Craft.block(stone, Kit.mat(STONES[1], 0.4), Vector3(1.7, 0.34, 1.7), at + Vector3(0, 0.17, 0), Vector3.ZERO, 0.06)
	Craft.block(stone, Kit.mat(TRIM, 0.4), Vector3(1.3, 0.42, 1.3), at + Vector3(0, 0.55, 0), Vector3.ZERO, 0.06)
	Craft.block(stone, Kit.mat("#b0803e", 0.0), Vector3(0.7, 0.18, 0.05), at + Vector3(0, 0.55, 0.66), Vector3.ZERO, 0.01)
	var knight := (load("res://assets/enemies/models/frost_guard.glb") as PackedScene).instantiate() as Node3D
	knight.name = "Statue"
	knight.set_meta("live", true)
	root.add_child(knight)
	knight.position = at + Vector3(0, 0.76, 0)
	knight.scale = Vector3.ONE * 1.45
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color("#8b95a8")
	rock.roughness = 0.95
	for mi: MeshInstance3D in knight.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = rock
		mi.visible = not str(mi.name).begins_with("glow")
	var anim := knight.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	if anim.has_animation("idle"):
		anim.play("idle")
		anim.seek(0.0, true)
		anim.pause()
	Craft.solid(solid, at + Vector3(0, 1.4, 0), Vector3(1.7, 2.8, 1.7))


## Gaiola pendurada num poste, com o que sobrou de quem ficou nela.
static func _gibbet(stone: Node3D, solid: Node3D, at: Vector3, rng: RandomNumberGenerator, kit: Dictionary) -> void:
	var wood := Kit.mat(WOOD, 0.4)
	var iron := Kit.mat(IRON, 0.2)
	Craft.block(stone, wood, Vector3(0.24, 3.4, 0.24), at + Vector3(-0.6, 1.7, -0.5), Vector3(0, 6, 0), 0.03)
	Craft.block(stone, wood, Vector3(1.7, 0.20, 0.20), at + Vector3(0.05, 3.25, -0.5), Vector3.ZERO, 0.03)
	Craft.tube(stone, wood, [at + Vector3(-0.55, 2.5, -0.5), at + Vector3(0.0, 3.2, -0.5)], 0.07, 5)
	var c := at + Vector3(0.6, 0, -0.5)
	for i in 5:
		Craft.tube(stone, iron, Craft.circle_points(Vector3.ZERO, 0.06, 0.0, TAU, 7), 0.018, 4, c + Vector3(0, 3.1 - i * 0.11, 0))
	for y: float in [0.95, 1.65, 2.35]:
		Craft.tube(stone, iron, Craft.circle_points(c + Vector3(0, y, 0), 0.46, 0.0, TAU, 14), 0.035, 5)
	for i in 8:
		var a := TAU * i / 8.0
		var way := Vector3(cos(a), 0, sin(a)) * 0.46
		Craft.tube(stone, iron, [c + Vector3(0, 0.82, 0), c + way + Vector3(0, 0.95, 0), c + way + Vector3(0, 2.35, 0), c + Vector3(0, 2.62, 0)], 0.026, 5)
	Craft.lathe(stone, iron, [Vector2(0.44, 0.94), Vector2(0.0, 0.90)], c, 12)
	for i in 6:
		_bone(kit, c + Vector3(rng.randf_range(-0.14, 0.14), 0.96 + i * 0.03, rng.randf_range(-0.14, 0.14)), rng, 0.5)
	_skull(kit, c + Vector3(0.05, 1.10, 0.08), 1.0, rng, 0.2)
	_stain(kit, c, 0, 2.2, 1.0, rng)
	Craft.solid(solid, at + Vector3(0, 1.3, -0.5), Vector3(1.9, 2.6, 1.0))


# --- Salão do Comandante -------------------------------------------------------------------

static func _pillar(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	Craft.block(stone, _stone(rng, 0.6), Vector3(1.5, 0.42, 1.5), at + Vector3(0, 0.21, 0), Vector3.ZERO, 0.08)
	for i in 3:
		Craft.block(stone, _stone(rng, 0.3), Vector3(1.06, 0.80, 1.06), at + Vector3(0, 0.82 + i * 0.82, 0), Vector3(0, rng.randf_range(-3, 3), 0), 0.07)
	Craft.block(stone, Kit.mat(IRON, 0.3), Vector3(1.14, 0.16, 1.14), at + Vector3(0, 1.62, 0), Vector3.ZERO, 0.03)
	Craft.block(stone, Kit.mat(TRIM, 0.95), Vector3(1.42, 0.30, 1.42), at + Vector3(0, 3.02, 0), Vector3(0, 0, rng.randf_range(-3, 3)), 0.07)


## Passadeira rasgada, do portão até o baú.
static func _carpet(stone: Node3D, id: String, rng: RandomNumberGenerator) -> void:
	var chest := Maps.spot(id, "C")
	var x := (Maps.CAVES[id]["origin"] as Vector3).x
	var z := chest.z + 2.4
	var last := Maps.to_world(id, 11, 10).z + 0.8
	while z < last:
		var long := rng.randf_range(1.3, 2.4)
		if rng.randf() < 0.86:
			var wide := rng.randf_range(2.3, 2.7)
			var lift := rng.randf_range(0.0, 0.004)
			Craft.block(stone, Craft.mat("cloth", RAG), Vector3(wide, 0.03, long), Vector3(x, 0.022 + lift, z + long * 0.5), Vector3(0, rng.randf_range(-1.5, 1.5), 0), 0.01)
			for s: float in [-1.0, 1.0]:
				Craft.block(stone, Craft.mat("cloth", "#a87c40"), Vector3(0.12, 0.034, long * 0.97), Vector3(x + s * (wide * 0.5 - 0.16), 0.024 + lift, z + long * 0.5), Vector3.ZERO, 0.005)
		z += long + 0.03


## Lanças de gelo que atravessaram o forte: nascem na parede, longe do caminho.
static func _spears(root: Node3D, id: String, rng: RandomNumberGenerator) -> void:
	var st := Kit.start()
	for spot: Array in [[3, 3, 5.2, 2.6, 0.4], [3, 8, 4.0, 2.2, -0.6], [20, 1, 5.4, -1.8, 1.6], [7, 1, 3.6, 0.6, 1.4], [3, 13, 3.8, 1.8, 0.9], [2, 21, 3.4, 1.5, 0.8],
			[21, 20, 3.6, -1.5, 1.0], [4, 29, 4.2, 2.0, 1.2], [18, 28, 3.8, -0.8, 1.8], [7, 36, 3.2, 1.4, 0.3]]:
		var at := Maps.to_world(id, spot[0], spot[1])
		var tall: float = spot[2]
		var way := Vector3(spot[3], 0, spot[4])
		Kit.shard(st, at + way * 0.22, tall * 0.13, tall, way, rng, false)
		for i in 4:
			var h := tall * rng.randf_range(0.28, 0.55)
			Kit.shard(st, at + way * 0.3 + Vector3(rng.randf_range(-0.8, 0.8), -0.05, rng.randf_range(-0.4, 0.8)), h * 0.17, h, way * rng.randf_range(0.3, 0.7), rng, false)
		CaveScene._light(root, at + way * 0.7 + Vector3(0, 1.8, 0), Color(Maps.CAVES[id]["glow"]), 1.9, 8.0)
	IceCave._put(root, Kit.done(st), Kit.mat("#ffffff", 0.2, 1.0, 0.32), Vector3.ZERO).name = "Spears"


# --- Boca na superfície ----------------------------------------------------------------------

## Porão do forte: guarita baixa de pedra com a grade de ferro meio erguida.
static func build_mouth(parent: Node3D, id: String) -> Node3D:
	var cave: Dictionary = Maps.CAVES[id]
	var root := Node3D.new()
	root.name = "Mouth_%s" % id
	parent.add_child(root)
	root.position = Maps.mouth_base(id)
	root.rotation.y = deg_to_rad(float(cave["mouth_yaw"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) + 7
	var stone := Node3D.new()
	stone.name = "Stone"
	root.add_child(stone)
	# Ombreiras e fundo em fiadas; o teto cede para o lado do gelo.
	for s: float in [-1.0, 1.0]:
		for k in 5:
			Craft.block(stone, _stone(rng, 0.7), Vector3(1.25, 0.70, 1.25), Vector3(s * 2.05, 0.30 + k * 0.70, 0), Vector3(0, rng.randf_range(-3, 3), 0), 0.07)
			if k < 4:
				Craft.block(stone, _stone(rng, 0.7), Vector3(1.05, 0.70, 2.4), Vector3(s * 2.15, 0.30 + k * 0.70, -1.75), Vector3(0, rng.randf_range(-2, 2), 0), 0.07)
	for k in 4:
		for i in 3:
			Craft.block(stone, _stone(rng, 0.7), Vector3(1.72, 0.70, 0.95), Vector3((i - 1) * 1.72 + (0.3 if k % 2 == 0 else -0.3), 0.30 + k * 0.70, -3.1), Vector3(0, rng.randf_range(-2, 2), 0), 0.07)
	Craft.block(stone, Kit.mat(TRIM, 1.0), Vector3(5.6, 0.62, 1.45), Vector3(0, 3.70, 0), Vector3(0, 0, -1.2), 0.08)
	Craft.block(stone, Kit.mat(STONES[1], 1.0), Vector3(5.2, 0.34, 3.4), Vector3(0, 3.10, -1.9), Vector3(4, 0, 0), 0.07)
	for i in 4:                     # ameias
		if i != 2:
			Craft.block(stone, _stone(rng, 1.0), Vector3(0.82, 0.72, 0.95), Vector3(-2.1 + i * 1.4, 4.36, 0), Vector3(0, rng.randf_range(-4, 4), rng.randf_range(-3, 3)), 0.07)
	Ice.fringe(stone, Vector3(-1.5, 3.42, 0.74), Vector3(1.5, 3.42, 0.74), 0.7, rng, 0.24)
	var hole := MeshInstance3D.new()
	hole.name = "Hole"
	var quad := QuadMesh.new()
	quad.size = Vector2(3.0, 3.5)
	hole.mesh = quad
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color("#070b14")
	hole.material_override = black
	hole.position = Vector3(0, 1.75, -0.95)
	root.add_child(hole)
	for i in 4:
		Craft.block(stone, Kit.mat(["#626a79", "#454d5d", "#2c3342", "#171c28"][i], 0.4 - i * 0.1), Vector3(2.85, 0.16, 0.46), Vector3(0, 0.1 - i * 0.012, 1.0 - i * 0.46), Vector3.ZERO, 0.03)
	# Grade levadiça presa no meio do caminho.
	var iron := Kit.mat(IRON, 0.4)
	for i in 6:
		var x := -1.2 + i * 0.48
		Craft.tube(stone, iron, [Vector3(x, 3.4, 0.12), Vector3(x, 2.42, 0.12), Vector3(x, 2.18, 0.12)], [0.055, 0.055, 0.004], 5)
	for y: float in [2.65, 3.15]:
		Craft.block(stone, iron, Vector3(2.8, 0.11, 0.12), Vector3(0, y, 0.12), Vector3.ZERO, 0.02)
	for s: float in [-1.0, 1.0]:
		_ragged(stone, Vector3(s * 2.05, 3.25, 0.70), rng)
	var gems := Kit.start()
	for g: Array in [[-2.7, -1.4, 4.9, -0.9], [-3.1, -0.1, 2.6, -0.9], [2.4, -2.9, 5.6, 0.7], [3.2, -1.2, 2.9, 0.9], [-1.1, -3.5, 3.9, -0.3]]:
		Kit.shard(gems, Vector3(g[0], -0.2, g[1]), float(g[2]) * 0.14, g[2], Vector3(g[3], 0, 0.2), rng)
	IceCave._put(root, Kit.done(gems), Kit.mat("#ffffff", 0.4, 1.0, 0.2), Vector3.ZERO)
	var kit := {"fires": [], "lights": []}
	for s: float in [-1.0, 1.0]:
		var at := Vector3(s * 2.5, 0, 1.9)
		_brazier(root, stone, at, cave, rng, kit)
	_fire(root, kit["fires"], kit["lights"])
	Craft.bake(stone)
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_mask = 0
	root.add_child(body)
	for part: Array in [[Vector3(-2.3, 1.5, -1.2), Vector3(1.9, 3.0, 3.8)], [Vector3(2.3, 1.5, -1.2), Vector3(1.9, 3.0, 3.8)], [Vector3(0, 1.5, -2.6), Vector3(6.2, 3.0, 2.2)],
			[Vector3(-2.5, 0.8, 1.9), Vector3(1.1, 1.6, 1.1)], [Vector3(2.5, 0.8, 1.9), Vector3(1.1, 1.6, 1.1)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[1]
		shape.shape = box
		shape.position = part[0]
		body.add_child(shape)
	var label := Label3D.new()
	label.text = "%s · nível %d" % [cave["name"], int(cave["level"])]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.font_size = 46
	label.outline_size = 12
	label.modulate = Color("#d9f2ff")
	label.position = Vector3(0, 5.6, 0)
	root.add_child(label)
	return root


static func _ragged(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	for k in 3:
		var x := -0.36 + k * 0.24
		var drop := rng.randf_range(1.1, 1.8)
		Craft.cloth(stone, Craft.mat("cloth", RAG if k != 1 else "#571a28"), [
			[at + Vector3(x, 0, 0), at + Vector3(x + 0.25, 0, 0)],
			[at + Vector3(x, -drop * 0.5, 0.07), at + Vector3(x + 0.25, -drop * 0.5, 0.05)],
			[at + Vector3(x + 0.06, -drop, 0.02), at + Vector3(x + 0.18, -drop * 0.92, 0.03)]])
