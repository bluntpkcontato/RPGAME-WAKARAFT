extends RefCounted
## Peças das casas do gelo: manto de neve com beirada mole, telhado de tabuinhas,
## paredes de tora, portas, janelas com venezianas, água-furtada e chaminé.
## Todo telhado aqui tem a cumeeira em X, com a origem na crista, por cima da madeira.

const Craft = preload("res://scripts/world/village_craft.gd")
const Kit = preload("res://scripts/world/snow_kit.gd")
const Stonework = preload("res://scripts/world/stonework.gd")
const LOGS := ["#8a5a38", "#7a4e30", "#96653f"]
const SHAKES := ["#74503a", "#664430", "#805a42", "#5b3d2c"]
const DARK := "#553622"
const SNOW := "#edf6ff"
const PAINTS := ["#2f6b8a", "#9c3a30", "#3f7a62", "#b07a2c"]


static func stones() -> Array:
	return ["#7c8696", "#6d7788", "#8d97a6", "#747e8c"].map(func(hex: String) -> Material: return Kit.mat(hex, 0.45))


## Superfície lisa a partir de uma grade de pontos; `tones` traz a cor de cada linha.
static func _sheet(root: Node3D, grid: Array, tones: Array, center: Vector3) -> void:
	var st := Kit.start()
	var rows := grid.size()
	var cols := (grid[0] as Array).size()
	var normals: Array = []
	for r in rows:
		var line: Array = []
		for c in cols:
			var along: Vector3 = grid[r][mini(c + 1, cols - 1)] - grid[r][maxi(c - 1, 0)]
			var across: Vector3 = grid[mini(r + 1, rows - 1)][c] - grid[maxi(r - 1, 0)][c]
			var n := across.cross(along).normalized()
			if n.length_squared() < 0.5:
				n = ((grid[r][c] as Vector3) - center).normalized()
			line.append(n)
		normals.append(line)
	for r in rows - 1:
		for c in cols - 1:
			for t: Array in [[[r, c], [r, c + 1], [r + 1, c]], [[r, c + 1], [r + 1, c + 1], [r + 1, c]]]:
				var p: Array = t.map(func(k: Array) -> Vector3: return grid[k[0]][k[1]])
				if ((p[1] as Vector3) - p[0]).cross(p[2] - p[0]).length_squared() < 1e-10:
					continue
				var n: Array = t.map(func(k: Array) -> Vector3: return normals[k[0]][k[1]])
				Kit.tri(st, p[0], p[1], p[2], tones[t[0][0]], tones[t[1][0]], tones[t[2][0]], n[0] + n[1] + n[2], n)
	var mi := MeshInstance3D.new()
	mi.mesh = Kit.done(st)
	mi.material_override = Kit.mat("#ffffff", 1.0)
	root.add_child(mi)


static func _along(list: Array, u: float) -> float:
	var f := clampf(u, 0.0, 1.0) * (list.size() - 1)
	var i := mini(int(f), list.size() - 2)
	return lerpf(list[i], list[i + 1], smoothstep(0.0, 1.0, f - i))


## Manto de neve sobre duas águas. `reach[lado]` diz até onde a neve desce (1 = beiral) e
## `thick[lado]` a espessura, em alguns pontos ao longo da casa.
static func blanket(root: Node3D, length: float, half: float, pitch: float, reach: Array, thick: Array, bump := 0.0) -> void:
	var steep := tan(pitch)
	var cols: Array = []
	for a: float in [1.0, 0.72, 0.45, 0.2]:
		cols.append([-length * 0.5, a * PI, -1.0])
	var steps := maxi(4, int(length / 0.42))
	for i in steps + 1:
		cols.append([lerpf(-0.5, 0.5, float(i) / steps) * length, 0.0, 0.0])
	for a: float in [0.2, 0.45, 0.72, 1.0]:
		cols.append([length * 0.5, a * PI, 1.0])
	var lines: Array = []
	for a: float in [1.0, 0.72, 0.45, 0.2]:
		lines.append([-1.0, a * PI])
	var down := maxi(4, int(half / 0.36))
	for i in down * 2 + 1:
		lines.append([float(i - down) / down, 0.0])
	for a: float in [0.2, 0.45, 0.72, 1.0]:
		lines.append([1.0, a * PI])
	var grid: Array = []
	var tones: Array = []
	for line: Array in lines:
		var t: float = line[0]
		var side := 0 if t < 0.0 else 1
		var ht := 0.5 + 0.5 * cos(line[1])
		var row: Array = []
		for col: Array in cols:
			var x: float = col[0]
			var u := x / length + 0.5
			var hu := 0.5 + 0.5 * cos(col[1])
			var z := t * half * _along(reach[side], u)
			var soft := sqrt(z * z + 0.05)
			var up := Vector3(0, 1, steep * z / soft).normalized()
			var fall := Vector3(0, -steep, signf(t)).normalized()
			var fat := lerpf(_along(thick[0], u), _along(thick[1], u), smoothstep(-0.3, 0.3, t))
			fat *= 1.0 + 0.16 * sin(x * 2.3 + z * 1.7 + bump) + 0.10 * sin(x * 4.1 - z * 3.2 + bump * 2.0) + 0.22 * absf(t)
			row.append(Vector3(x, -(soft - sqrt(0.05)) * steep, z) + up * fat * ht * hu
				+ fall * fat * 0.55 * sin(line[1]) * hu + Vector3(col[2] * fat * 0.45 * sin(col[1]) * ht, 0, 0))
		grid.append(row)
		tones.append(Color("#a9c6e4").lerp(Color("#f4faff"), smoothstep(0.0, 0.8, ht)))
	_sheet(root, grid, tones, Vector3(0, -half * steep * 0.6, 0))


## Madeira do telhado: forro, tabuinhas nas últimas fiadas, testeiras e tábua do beiral.
static func timber(root: Node3D, length: float, half: float, pitch: float, rng: RandomNumberGenerator, rows := 4) -> void:
	var run := half / cos(pitch)
	for s: float in [-1.0, 1.0]:
		var turn := Vector3(rad_to_deg(pitch) * s, 0, 0)
		var slope := Vector3(0, -sin(pitch), s * cos(pitch))
		var up := Vector3(0, cos(pitch), s * sin(pitch))
		Craft.block(root, Kit.mat(DARK, 0.0), Vector3(length - 0.06, 0.12, run), slope * run * 0.5 - up * 0.09, turn, 0.02)
		for row in rows:
			var x := -length * 0.5 + (0.0 if row % 2 else -0.0)
			while x < length * 0.5 - 0.01:
				var wide := snappedf(rng.randf_range(0.20, 0.38), 0.06)
				if length * 0.5 - x - wide < 0.18:
					wide = length * 0.5 - x
				var at := slope * (run - 0.14 - row * 0.27 + rng.randf_range(-0.03, 0.03)) + up * 0.005 + Vector3(x + wide * 0.5, 0, 0)
				Craft.block(root, Kit.mat(SHAKES[rng.randi() % 4], 0.12), Vector3(wide - 0.015, 0.055, 0.40), at, turn + Vector3(3.5 * s, 0, 0), 0.012)
				x += wide
		Craft.block(root, Kit.mat(DARK, 0.1), Vector3(length, 0.17, 0.08), slope * (run - 0.03) - up * 0.13, turn, 0.02)
		for e: float in [-1.0, 1.0]:
			Craft.block(root, Kit.mat(LOGS[1], 0.1), Vector3(0.10, 0.26, run + 0.04), slope * run * 0.5 - up * 0.09 + Vector3(e * (length * 0.5 + 0.02), 0, 0), turn, 0.03)


## Tora com o topo serrado à mostra nas pontas pedidas.
static func timber_log(root: Node3D, tone: Material, a: Vector3, b: Vector3, r: float, ends := [true, true]) -> void:
	Craft.tube(root, tone, [a, b], r, 9)
	var way := (b - a).normalized()
	for k in 2:
		if ends[k]:
			var tip: Vector3 = a if k == 0 else b
			var out := -way if k == 0 else way
			Craft.tube(root, Kit.mat("#d0a272", 0.0), [tip - out * 0.02, tip + out * 0.012], r * 0.84, 9)
			Craft.tube(root, Kit.mat("#a87848", 0.0), [tip - out * 0.02, tip + out * 0.018], r * 0.42, 7)


## Porta de tábuas com batentes, verga, dobradiças de ferro e degrau. Frente em +Z.
static func door(root: Node3D, at: Vector3, wide: float, high: float, paint: String) -> void:
	var n := Craft.node(root, at)
	var frame := Kit.mat(DARK, 0.1)
	var iron := Craft.mat("iron", "#2f3034")
	Craft.block(n, Kit.mat("#2c1d14", 0.0), Vector3(wide + 0.1, high + 0.06, 0.12), Vector3(0, high * 0.5, 0), Vector3.ZERO, 0.01)
	for i in 4:
		var w := wide / 4.0
		Craft.block(n, Kit.mat(["#a5713f", "#98663a", "#b07c48", "#9d6a3c"][i], 0.0), Vector3(w - 0.015, high - 0.04, 0.10), Vector3((i - 1.5) * w, high * 0.5, 0.06), Vector3.ZERO, 0.02)
	for s: float in [-1.0, 1.0]:
		Craft.block(n, frame, Vector3(0.17, high + 0.1, 0.26), Vector3(s * (wide * 0.5 + 0.08), high * 0.5, 0.06), Vector3.ZERO, 0.035)
	Craft.block(n, frame, Vector3(wide + 0.62, 0.22, 0.30), Vector3(0, high + 0.10, 0.07), Vector3.ZERO, 0.05)
	Craft.block(n, Kit.mat(paint, 0.0), Vector3(0.24, 0.24, 0.06), Vector3(0, high + 0.10, 0.22), Vector3(0, 0, 45), 0.02)
	for y: float in [0.22, 0.78]:
		Craft.block(n, iron, Vector3(wide * 0.72, 0.075, 0.03), Vector3(-wide * 0.12, high * y, 0.125), Vector3.ZERO, 0.01)
	var ring: Array = []
	for i in 11:
		ring.append(Vector3(wide * 0.33 + cos(TAU * i / 10.0) * 0.07, high * 0.47 + sin(TAU * i / 10.0) * 0.07, 0.15))
	Craft.tube(n, iron, ring, 0.014, 5)
	Craft.block(n, Kit.mat("#7c8696", 0.35), Vector3(wide + 0.45, 0.16, 0.5), Vector3(0, -0.07, 0.34), Vector3.ZERO, 0.05)


## Janela acesa com cruzeta, venezianas pintadas e neve no peitoril. Frente em +Z.
static func window(root: Node3D, at: Vector3, yaw: float, wide: float, high: float, paint: String, shutters := true) -> void:
	var f := Craft.node(root, at, yaw)
	var wood := Kit.mat(DARK, 0.1)
	Craft.block(f, Craft.mat("glow", "#ffc566", 1.25), Vector3(wide, high, 0.08), Vector3(0, 0, 0.03), Vector3.ZERO, 0.01)
	for s: float in [-1.0, 1.0]:
		Craft.block(f, wood, Vector3(0.11, high + 0.2, 0.20), Vector3(s * (wide * 0.5 + 0.04), 0, 0.04), Vector3.ZERO, 0.025)
	Craft.block(f, wood, Vector3(wide + 0.36, 0.13, 0.24), Vector3(0, high * 0.5 + 0.06, 0.05), Vector3.ZERO, 0.03)
	Craft.block(f, wood, Vector3(wide + 0.40, 0.11, 0.32), Vector3(0, -high * 0.5 - 0.06, 0.09), Vector3.ZERO, 0.03)
	Craft.block(f, wood, Vector3(0.05, high, 0.06), Vector3(0, 0, 0.09), Vector3.ZERO, 0.01)
	Craft.block(f, wood, Vector3(wide, 0.05, 0.06), Vector3(0, high * 0.12, 0.09), Vector3.ZERO, 0.01)
	for i in 3:      # neve mole no peitoril
		Craft.ball(f, Kit.mat(SNOW), Vector3((i - 1) * wide * 0.36, -high * 0.5 + 0.01, 0.13), 0.17, Vector3(wide * 1.35, 0.42 + 0.12 * (i % 2), 0.75))
	if not shutters:
		return
	for s: float in [-1.0, 1.0]:
		var leaf := Craft.node(f, Vector3(s * (wide * 0.5 + 0.10), 0, 0.10), s * -0.30)
		Craft.block(leaf, Kit.mat(paint, 0.05), Vector3(wide * 0.46, high + 0.06, 0.05), Vector3(s * wide * 0.24, 0, 0), Vector3.ZERO, 0.015)
		for y: float in [-0.30, 0.30]:
			Craft.block(leaf, Kit.mat(DARK, 0.0), Vector3(wide * 0.44, 0.06, 0.03), Vector3(s * wide * 0.24, high * y, 0.035), Vector3.ZERO, 0.01)


## Oitão: tábuas em pé que acompanham a água do telhado, travessa e escoras. Olha para +X.
static func gable(root: Node3D, x: float, y: float, depth: float, rise: float, way: float, tone: String) -> void:
	var n := Craft.node(root, Vector3(x, y, 0), PI * 0.5 * way)
	var outline := PackedVector2Array([Vector2(-depth * 0.5, 0), Vector2(depth * 0.5, 0), Vector2(0, rise)])
	Craft.slab(n, Kit.mat(tone, 0.05), outline, 0.14)
	var beam := Kit.mat(DARK, 0.1)
	var strips := int(depth / 0.42)
	for i in range(1, strips):
		var u := (float(i) / strips - 0.5) * depth
		var tall := rise * (1.0 - absf(u) / (depth * 0.5)) - 0.05
		if tall > 0.15:
			Craft.block(n, beam, Vector3(0.045, snappedf(tall, 0.01), 0.05), Vector3(u, tall * 0.5, 0.08), Vector3.ZERO, 0.01)
	Craft.block(n, beam, Vector3(depth + 0.1, 0.2, 0.2), Vector3(0, 0.05, 0.06), Vector3.ZERO, 0.04)
	Craft.block(n, beam, Vector3(depth * 0.5, 0.13, 0.14), Vector3(0, rise * 0.5, 0.09), Vector3.ZERO, 0.03)
	Craft.block(n, beam, Vector3(0.15, rise - 0.1, 0.14), Vector3(0, rise * 0.5, 0.10), Vector3.ZERO, 0.03)


## Água-furtada na água da frente: janela acesa com telhadinho próprio. `top` é a crista da casa.
static func dormer(root: Node3D, x: float, top: float, front: float, pitch: float, paint: String, rng: RandomNumberGenerator) -> void:
	var foot := top - front * tan(pitch)
	var wall := 1.12
	var half := 0.62
	var small := deg_to_rad(38.0)
	var ridge := foot + wall + half * tan(small)
	var back := (top - ridge) / tan(pitch)      # onde a crista dela encontra o telhado
	Craft.block(root, Kit.mat(LOGS[0], 0.0), Vector3(half * 2.0, wall + 0.2, front - back), Vector3(x, foot + wall * 0.5 - 0.1, (front + back) * 0.5), Vector3.ZERO, 0.03)
	var outline := PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(0, half * tan(small))])
	Craft.slab(root, Kit.mat(LOGS[2], 0.0), outline, 0.12, Vector3(x, foot + wall, front - 0.05))
	for s: float in [-1.0, 1.0]:
		Craft.block(root, Kit.mat(DARK, 0.1), Vector3(0.12, wall, 0.12), Vector3(x + s * (half - 0.03), foot + wall * 0.5, front), Vector3.ZERO, 0.02)
	window(root, Vector3(x, foot + 0.80, front + 0.01), 0.0, 0.62, 0.50, paint, false)
	var span := front + 0.32 - back + 0.25
	var hat := Craft.node(root, Vector3(x, ridge + 0.13, back - 0.25 + span * 0.5), PI * 0.5)
	timber(hat, span, half + 0.24, small, rng, 1)
	blanket(hat, span - 0.02, half + 0.24, small, [[0.98, 0.90, 1.0], [0.94, 1.0, 0.92]], [[0.17, 0.21, 0.18], [0.2, 0.17, 0.2]], x * 3.0)


## Chaminé de pedra em fiadas, com aba, boca de barro e neve no lado. `twist` gira cada lance.
static func chimney(root: Node3D, foot: Vector3, size: float, high: float, twist: Array, rng: RandomNumberGenerator) -> void:
	var mats := stones()
	var part := high / twist.size()
	for i in twist.size():
		var n := Craft.node(root, foot + Vector3(0, i * part, 0), deg_to_rad(float(twist[i]) * 0.4))
		Stonework.masonry(n, Vector3(size, part, size), Vector3.ZERO, rng, mats, part * 0.5, false, Kit.mat("#4c5563", 0.0))
	Craft.block(root, mats[2], Vector3(size + 0.24, 0.16, size + 0.24), foot + Vector3(0, high + 0.07, 0), Vector3.ZERO, 0.05)
	Craft.lathe(root, Kit.mat("#8a5642", 0.1), [Vector2(0.24, 0.0), Vector2(0.20, 0.34), Vector2(0.25, 0.38), Vector2(0.25, 0.44), Vector2(0.15, 0.44), Vector2(0.15, 0.2), Vector2(0.0, 0.2)], foot + Vector3(0, high + 0.14, 0), 10)
	for k: Array in [[-0.3, 0.28, 0.24], [0.32, 0.22, 0.3], [0.05, -0.36, 0.2]]:
		Craft.ball(root, Kit.mat(SNOW), foot + Vector3(k[0] * size, high + 0.16, k[1] * size), k[2], Vector3(1.2, 0.5, 1.0))


## Torre redonda de pedra com janela e chapéu cônico de tabuinhas e neve.
static func turret(root: Node3D, at: Vector3, r: float, high: float, rng: RandomNumberGenerator) -> void:
	var mats := stones()
	Craft.lathe(root, Kit.mat("#4c5563", 0.2), [Vector2(r - 0.08, -0.3), Vector2(r - 0.14, high), Vector2(0, high)], at, 16)
	var rows := int((high + 0.3) / 0.38)
	for row in rows:
		var rr := r - 0.10 - 0.06 * float(row) / rows
		for i in 14:
			var a := TAU * (i + 0.5 * (row % 2)) / 14.0
			Craft.block(root, mats[rng.randi() % 4], Vector3(TAU * r / 14.0 - 0.03, 0.35, 0.24), at + Vector3(sin(a) * rr, -0.12 + row * 0.38, cos(a) * rr), Vector3(0, rad_to_deg(a), 0), 0.05)
	for i in 14:      # cachorros de madeira que seguram o beiral
		var a := TAU * i / 14.0
		Craft.block(root, Kit.mat(DARK, 0.1), Vector3(0.14, 0.2, 0.5), at + Vector3(sin(a) * r * 1.05, high - 0.06, cos(a) * r * 1.05), Vector3(0, rad_to_deg(a), 0), 0.03)
	var cone := r + 0.42
	var tall := r * 2.35
	var steps: Array = [Vector2(0.0, high)]
	for k in 10:
		var t := k / 10.0
		steps.append(Vector2(cone * (1.0 - t), high + tall * t + 0.06))
		steps.append(Vector2(cone * (1.0 - t - 0.085), high + tall * (t + 0.1) - 0.02))
	steps.append(Vector2(0.0, high + tall))
	Craft.lathe(root, Kit.mat(SHAKES[1], 0.0), steps, at, 18)
	var grid: Array = []
	var tones: Array = []
	var spin := rng.randf() * TAU
	for line: Array in [[0.0, 1.0], [0.0, 0.7], [0.0, 0.4], [0.0, 0.0], [0.16, 0.0], [0.36, 0.0], [0.58, 0.0], [0.80, 0.0], [0.95, 0.0], [1.02, 0.0]]:
		var row: Array = []
		for i in 25:
			var a := TAU * i / 24.0
			var lip := 0.10 + 0.07 * sin(a * 3.0 + spin) + 0.05 * sin(a * 5.0 - spin)
			var t := lerpf(lip, 1.0, line[0])
			var fat := 0.24 * (1.0 - 0.6 * float(line[0])) * (0.5 + 0.5 * cos(float(line[1]) * PI))
			var out := maxf(cone * (1.0 - t), 0.0) + fat * 0.92 + 0.12 * sin(float(line[1]) * PI)
			if line[0] > 1.0:
				out = 0.0
			row.append(at + Vector3(sin(a) * out, high + tall * t + fat * 0.4 - 0.10 * sin(float(line[1]) * PI), cos(a) * out))
		grid.append(row)
		tones.append(Color("#a9c6e4").lerp(Color("#f4faff"), 1.0 - float(line[1])))
	_sheet(root, grid, tones, at + Vector3(0, high + tall * 0.3, 0))
	Craft.tube(root, Craft.mat("iron", "#353942"), [at + Vector3(0, high + tall, 0), at + Vector3(0, high + tall + 0.75, 0)], [0.05, 0.015], 6)
	Craft.block(root, Kit.mat(PAINTS[0], 0.0), Vector3(0.5, 0.24, 0.03), at + Vector3(0.27, high + tall + 0.52, 0), Vector3.ZERO, 0.01)


## Paredes de tora encaixadas nas quinas. `tones` traz uma cor por fiada. Devolve a altura do topo.
static func walls(root: Node3D, w: float, d: float, y0: float, r: float, tones: Array, rng: RandomNumberGenerator) -> void:
	for i in tones.size():
		var y := y0 + (i + 0.5) * r * 1.85
		var fat := r * rng.randf_range(0.95, 1.08)
		for s: float in [-1.0, 1.0]:
			var e := 0.28 + rng.randf_range(-0.05, 0.05)
			timber_log(root, tones[i], Vector3(-w * 0.5 - e, y, s * d * 0.5), Vector3(w * 0.5 + e, y, s * d * 0.5), fat, [s > 0.0, true])
			timber_log(root, tones[i], Vector3(s * w * 0.5, y + r * 0.9, -d * 0.5 - e), Vector3(s * w * 0.5, y + r * 0.9, d * 0.5 + e), fat, [false, true])
