extends RefCounted
## Masmorra de gelo (Altar do Inverno): gruta nevada, pátio dos portões congelados, ponte
## talhada sobre o abismo e o salão redondo do altar. Usa o mapa de CaveMaps e as regras de
## CaveScene (colisão, luz, escada); aqui fica só o que é próprio do gelo.
##
## A câmera olha do sudeste: parede ao norte e a oeste é alta, a da frente é baixa.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Maps = preload("res://scripts/world/cave_maps.gd")
const CaveScene = preload("res://scripts/world/cave_scene.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Kit = preload("res://scripts/world/snow_kit.gd")
const Ice = preload("res://scripts/world/snow_ice.gd")
const PH := "res://assets/third_party/poly-haven/"
const CELL := Maps.CELL

const ABYSS := -11.0
## Salão do altar: meio (coluna, linha), raios da elipse do piso (m).
const HALL := Vector2(11.5, 6.5)
const HALL_R := Vector2(16.6, 12.6)
const PAVED_TO := 28          # daqui para o norte o piso é talhado
const STONES := ["#5f658c", "#53597f", "#6c7299", "#494e72"]
const TRIM := "#8a93b8"
const DEEP := "#2a2d4c"


static func _stone(rng: RandomNumberGenerator, snow := 0.75) -> ShaderMaterial:
	return Kit.mat(STONES[rng.randi() % STONES.size()], snow)


static func _put(parent: Node3D, mesh: Mesh, material: Material, at: Vector3, yaw := 0.0, size := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * size
	parent.add_child(mi)
	return mi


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
	_floor(root, id)
	await WorldBuild.breathe()
	CaveScene._colliders(root, id)
	_cliffs(root, id, rng)
	await WorldBuild.breathe()
	_abyss(root, id)
	await WorldBuild.breathe()
	_walls(root, id, rng)
	await WorldBuild.breathe()
	_causeway(stone, id, rng)
	await WorldBuild.breathe()
	_big_arch(stone, _row_point(id, 26.0), rng, false)
	await WorldBuild.breathe()
	_big_arch(stone, _row_point(id, 15.0), rng, true)
	await WorldBuild.breathe()
	_hall(root, stone, id, rng)
	await WorldBuild.breathe()
	_frozen_gate(stone, Maps.to_world(id, 3, 30) + Vector3(-CELL * 0.5 - 0.35, 0, 0), rng)
	await WorldBuild.breathe()
	var kit := {"fires": [], "lights": []}
	var altar_done := false
	for row in Maps.rows(id):
		await WorldBuild.breathe()
		for col in Maps.cols(id):
			var at := Maps.to_world(id, col, row)
			match Maps.tile(id, col, row):
				"f":
					_brazier(root, stone, at, cave, rng, kit)
				"g": _crystals(root, at, cave, rng)
				"p": _put(root, _spire(rng), Kit.mat("#ffffff", 0.8, 0.0), at, rng.randf() * TAU)
				"o": _skeleton(stone, at, rng)
				"b": _supplies(stone, at, rng)
				"t": _stakes(stone, at, rng)
				"U": CaveScene._stairs(root, stone, at, cave)
				"C": CaveScene._hoard(stone, at, rng)
				"A":
					if not altar_done:
						altar_done = true
						_altar(root, stone, at + Vector3(CELL * 0.5, 0, 0), cave, rng)
	_fort()._fire(root, kit["fires"], kit["lights"])
	await WorldBuild.breathe()
	_motes(root, id)
	await WorldBuild.breathe()
	Craft.bake(stone)
	await WorldBuild.breathe()
	return root


static func _row_point(id: String, row: float) -> Vector3:
	return (Maps.CAVES[id]["origin"] as Vector3) + Vector3(0, 0, (row - (Maps.rows(id) - 1) * 0.5) * CELL)


static func _hall_center(id: String) -> Vector3:
	return _row_point(id, HALL.y) + Vector3((HALL.x - (Maps.cols(id) - 1) * 0.5) * CELL, 0, 0)


static func _in_hall(id: String, at: Vector3, grow := 1.0) -> bool:
	var d := at - _hall_center(id)
	return Vector2(d.x / HALL_R.x, d.z / HALL_R.y).length() < grow


## Rocha que ficaria entre a câmera e o que interessa (chão ou abismo).
static func _front(id: String, col: int, row: int) -> bool:
	for step: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-2, 0), Vector2i(0, -2), Vector2i(-2, -2), Vector2i(-2, -1), Vector2i(-1, -2)]:
		if Maps.tile(id, col + step.x, row + step.y) != "#":
			return true
	return false


## Rocha a duas células de um espaço aberto.
static func _near_open(id: String, col: int, row: int) -> bool:
	for dr in range(-2, 3):
		for dc in range(-2, 3):
			if Maps.tile(id, col + dc, row + dr) != "#":
				return true
	return false


# --- Piso, penhasco e abismo -------------------------------------------------------

## COLOR: r = neve acumulada (perto de parede), g = piso talhado.
static func _floor(root: Node3D, id: String) -> void:
	const SUB := 2
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := CELL / SUB
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			var c := Maps.to_world(id, col, row)
			var mark := Maps.tile(id, col, row)
			if mark == "~" or (mark == "#" and not CaveScene._touches(id, col, row, true) and not _in_hall(id, c, 1.12)):
				continue
			for sz in SUB:
				for sx in SUB:
					var p := c + Vector3(-CELL * 0.5 + sx * step, 0, -CELL * 0.5 + sz * step)
					for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var v := p + Vector3(k.x * step, 0, k.y * step)
						st.set_normal(Vector3.UP)
						st.set_color(Color(_wall_near(id, v), smoothstep(PAVED_TO + 1.5, PAVED_TO - 0.5, row + (sz + k.y) / float(SUB)), 0))
						st.add_vertex(v)
	var mesh := MeshInstance3D.new()
	mesh.name = "Floor"
	mesh.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cave_ice_floor.gdshader")
	mat.set_shader_parameter("snow_crust", Kit.CRUST)
	mat.set_shader_parameter("detail_tex", load(PH + "cobblestone_floor_08_diff_1k.jpg"))
	var hall := _hall_center(id)
	mat.set_shader_parameter("hall", Vector2(hall.x, hall.z))
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)


## 0 no meio do salão, 1 encostado na rocha.
static func _wall_near(id: String, v: Vector3) -> float:
	var origin: Vector3 = Maps.CAVES[id]["origin"]
	var fx := (v.x - origin.x) / CELL + (Maps.cols(id) - 1) * 0.5
	var fz := (v.z - origin.z) / CELL + (Maps.rows(id) - 1) * 0.5
	var near := 3.0
	for row in range(roundi(fz) - 2, roundi(fz) + 3):
		for col in range(roundi(fx) - 2, roundi(fx) + 3):
			if Maps.tile(id, col, row) == "#":
				near = minf(near, Vector2(maxf(absf(fx - col) - 0.5, 0.0), maxf(absf(fz - row) - 0.5, 0.0)).length())
	return 1.0 - smoothstep(0.0, 1.5, near)


## Terra firme para o penhasco: a ponte é oca por baixo.
static func _solid(id: String, col: int, row: int) -> bool:
	return not Maps.tile(id, col, row) in ["~", "="]


## Paredão de gelo que desce de toda beirada firme até o brilho do abismo.
static func _cliffs(root: Node3D, id: String, rng: RandomNumberGenerator) -> void:
	var depths := [0.0, -0.45, -1.8, -4.2, -7.0, ABYSS - 0.6]
	var pull := [-0.10, -0.22, 0.12, 0.50, 0.85, 1.25]
	var tones := [Color("#dcecfb"), Color("#7d97cf"), Color("#3b4f8f"), Color("#2a5fa8"), Color("#2b9bdc"), Color("#7feaff")]
	var noise := FastNoiseLite.new()
	noise.seed = 512
	noise.frequency = 0.45
	var st := Kit.start()
	var drip := Kit.start()
	var inward := func(cx: int, cz: int) -> Vector3:
		# Quina (cx, cz) = canto noroeste da célula (cx, cz).
		var sum := Vector3.ZERO
		for k: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
			if _solid(id, cx + k.x, cz + k.y):
				sum += Vector3(k.x + 0.5, 0, k.y + 0.5)
		return sum.normalized() if sum.length() > 0.1 else Vector3.ZERO
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			if not _solid(id, col, row):
				continue
			var c := Maps.to_world(id, col, row)
			for side: Array in [[Vector2i(1, 0), Vector2i(1, 0), Vector2i(1, 1)], [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(0, 1)], [Vector2i(0, 1), Vector2i(0, 1), Vector2i(1, 1)], [Vector2i(0, -1), Vector2i(0, 0), Vector2i(1, 0)]]:
				var way: Vector2i = side[0]
				if _solid(id, col + way.x, row + way.y):
					continue
				var out := Vector3(way.x, 0, way.y)
				var a: Vector2i = side[1]
				var b: Vector2i = side[2]
				var pa := c + Vector3(a.x - 0.5, 0, a.y - 0.5) * CELL
				var pb := c + Vector3(b.x - 0.5, 0, b.y - 0.5) * CELL
				var ia: Vector3 = inward.call(col + a.x, row + a.y)
				var ib: Vector3 = inward.call(col + b.x, row + b.y)
				var lines: Array = []
				for t: float in [0.0, 0.5, 1.0]:
					var p := pa.lerp(pb, t)
					var into := -out if t == 0.5 else (ia if t < 0.5 else ib)
					var line: Array = []
					for k in depths.size():
						var jag := noise.get_noise_3d(p.x, float(depths[k]) * 1.3, p.z) * (0.0 if k == 0 else 0.55)
						line.append(p + into * (float(pull[k]) + jag) + Vector3(0, float(depths[k]) + jag * 0.4, 0))
					lines.append(line)
				for s in 2:
					for k in depths.size() - 1:
						var dim := rng.randf_range(0.0, 0.22)
						var up: Color = (tones[k] as Color).darkened(dim)
						var low: Color = (tones[k + 1] as Color).darkened(dim)
						Kit.panel(st, lines[s][k + 1], lines[s + 1][k + 1], lines[s + 1][k], lines[s][k], low.lightened(0.12), up.lightened(0.12), low, up, 0.09, out)
				if rng.randf() < 0.75:
					for i in rng.randi_range(1, 3):
						var p: Vector3 = (lines[0][1] as Vector3).lerp(lines[2][1], rng.randf()) + out * 0.05
						Kit.icicle(drip, p, rng.randf_range(0.05, 0.12), rng.randf_range(0.5, 1.9), rng)
	_put(root, Kit.done(st), Kit.mat("#ffffff", 0.35, 0.55, 0.14), Vector3.ZERO).name = "Cliffs"
	_put(root, Kit.done(drip), Kit.mat("#ffffff", 0.0, 1.0, 0.22), Vector3.ZERO).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _abyss(root: Node3D, id: String) -> void:
	var first := Maps.rows(id)
	var last := 0
	for row in Maps.rows(id):
		if str(Maps.CAVES[id]["map"][row]).contains("~"):
			first = mini(first, row)
			last = maxi(last, row)
	var mid := _row_point(id, (first + last) * 0.5)
	var size := Vector2(Maps.cols(id) * CELL, (last - first + 3) * CELL)
	for layer: Array in [[ABYSS, 0.0], [-7.2, 1.0]]:
		var plane := PlaneMesh.new()
		plane.size = size
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/cave_abyss_mist.gdshader") if layer[1] > 0.0 else preload("res://shaders/cave_abyss.gdshader")
		var mi := _put(root, plane, mat, mid + Vector3(0, layer[0], 0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for p: Vector2 in [Vector2(-15, -9), Vector2(15, -9), Vector2(-15, 8), Vector2(15, 8), Vector2(9, 0), Vector2(-9, 0)]:
		CaveScene._light(root, mid + Vector3(p.x, -5.5, p.y), Color("#3fd0ff"), 2.6, 13.0)


# --- Paredes de rocha gelada ---------------------------------------------------------

static func _walls(root: Node3D, id: String, rng: RandomNumberGenerator) -> void:
	var meshes := {}
	var frames := {}
	for i in 4:
		var tall := Kit.start()
		Kit.prism(tall, Vector3.ZERO, 1.55, 4.4 + i * 0.5, rng, Color("#3d4568"), Color("#8390b4"), 0.42, 5 + i % 3, 0.74, Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
		Kit.prism(tall, Vector3(1.0, 0, 0.6), 0.85, 2.0 + i * 0.35, rng, Color("#3d4568"), Color("#8390b4"), 0.28, 5, 0.78)
		meshes["tall%d" % i] = Kit.done(tall)
		var low := Kit.start()
		Kit.prism(low, Vector3.ZERO, 1.35, 0.55 + i * 0.12, rng, Color("#454d70"), Color("#8a96b8"), 0.26, 5 + i % 3, 0.86)
		Kit.prism(low, Vector3(-0.9, 0, 0.7), 0.6, 0.35, rng, Color("#454d70"), Color("#8a96b8"), 0.18, 5, 0.86)
		meshes["low%d" % i] = Kit.done(low)
	for i in 3:
		meshes["ice%d" % i] = Kit.shards(3100 + i, 3.6 + i * 0.6, 5)
		meshes["gem%d" % i] = Kit.shards(3200 + i, 0.9, 4)
	var put := func(kind: String, at: Vector3, size: float) -> void:
		if not frames.has(kind):
			frames[kind] = []
		(frames[kind] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), at))
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			var c := Maps.to_world(id, col, row)
			var mark := Maps.tile(id, col, row)
			if mark == ".":
				# Cristais miúdos no pé da parede.
				if CaveScene._touches(id, col, row, false) and _wall_near(id, c) > 0.3 and rng.randf() < 0.16 and not CaveScene._near_trial(id, col, row):
					put.call("gem%d" % (rng.randi() % 3), c + Vector3(rng.randf_range(-0.6, 0.6), -0.05, rng.randf_range(-0.6, 0.6)), rng.randf_range(0.5, 1.0))
				continue
			if mark != "#":
				continue
			var low := _front(id, col, row)
			if not CaveScene._touches(id, col, row, true):
				# Segunda fileira, mais alta: fecha o fundo para não aparecer o vazio.
				if not low and _near_open(id, col, row) and not _in_hall(id, c, 1.3) and rng.randf() < 0.8:
					put.call("tall%d" % (rng.randi() % 4), c, rng.randf_range(1.25, 1.55))
				continue
			if not low and _in_hall(id, c, 1.22):
				continue   # ali fica a arcada
			if not low and row >= 28 and row <= 33 and col <= 2:
				continue   # portão congelado e muro do pátio
			var at := c + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))
			if low:
				put.call("low%d" % (rng.randi() % 4), at, rng.randf_range(0.85, 1.1))
			elif rng.randf() < 0.17:
				put.call("ice%d" % (rng.randi() % 3), at, rng.randf_range(0.85, 1.15))
			else:
				put.call("tall%d" % (rng.randi() % 4), at, rng.randf_range(0.85, 1.12))
	var rocky := Kit.mat("#ffffff", 0.9)
	var clear := Kit.mat("#ffffff", 0.4, 1.0, 0.24)
	for kind: String in frames:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[kind]
		mm.instance_count = (frames[kind] as Array).size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, frames[kind][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = clear if kind.begins_with("ice") or kind.begins_with("gem") else rocky
		root.add_child(node)


# --- Alvenaria -------------------------------------------------------------------------

## Pilar talhado com base, capitel e pontas, frente em +Z.
static func _pier(n: Node3D, at: Vector3, wide: float, tall: float, rng: RandomNumberGenerator, spikes := true) -> void:
	var trim := Kit.mat(TRIM, 0.85)
	Craft.block(n, _stone(rng), Vector3(wide * 1.45, 0.5, wide * 1.45), at + Vector3(0, 0.25, 0), Vector3.ZERO, 0.1)
	Craft.block(n, trim, Vector3(wide * 1.22, 0.24, wide * 1.22), at + Vector3(0, 0.6, 0), Vector3.ZERO, 0.06)
	var rows := maxi(2, int((tall - 1.3) / 0.8))
	var step := (tall - 1.3) / rows
	for i in rows:
		Craft.block(n, _stone(rng), Vector3(wide, step * 0.97, wide), at + Vector3(0, 0.72 + step * (i + 0.5), 0), Vector3(0, rng.randf_range(-1.5, 1.5), 0), 0.07)
	Craft.block(n, trim, Vector3(wide * 1.25, 0.24, wide * 1.25), at + Vector3(0, tall - 0.46, 0), Vector3.ZERO, 0.06)
	Craft.block(n, _stone(rng, 1.0), Vector3(wide * 1.5, 0.34, wide * 1.5), at + Vector3(0, tall - 0.17, 0), Vector3.ZERO, 0.08)
	if spikes:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var foot := at + Vector3(sx * wide * 0.62, tall - 0.3, sz * wide * 0.62)
				Craft.tube(n, trim, [foot, foot + Vector3(sx * 0.16, 0.12, sz * 0.16), foot + Vector3(sx * 0.24, 0.6, sz * 0.24)], [0.13, 0.11, 0.01], 5)


## Aduelas de um arco em ogiva sobre o vão `w`; `upto` < 1 deixa o arco partido.
static func _ogive(n: Node3D, at: Vector3, w: float, spring: float, rise: float, thick: float, deep: float, rng: RandomNumberGenerator, count := 5, upto := 1.0) -> void:
	var curve := func(t: float) -> Vector2:
		return Vector2(w * 0.5 * (1.0 - pow(t, 1.9)), spring + rise * pow(t, 0.88))
	for side: float in [-1.0, 1.0]:
		var stop := int(ceilf(count * upto)) if side > 0.0 or upto >= 1.0 else int(count * 0.6)
		for i in stop:
			var a: Vector2 = curve.call(float(i) / count)
			var b: Vector2 = curve.call(float(i + 1) / count)
			var dir := b - a
			Craft.block(n, _stone(rng, 0.9) if i % 2 == 0 else Kit.mat(TRIM, 0.9), Vector3(dir.length() * 1.10, thick, deep),
					at + Vector3((a.x + b.x) * 0.5 * side, (a.y + b.y) * 0.5, 0), Vector3(0, 0, rad_to_deg(atan2(dir.y, dir.x * side))), 0.06)
	if upto >= 1.0:
		Craft.block(n, Kit.mat(TRIM, 1.0), Vector3(thick * 0.95, thick * 1.5, deep * 1.14), at + Vector3(0, spring + rise + thick * 0.15, 0), Vector3.ZERO, 0.07)


## Caveira em relevo, frente em +Z.
static func _skull(n: Node3D, at: Vector3, size: float, eyes := "#46dcff") -> void:
	var face := Kit.mat("#8297c9", 0.5)
	var dark := Kit.mat("#141a38", 0.0)
	var lit := Craft.mat("glow", eyes, 2.0)
	Craft.ball(n, face, at + Vector3(0, 0.12, 0) * size, 0.5 * size, Vector3(1.0, 1.0, 0.62))
	Craft.block(n, face, Vector3(0.62, 0.36, 0.42) * size, at + Vector3(0, -0.34, 0.08) * size, Vector3.ZERO, 0.08 * size)
	Craft.block(n, face, Vector3(0.94, 0.14, 0.24) * size, at + Vector3(0, 0.16, 0.24) * size, Vector3.ZERO, 0.05 * size)
	for s: float in [-1.0, 1.0]:
		Craft.ball(n, dark, at + Vector3(s * 0.20, 0.0, 0.25) * size, 0.145 * size, Vector3(1.0, 0.9, 0.6))
		Craft.ball(n, lit, at + Vector3(s * 0.20, 0.0, 0.32) * size, 0.06 * size)
	Craft.block(n, dark, Vector3(0.10, 0.16, 0.08) * size, at + Vector3(0, -0.15, 0.30) * size, Vector3.ZERO, 0.02 * size)
	for i in 4:
		Craft.block(n, dark, Vector3(0.025, 0.2, 0.05) * size, at + Vector3((i - 1.5) * 0.14, -0.40, 0.285) * size, Vector3.ZERO, 0.005 * size)


## Lance de muro com nicho em ogiva: pilar à esquerda, fundo escuro, cornija nevada.
static func _bay(stone: Node3D, at: Vector3, yaw: float, wide: float, tall: float, rng: RandomNumberGenerator, filled: bool) -> void:
	var n := Craft.node(stone, at, yaw)
	Craft.block(n, Kit.mat(DEEP, 0.5), Vector3(wide + 0.3, tall, 0.5), Vector3(0, tall * 0.5, -0.85), Vector3.ZERO, 0.04)
	_pier(n, Vector3(-wide * 0.5, 0, 0), 0.78, tall - 0.5, rng, false)
	var gap := wide - 0.85
	_ogive(n, Vector3(0, 0, -0.12), gap, tall * 0.44, tall * 0.30, 0.36, 0.7, rng, 4)
	Craft.block(n, _stone(rng, 1.0), Vector3(wide + 0.5, 0.5, 1.35), Vector3(0, tall - 0.2, -0.2), Vector3(0, 0, rng.randf_range(-1.0, 1.0)), 0.08)
	Craft.block(n, Kit.mat(TRIM, 1.0), Vector3(wide + 0.55, 0.2, 1.6), Vector3(0, tall + 0.14, -0.2), Vector3.ZERO, 0.05)
	Craft.ball(n, Kit.mat("#eef6ff"), Vector3(rng.randf_range(-0.4, 0.4), tall + 0.2, -0.25), 1.0, Vector3(wide * 0.5, 0.34, 0.75))
	Ice.fringe(n, Vector3(-wide * 0.45, tall - 0.42, 0.52), Vector3(wide * 0.45, tall - 0.42, 0.52), rng.randf_range(0.6, 1.3), rng, 0.3)
	if filled:
		var st := Kit.start()
		for i in 3:
			var h := [2.2, 1.4, 1.1][i] as float
			Kit.shard(st, Vector3([0.0, -0.55, 0.5][i], -0.1, -0.35), h * 0.17, h, Vector3([0.05, -0.3, 0.35][i], 0, 0.15), rng, false)
		_put(n, Kit.done(st), Kit.mat("#ffffff", 0.0, 1.0, 0.5), Vector3.ZERO)


## Arco inteiro (ou partido) que atravessa a ponte. Os pés descem até o abismo.
static func _big_arch(stone: Node3D, mid: Vector3, rng: RandomNumberGenerator, broken: bool) -> void:
	var n := Craft.node(stone, mid)
	for s: float in [-1.0, 1.0]:
		var foot := Vector3(s * 7.0, 0, 0)
		Craft.block(n, Kit.mat(DEEP, 0.2), Vector3(1.7, 12.0, 1.7), foot + Vector3(0, -5.9, 0), Vector3.ZERO, 0.12)
		_pier(n, foot, 1.35, 4.6 if s < 0.0 or not broken else 3.6, rng)
		_skull(n, foot + Vector3(0, 2.2, 0.72), 0.95)
		if s > 0.0:
			_skull(Craft.node(n, foot + Vector3(0.72, 2.2, 0), PI * 0.5), Vector3.ZERO, 0.95)
	_ogive(n, Vector3.ZERO, 14.0, 4.6, 3.0, 0.95, 1.3, rng, 7, 0.0 if broken else 1.0)
	if broken:
		for i in 5:
			Craft.block(n, _stone(rng, 1.0), Vector3(1.0, 0.7, 0.9) * rng.randf_range(0.5, 0.9), Vector3(rng.randf_range(5.2, 6.4), 0.2, rng.randf_range(-2.6, 2.6)), Vector3(rng.randf_range(-25, 25), rng.randf() * 360.0, rng.randf_range(-20, 20)), 0.08)
		Ice.fringe(n, Vector3(-6.4, 5.2, 0.5), Vector3(-4.6, 6.3, 0.5), 1.3, rng, 0.3)
	else:
		Ice.fringe(n, Vector3(-5.6, 5.8, 0.5), Vector3(-0.6, 7.4, 0.5), 1.3, rng, 0.3)
		Ice.fringe(n, Vector3(0.6, 7.4, 0.5), Vector3(5.6, 5.8, 0.5), 1.3, rng, 0.3)


## Parapeito, vigas e pilares de toda célula de ponte que dá para o abismo.
static func _causeway(stone: Node3D, id: String, rng: RandomNumberGenerator) -> void:
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			if Maps.tile(id, col, row) != "=":
				continue
			var c := Maps.to_world(id, col, row)
			for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if Maps.tile(id, col + way.x, row + way.y) != "~":
					continue
				var n := Craft.node(stone, c + Vector3(way.x, 0, way.y) * CELL * 0.5, atan2(way.x, way.y))
				# Lateral do tabuleiro, com friso claro e arco cego por baixo.
				Craft.block(n, _stone(rng, 0.3), Vector3(CELL, 1.25, 0.55), Vector3(0, -0.66, -0.12), Vector3.ZERO, 0.05)
				Craft.block(n, Kit.mat(TRIM, 0.9), Vector3(CELL, 0.2, 0.78), Vector3(0, -0.12, -0.05), Vector3.ZERO, 0.04)
				# Mureta baixa: a da frente não pode tapar o herói.
				Craft.block(n, _stone(rng, 1.0), Vector3(CELL * 0.98, 0.46, 0.4), Vector3(0, 0.22, 0.02), Vector3(0, 0, rng.randf_range(-1.2, 1.2)), 0.06)
				if (col + row) % 2 == 0:
					# Marco de telhado em ponta, com runa, e o pilar que some no brilho.
					Craft.block(n, _stone(rng), Vector3(0.78, 1.15, 0.72), Vector3(0, 0.55, 0.06), Vector3.ZERO, 0.06)
					Craft.lathe(n, Kit.mat(TRIM, 1.0), [Vector2(0.66, 1.08), Vector2(0.60, 1.24), Vector2(0.03, 1.78)], Vector3(0, 0, 0.06), 4).rotation.y = PI * 0.25
					Craft.block(n, Craft.mat("glow", "#46dcff", 1.6), Vector3(0.12, 0.42, 0.04), Vector3(0, 0.62, 0.43), Vector3.ZERO, 0.01)
					Craft.block(n, Kit.mat(DEEP, 0.2), Vector3(1.0, 11.0, 0.9), Vector3(0, -6.2, -0.25), Vector3.ZERO, 0.08)
					Craft.block(n, _stone(rng, 0.2), Vector3(1.35, 0.6, 1.15), Vector3(0, -1.55, -0.2), Vector3.ZERO, 0.08)
					Craft.block(n, _stone(rng, 0.2), Vector3(1.16, 0.4, 1.02), Vector3(0, -3.4, -0.22), Vector3.ZERO, 0.06)
				elif rng.randf() < 0.8:
					Ice.fringe(n, Vector3(-0.9, -1.2, 0.18), Vector3(0.9, -1.2, 0.18), rng.randf_range(0.9, 2.0), rng, 0.24)


# --- Salão do altar ----------------------------------------------------------------------

static func _hall(root: Node3D, stone: Node3D, id: String, rng: RandomNumberGenerator) -> void:
	var c := _hall_center(id)
	var ring := HALL_R * 1.05
	# Arcada em meia-lua: oeste, norte e um pedaço do leste (o resto taparia a câmera).
	var angles: Array[float] = []
	var a := PI * 0.94
	while a < PI * 1.93:
		angles.append(a)
		var speed := Vector2(sin(a) * ring.x, cos(a) * ring.y).length()
		a += 3.3 / speed
	for i in angles.size() - 1:
		var p := Vector3(cos(angles[i]) * ring.x, 0, sin(angles[i]) * ring.y)
		var q := Vector3(cos(angles[i + 1]) * ring.x, 0, sin(angles[i + 1]) * ring.y)
		var mid := (p + q) * 0.5
		if absf(mid.x) < 3.0:
			continue   # ali vai o grande nicho
		var along := q - p
		_bay(stone, c + mid, atan2(-along.z, along.x), along.length(), 4.7 - 0.9 * smoothstep(8.0, 16.0, mid.x), rng, i % 2 == 0)
	# Nicho mestre atrás do altar, com a caveira do guardião.
	var n := Craft.node(stone, c + Vector3(0, 0, -ring.y - 0.5))
	Craft.block(n, Kit.mat(DEEP, 0.4), Vector3(9.4, 7.0, 0.8), Vector3(0, 3.5, -1.0), Vector3.ZERO, 0.06)
	for s: float in [-1.0, 1.0]:
		_pier(n, Vector3(s * 3.5, 0, 0.1), 1.3, 5.2, rng)
		_pier(n, Vector3(s * 4.9, 0, -0.1), 0.9, 4.2, rng)
	_ogive(n, Vector3.ZERO, 7.0, 4.9, 2.9, 0.9, 1.4, rng, 6)
	_ogive(n, Vector3(0, 0, -0.45), 5.0, 3.6, 2.3, 0.5, 0.6, rng, 5)
	_skull(n, Vector3(0, 4.7, -0.35), 2.5)
	Ice.fringe(n, Vector3(-3.0, 5.0, 0.6), Vector3(3.0, 5.0, 0.6), 1.2, rng, 0.3)
	CaveScene._light(root, c + Vector3(0, 3.4, -ring.y + 1.6), Color("#46d4ff"), 2.4, 9.0)
	# Beirada de trás: um banco de neve disfarça o canto entre o piso e a arcada.
	for i in 22:
		var b := lerpf(PI * 0.98, PI * 1.92, i / 21.0)
		if absf(cos(b)) * ring.x < 3.4:
			continue
		Craft.ball(stone, Kit.mat("#e6f0fc"), c + Vector3(cos(b) * ring.x * 0.95, -0.05, sin(b) * ring.y * 0.94), 1.0, Vector3(rng.randf_range(0.8, 1.4), rng.randf_range(0.22, 0.45), rng.randf_range(0.6, 0.9)))


static func _altar(root: Node3D, stone: Node3D, at: Vector3, cave: Dictionary, rng: RandomNumberGenerator) -> void:
	for k in 3:
		var r := 2.75 - k * 0.42
		Craft.lathe(stone, Kit.mat([STONES[0], TRIM, STONES[2]][k], 0.5), [Vector2(r, 0.0), Vector2(r, 0.16 + k * 0.17), Vector2(r - 0.06, 0.2 + k * 0.17), Vector2(0.0, 0.2 + k * 0.17)], at, 28)
	for i in 12:
		var a := TAU * i / 12.0
		Craft.block(stone, Craft.mat("glow", cave["glow"], 1.8), Vector3(0.34, 0.03, 0.09), at + Vector3(cos(a) * 2.5, 0.21, sin(a) * 2.5), Vector3(0, -rad_to_deg(a), 0), 0.005)
	var st := Kit.start()
	Kit.shard(st, Vector3(0, 0.4, 0), 0.72, 4.0, Vector3(0.12, 0, 0.05), rng, false)
	for i in 7:
		var a := TAU * i / 7.0 + rng.randf_range(-0.2, 0.2)
		var way := Vector3(cos(a), 0, sin(a))
		var h := rng.randf_range(1.1, 2.4)
		Kit.shard(st, way * 0.85 + Vector3(0, 0.4, 0), h * 0.19, h, way * h * 0.55, rng, false)
	_put(root, Kit.done(st), Kit.mat("#c4f3ff", 0.0, 1.0, 0.85), at)
	var gems := Spinner.new()
	gems.position = at + Vector3(0, 4.4, 0)
	root.add_child(gems)
	for i in 5:
		var a := TAU * i / 5.0
		var gem := Kit.start()
		var h := rng.randf_range(0.5, 0.95)
		Kit.shard(gem, Vector3.ZERO, h * 0.22, h, Vector3.ZERO, rng, false)
		_put(gems, Kit.done(gem), Kit.mat("#c4f3ff", 0.0, 1.0, 1.0), Vector3(cos(a) * 1.7, sin(i * 2.1) * 0.5, sin(a) * 1.7))
	CaveScene._light(root, at + Vector3(0, 2.6, 1.6), Color(cave["glow"]), 4.2, 15.0)
	var body := StaticBody3D.new()
	body.name = "AltarBody"
	body.collision_mask = 0
	body.position = at + Vector3(0, 1.5, 0)
	var shape := CollisionShape3D.new()
	shape.shape = CylinderShape3D.new()
	(shape.shape as CylinderShape3D).radius = 2.3
	(shape.shape as CylinderShape3D).height = 3.0
	body.add_child(shape)
	root.add_child(body)


## Muro do pátio: o grande portão que o gelo selou, entre dois nichos. Frente em +X.
static func _frozen_gate(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var n := Craft.node(stone, at, PI * 0.5)
	Craft.block(n, Kit.mat(DEEP, 0.4), Vector3(13.0, 5.6, 0.7), Vector3(-1.0, 2.8, -1.1), Vector3.ZERO, 0.06)
	for s: float in [-1.0, 1.0]:
		_pier(n, Vector3(s * 2.5, 0, 0), 1.05, 4.6, rng)
	_ogive(n, Vector3.ZERO, 5.0, 3.3, 2.3, 0.7, 1.1, rng, 6)
	# Folhas de madeira escura com cintas de ferro, mais altas no meio.
	for i in 8:
		var x := (i - 3.5) * 0.5
		Craft.block(n, Kit.mat(["#3a3350", "#443b5a", "#322c48"][i % 3], 0.2), Vector3(0.47, 4.9 - absf(x) * 0.75, 0.2), Vector3(x, 2.4 - absf(x) * 0.35, -0.55), Vector3.ZERO, 0.03)
	for y: float in [0.9, 2.3, 3.5]:
		Craft.block(n, Kit.mat("#20263f", 0.4), Vector3(4.0, 0.2, 0.12), Vector3(0, y, -0.40), Vector3.ZERO, 0.03)
	# Gelo que cresceu da soleira para cima.
	var st := Kit.start()
	for i in 9:
		var x := lerpf(-2.3, 2.3, i / 8.0)
		var h := rng.randf_range(0.7, 1.4) + absf(x) * 0.45
		Kit.shard(st, Vector3(x, -0.1, 0.05 + rng.randf_range(-0.1, 0.2)), h * 0.2, h, Vector3(x * 0.12, 0, 0.25 * h), rng)
	_put(n, Kit.done(st), Kit.mat("#ffffff", 0.3, 1.0, 0.3), Vector3.ZERO)
	Ice.fringe(n, Vector3(-2.0, 4.2, 0.35), Vector3(2.0, 4.2, 0.35), 1.4, rng, 0.28)
	for x: float in [4.4, -4.6]:
		var bay := Craft.node(n, Vector3(x, 0, 0.1))
		_bay(bay, Vector3.ZERO, 0.0, 3.2, 4.4, rng, true)


# --- Peças -------------------------------------------------------------------------------

## O braseiro e o fogo são os do Forte Caído. Carregado na hora: o forte já usa este arquivo.
static func _fort() -> GDScript:
	return load("res://scripts/world/cave_fort.gd")


static func _brazier(root: Node3D, stone: Node3D, at: Vector3, cave: Dictionary, rng: RandomNumberGenerator, kit: Dictionary) -> void:
	kit["base"] = _stone(rng, 0.7)
	for i in 8:
		rng.randf()      # mesmos sorteios do braseiro antigo: o resto do Altar fica onde estava
	var own := RandomNumberGenerator.new()
	own.seed = hash(at.round())
	_fort()._brazier(root, stone, at, cave, own, kit)


static func _crystals(root: Node3D, at: Vector3, cave: Dictionary, rng: RandomNumberGenerator) -> void:
	_put(root, Kit.shards(rng.randi() % 9000, 2.3, 6), Kit.mat("#ffffff", 0.35, 1.0, 0.5), at + Vector3(0, -0.05, 0), rng.randf() * TAU)
	CaveScene._light(root, at + Vector3(0, 1.8, 0.4), Color(cave["glow"]), 1.7, 7.5)


static func _spire(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := Kit.start()
	Kit.prism(st, Vector3.ZERO, 0.62, 2.3, rng, Color("#3d4568"), Color("#8390b4"), 0.24, 6, 0.6, Vector3(0.2, 0, 0.1))
	Kit.prism(st, Vector3(0.55, 0, 0.35), 0.4, 1.1, rng, Color("#3d4568"), Color("#8390b4"), 0.18, 5, 0.7)
	Kit.collar(st, Vector3.ZERO, 0.8, 0.2, rng, 1.6)
	return Kit.done(st)


## Quem chegou antes: costelas, coluna, crânio e neve por cima.
static func _skeleton(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var bone := Kit.mat("#cfd6e2", 0.15)
	var n := Craft.node(stone, at, rng.randf() * TAU)
	Craft.ball(n, Kit.mat("#dce9f8"), Vector3(0, -0.06, 0), 1.0, Vector3(1.05, 0.16, 0.75))
	Craft.tube(n, bone, [Vector3(-0.5, 0.14, 0), Vector3(0, 0.2, 0), Vector3(0.45, 0.16, 0)], 0.045, 5)
	for i in 5:
		var x := -0.3 + i * 0.15
		var r := 0.3 - absf(i - 2) * 0.03
		for s: float in [-1.0, 1.0]:
			Craft.tube(n, bone, [Vector3(x, 0.2, 0), Vector3(x + 0.03, 0.2 + r * 0.8, s * r * 0.7), Vector3(x + 0.05, 0.16 + r * 0.3, s * r), Vector3(x + 0.04, 0.06, s * r * 0.75)], [0.028, 0.03, 0.026, 0.012], 5)
	for limb: Array in [[Vector3(-0.5, 0.1, 0.1), Vector3(-0.95, 0.12, 0.3)], [Vector3(-0.5, 0.1, -0.1), Vector3(-0.9, 0.1, -0.35)], [Vector3(0.4, 0.1, 0.3), Vector3(0.7, 0.08, 0.6)]]:
		Craft.tube(n, bone, limb, 0.035, 5)
		for p: Vector3 in limb:
			Craft.ball(n, bone, p, 0.055)
	var head := Craft.node(n, Vector3(0.74, 0.2, 0.02), 1.1)
	Craft.ball(head, bone, Vector3(0, 0.04, 0), 0.19, Vector3(0.95, 0.95, 1.05))
	Craft.block(head, bone, Vector3(0.2, 0.1, 0.16), Vector3(0, -0.1, 0.09), Vector3.ZERO, 0.03)
	for s: float in [-1.0, 1.0]:
		Craft.ball(head, Kit.mat("#141a38", 0.0), Vector3(s * 0.075, 0.03, 0.155), 0.052)


static func _supplies(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var n := Craft.node(stone, at, rng.randf_range(-0.35, 0.35))
	if rng.randf() < 0.4:
		Craft.barrel(n, Vector3(-0.35, 0, 0.1))
		Craft.barrel(n, Vector3(0.45, 0, -0.2))
		for x: Vector3 in [Vector3(-0.35, 0.9, 0.1), Vector3(0.45, 0.9, -0.2)]:
			Craft.ball(n, Kit.mat("#eef6ff"), x, 0.34, Vector3(1.0, 0.36, 1.0))
		return
	for box: Array in [[Vector3(-0.1, 0, 0), 0.95, 4.0], [Vector3(0.75, 0, 0.35), 0.7, -18.0], [Vector3(-0.05, 0.95, -0.05), 0.68, 16.0]]:
		var s: float = box[1]
		var b := Craft.node(n, box[0], deg_to_rad(box[2]))
		Craft.block(b, Kit.mat("#7a5644", 0.95), Vector3(s * 0.92, s * 0.92, s * 0.92), Vector3(0, s * 0.5, 0), Vector3.ZERO, 0.03)
		for sx: float in [-0.46, 0.46]:
			for sz: float in [-0.46, 0.46]:
				Craft.block(b, Kit.mat("#4a3440", 0.7), Vector3(0.12, 1.0, 0.12) * s, Vector3(sx, 0.5, sz) * s, Vector3.ZERO, 0.02)
			Craft.block(b, Kit.mat("#4a3440", 0.9), Vector3(0.12, 0.12, 1.0) * s, Vector3(sx, 0.94, 0) * s, Vector3.ZERO, 0.02)
			Craft.block(b, Kit.mat("#4a3440", 0.9), Vector3(1.0, 0.12, 0.12) * s, Vector3(0, 0.94, sx) * s, Vector3.ZERO, 0.02)
		Craft.block(b, Kit.mat("#4a3440", 0.3), Vector3(0.1, 1.15, 0.04) * s, Vector3(0, 0.5, 0.475) * s, Vector3(0, 0, 45), 0.01)


static func _stakes(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var wood := Kit.mat("#5b4250", 0.35)
	var n := Craft.node(stone, at, rng.randf_range(-0.5, 0.5))
	Craft.tube(n, wood, [Vector3(-1.1, 0.62, 0), Vector3(1.1, 0.66, 0)], 0.09, 6)
	for i in 5:
		var x := -0.9 + i * 0.45
		var s := 1.0 if i % 2 == 0 else -1.0
		Craft.tube(n, wood, [Vector3(x, 0.0, -0.55 * s), Vector3(x, 1.05, 0.42 * s), Vector3(x, 1.4, 0.72 * s)], [0.1, 0.085, 0.008], 6)
		Craft.tube(n, Kit.mat("#b9a98c", 0.2), Craft.circle_points(Vector3(x, 0.64, 0.02), 0.13, 0.0, TAU, 8), 0.03, 4)


## Poeira de gelo que cai devagar pela galeria inteira.
static func _motes(root: Node3D, id: String) -> void:
	var p := CPUParticles3D.new()
	p.name = "IceDust"
	p.amount = 220
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(Maps.cols(id), 1.0, Maps.rows(id))
	p.direction = Vector3(0.4, -1, 0.2)
	p.spread = 25.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.9
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.80, 0.95, 1.0, 0.55)
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = (Maps.CAVES[id]["origin"] as Vector3) + Vector3(0, 6.0, 0)
	root.add_child(p)


## Cristais que giram e flutuam sobre o altar.
class Spinner extends Node3D:
	var _t := 0.0
	var _home := NAN

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if is_nan(_home):
			_home = position.y
		_t += delta
		rotation.y = _t * 0.35
		position.y = _home + sin(_t * 1.1) * 0.22


# --- Armadilha ---------------------------------------------------------------------------

## Fenda gelada: anel de cristais no chão; o "core" cresce em lanças quando dispara.
static func build_vent(root: Node3D, idx: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = idx * 6151 + 7
	var ring := Kit.start()
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf_range(-0.15, 0.15)
		var way := Vector3(cos(a), 0, sin(a))
		var h := rng.randf_range(0.18, 0.36)
		Kit.shard(ring, way * 0.78, h * 0.36, h, way * h * 0.5, rng, false)
	_put(root, Kit.done(ring), Kit.mat("#ffffff", 0.0, 1.0, 0.3), Vector3.ZERO)
	var pool := Craft.lathe(root, Craft.mat("glow", "#0f5f9c", 0.5), [Vector2(0.62, 0.0), Vector2(0.6, 0.03), Vector2(0.0, 0.035)], Vector3.ZERO, 14)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core := Node3D.new()
	core.name = "Core"
	root.add_child(core)
	var st := Kit.start()
	Kit.shard(st, Vector3.ZERO, 0.24, 1.5, Vector3(0.05, 0, 0), rng, false)
	for i in 7:
		var a := TAU * i / 7.0
		var way := Vector3(cos(a), 0, sin(a))
		var h := rng.randf_range(0.8, 1.2)
		Kit.shard(st, way * 0.3, h * 0.16, h, way * h * 0.75, rng, false)
	_put(core, Kit.done(st), Kit.mat("#d6f7ff", 0.0, 1.0, 0.6), Vector3.ZERO)
	return core


# --- Boca na superfície --------------------------------------------------------------------

## Fachada talhada no paredão de gelo, com a caveira do guardião sobre a porta.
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
	var cliff := Kit.start()
	for part: Array in [[Vector3(-4.2, 0, -1.6), 1.7, 4.4], [Vector3(4.2, 0, -1.6), 1.6, 3.9], [Vector3(-3.0, 0, -4.2), 2.2, 6.2], [Vector3(2.8, 0, -4.4), 2.3, 6.8],
			[Vector3(0, 0, -5.6), 2.6, 7.4], [Vector3(-5.4, 0, -4.0), 1.7, 3.2], [Vector3(5.5, 0, -4.0), 1.7, 2.9], [Vector3(-5.4, 0, 0.4), 1.0, 1.4], [Vector3(5.4, 0, 0.3), 0.9, 1.2]]:
		Kit.prism(cliff, (part[0] as Vector3) - Vector3(0, 0.3, 0), part[1], part[2], rng, Color("#3d4568"), Color("#8390b4"), 0.45, 6, 0.78)
	_put(root, Kit.done(cliff), Kit.mat("#ffffff", 0.9), Vector3.ZERO)
	var gems := Kit.start()
	for g: Array in [[-4.4, 1.6, 1.5], [4.5, 1.5, 1.9], [-3.4, 2.3, 0.8], [3.7, 2.4, 0.9]]:
		for k in 4:
			var a := k * 1.7 + float(g[0])
			var h := float(g[2]) * (1.0 if k == 0 else rng.randf_range(0.4, 0.7))
			Kit.shard(gems, Vector3(float(g[0]), -0.1, float(g[1])) + Vector3(cos(a), 0, sin(a)) * (0.0 if k == 0 else 0.35), h * 0.2, h, Vector3(cos(a), 0, sin(a)) * h * 0.35, rng)
	_put(root, Kit.done(gems), Kit.mat("#ffffff", 0.3, 1.0, 0.35), Vector3.ZERO)
	for s: float in [-1.0, 1.0]:
		_pier(stone, Vector3(s * 2.2, 0, 0.1), 1.0, 3.7, rng)
	_ogive(stone, Vector3(0, 0, 0.05), 4.4, 3.1, 1.9, 0.7, 1.1, rng, 5)
	_skull(stone, Vector3(0, 5.4, 0.35), 1.5)
	Ice.fringe(stone, Vector3(-1.6, 3.9, 0.62), Vector3(1.6, 3.9, 0.62), 0.8, rng, 0.24)
	var hole := MeshInstance3D.new()
	hole.name = "Hole"
	hole.mesh = CaveScene._arch(2.0, 2.4)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color("#061022")
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	hole.material_override = black
	hole.position = Vector3(0, 0, -0.4)
	root.add_child(hole)
	for i in 4:
		Craft.block(stone, Kit.mat(["#586aa0", "#3b4878", "#262f58", "#141a38"][i], 0.4 - i * 0.1), Vector3(3.2 - i * 0.16, 0.16, 0.46), Vector3(0, 0.1 - i * 0.012, 1.0 - i * 0.46), Vector3.ZERO, 0.03)
	var kit := {"fires": [], "lights": []}
	for s: float in [-1.0, 1.0]:
		var at := Vector3(s * 2.9, 0, 2.3)
		_brazier(root, stone, at, cave, rng, kit)
	_fort()._fire(root, kit["fires"], kit["lights"])
	Craft.bake(stone)
	CaveScene._light(root, Vector3(0, 1.8, 0.8), Color(cave["glow"]), 2.2, 6.5)
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_mask = 0
	root.add_child(body)
	for part: Array in [[Vector3(-3.7, 1.5, -1.4), Vector3(3.6, 3.0, 3.6)], [Vector3(3.7, 1.5, -1.4), Vector3(3.6, 3.0, 3.6)], [Vector3(0, 1.5, -4.0), Vector3(12.0, 3.0, 5.0)],
			[Vector3(-2.9, 0.8, 2.3), Vector3(1.1, 1.6, 1.1)], [Vector3(2.9, 0.8, 2.3), Vector3(1.1, 1.6, 1.1)]]:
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
	label.position = Vector3(0, 7.4, 0)
	root.add_child(label)
	return root
