extends RefCounted
## Alvenaria e carpintaria grossa: maciços de pedra em fiadas com topo de lajes,
## ponte de tábuas e rampa de madeira. Só o visual; a colisão fica com quem monta.

const Craft = preload("res://scripts/world/village_craft.gd")
const STONES := ["#837e74", "#716c63", "#918b7e", "#66625b", "#7b7a70"]
const PLANKS := ["#8a6647", "#7a5839", "#967150", "#6b4c33"]
const BEAM := "#50382a"
const MOSS := ["#5c6a3a", "#506236", "#687444"]


static func stones(hexes := STONES) -> Array:
	return hexes.map(func(hex: String) -> Material: return Craft.mat("stone", hex))


## Maciço de pedra: `base` é o centro do pé; as faces e o topo batem com a caixa de colisão.
static func masonry(root: Node3D, size: Vector3, base: Vector3, rng: RandomNumberGenerator, mats: Array, course := 0.42, paved := true, mortar: Material = null) -> void:
	var deep := 0.2
	var gap := 0.03
	if mortar == null:
		mortar = Craft.mat("stone", "#45423c")
	var top := 0.10 if paved else 0.05
	Craft.block(root, mortar, Vector3(size.x - 0.12, size.y - top * 0.5, size.z - 0.12), base + Vector3(0, (size.y - top * 0.5) * 0.5, 0), Vector3.ZERO, 0.02)
	var tall := size.y - (top if paved else 0.0)
	var rows := maxi(1, roundi(tall / course))
	var h := tall / rows
	for row in rows:
		for side in 4:
			var along_x := side < 2
			var way := 1.0 if side % 2 == 0 else -1.0
			# As quinas se alternam entre as faces, como em pedra aparelhada.
			var full := along_x == (row % 2 == 0)
			var length := (size.x if along_x else size.z) - (0.0 if full else deep * 2.0)
			var u := -length * 0.5
			while u < length * 0.5 - 0.01:
				var wide := snappedf(rng.randf_range(0.42, 0.92), 0.05)
				if length * 0.5 - u - wide < 0.32:
					wide = length * 0.5 - u
				var out := (size.z if along_x else size.x) * 0.5 - deep * 0.5 - float(rng.randi() % 3) * 0.012
				var mid := u + wide * 0.5
				var at := Vector3(mid, 0, way * out) if along_x else Vector3(way * out, 0, mid)
				var dims := Vector3(wide - gap, h - gap, deep) if along_x else Vector3(deep, h - gap, wide - gap)
				Craft.block(root, mats[rng.randi() % mats.size()], dims, base + at + Vector3(0, (row + 0.5) * h, 0), Vector3.ZERO, 0.045)
				u += wide
	if paved:
		pave(root, Vector2(size.x, size.z), base + Vector3(0, size.y, 0), rng, mats)


## Lajes desencontradas com a face de cima em `at.y`.
static func pave(root: Node3D, size: Vector2, at: Vector3, rng: RandomNumberGenerator, mats: Array) -> void:
	var rows := maxi(2, roundi(size.y / 0.85))
	var deep := size.y / rows
	for row in rows:
		var x := -size.x * 0.5
		while x < size.x * 0.5 - 0.01:
			var wide := snappedf(rng.randf_range(0.65, 1.25), 0.05)
			if size.x * 0.5 - x - wide < 0.45:
				wide = size.x * 0.5 - x
			Craft.block(root, mats[rng.randi() % mats.size()], Vector3(wide - 0.035, 0.14, deep - 0.035), at + Vector3(x + wide * 0.5, -0.07 - float(rng.randi() % 3) * 0.006, -size.y * 0.5 + (row + 0.5) * deep), Vector3.ZERO, 0.035)
			x += wide


## Almofadas de musgo achatadas na beirada de cima de um maciço.
static func moss(root: Node3D, size: Vector3, base: Vector3, rng: RandomNumberGenerator, count: int) -> void:
	for i in count:
		var u := rng.randf_range(-0.46, 0.46)
		var way := 1.0 if rng.randf() < 0.5 else -1.0
		var at := Vector3(u * size.x, size.y - 0.02, way * (size.z * 0.5 - 0.10)) if i % 2 == 0 else Vector3(way * (size.x * 0.5 - 0.10), size.y - 0.02, u * size.z)
		Craft.ball(root, Craft.mat("", MOSS[rng.randi() % 3]), base + at, 0.24, Vector3(rng.randf_range(0.35, 0.95), 0.16, rng.randf_range(0.3, 0.7)))


## Ponte do rio, ao longo de X. Origem no nível da água; tábuas com topo em `deck`.
## O tabuleiro é plano porque a carroça, os bichos e os heróis andam por ele.
static func bridge(root: Node3D, length: float, half: float, deck: float, bed: float, rng: RandomNumberGenerator) -> void:
	var beam := Craft.mat("wood", BEAM)
	var rope := Craft.mat("cloth", "#b79a68")
	var iron := Craft.mat("iron", "#3a3733")
	var mats := stones()
	# Forro escuro logo acima da água: sem ele a espuma aparece entre as tábuas.
	Craft.block(root, Craft.mat("wood", "#3a291e"), Vector3(length - 0.1, 0.3, half * 2.0 - 0.1), Vector3(0, deck - 0.022 - 0.15, 0), Vector3.ZERO, 0.01)
	var x := -length * 0.5
	while x < length * 0.5 - 0.01:
		var wide := snappedf(rng.randf_range(0.30, 0.52), 0.02)
		if length * 0.5 - x - wide < 0.24:
			wide = length * 0.5 - x
		var reach := half * 2.0 + snappedf(rng.randf_range(-0.08, 0.16), 0.04)
		var at := Vector3(x + wide * 0.5, deck - 0.05 - float(rng.randi() % 3) * 0.004, rng.randf_range(-0.03, 0.03))
		Craft.block(root, Craft.mat("wood", PLANKS[rng.randi() % 4]), Vector3(wide - 0.025, 0.10, reach), at, Vector3(0, rng.randf_range(-0.5, 0.5), 0), 0.022)
		for s: float in [-1.0, 1.0]:
			Craft.ball(root, iron, Vector3(at.x, deck + 0.002, s * (half - 0.30)), 0.024, Vector3(1, 0.4, 1))
		x += wide
	var inner := length * 0.5 - 0.62      # os corrimãos param nos pilares de pedra
	var top := func(px: float) -> float:
		return deck + 0.86 + 0.20 * (1.0 - pow(px / inner, 2.0))
	for s: float in [-1.0, 1.0]:
		var z := s * half
		Craft.tube(root, beam, [Vector3(-length * 0.5 + 0.3, deck - 0.16, z), Vector3(0, deck - 0.15, z), Vector3(length * 0.5 - 0.3, deck - 0.16, z)], 0.13, 8)
		var hand: Array = []
		var low: Array = []
		for i in 13:
			var px := lerpf(-inner, inner, i / 12.0)
			hand.append(Vector3(px, top.call(px), z))
			low.append(Vector3(px, float(top.call(px)) - 0.42, z))
		Craft.tube(root, Craft.mat("wood", PLANKS[1]), hand, 0.075, 8)
		Craft.tube(root, Craft.mat("wood", PLANKS[3]), low, 0.045, 6)
		for k in 4:
			var px := lerpf(-3.45, 3.45, k / 3.0)
			var high: float = float(top.call(px)) + 0.13
			var water := k == 1 or k == 2
			Craft.tube(root, beam, [Vector3(px, bed if water else deck - 0.3, z), Vector3(px, high, z)], [0.13, 0.10], 8)
			Craft.lathe(root, beam, [Vector2(0.0, 0.0), Vector2(0.13, 0.0), Vector2(0.12, 0.05), Vector2(0.0, 0.10)], Vector3(px, high, z), 8)
			for c in 3:      # amarração de corda no corrimão
				Craft.tube(root, rope, Craft.circle_points(Vector3(px, float(top.call(px)) - 0.06 + c * 0.045, z), 0.125, 0.0, TAU, 10), 0.024, 4)
			if water:      # mão-francesa sob o tabuleiro
				for way: float in [-1.0, 1.0]:
					Craft.tube(root, beam, [Vector3(px, -0.95, z), Vector3(px + way * 0.8, deck - 0.2, z)], 0.07, 6)
	for px: float in [-1.15, 1.15]:
		Craft.tube(root, beam, [Vector3(px, -0.55, -half), Vector3(px, -0.55, half)], 0.09, 7)
	# Pilares de pedra nas quatro cabeceiras, com chapéu e musgo.
	for sx: float in [-1.0, 1.0]:
		for s: float in [-1.0, 1.0]:
			var foot := pier(sx, s, length, half)
			masonry(root, Vector3(0.62, 1.55, 0.62), foot - Vector3(0, 0.45, 0), rng, mats, 0.31, false)
			Craft.block(root, mats[2], Vector3(0.76, 0.13, 0.76), foot + Vector3(0, 1.16, 0), Vector3(0, rng.randf_range(-3, 3), 0), 0.04)
			Craft.block(root, mats[0], Vector3(0.50, 0.12, 0.50), foot + Vector3(0, 1.27, 0), Vector3(0, rng.randf_range(-6, 6), 0), 0.05)
			Craft.ball(root, Craft.mat("", MOSS[rng.randi() % 3]), foot + Vector3(-0.2 * sx, 1.22, 0.2), 0.2, Vector3(1.0, 0.25, 0.8))


## Centro do pé de cada pilar: a face de dentro fica rente ao guarda-corpo.
static func pier(sx: float, sz: float, length: float, half: float) -> Vector3:
	return Vector3(sx * (length * 0.5 - 0.31), 0, sz * (half + 0.14))


## Subida de madeira: +Z é o pé, -Z encosta no alto. `rail` é o lado do corrimão de corda.
static func ramp(root: Node3D, width: float, height: float, length: float, rail: float, rng: RandomNumberGenerator) -> void:
	var beam := Craft.mat("wood", BEAM)
	var angle := rad_to_deg(atan2(height, length))
	var slope := Vector2(length, height).length()
	var on := func(d: float, x: float, lift: float) -> Vector3:      # d: metros a partir do pé
		var t := d / slope
		var up := Vector3(0, length, height).normalized()
		return Vector3(x, height * t, length * (0.5 - t)) + up * lift
	var d := 0.0
	var i := 0
	while d < slope - 0.01:
		var wide := snappedf(rng.randf_range(0.26, 0.40), 0.02)
		if slope - d - wide < 0.2:
			wide = slope - d
		var reach := width + snappedf(rng.randf_range(-0.04, 0.16), 0.04)
		Craft.block(root, Craft.mat("wood", PLANKS[rng.randi() % 4]), Vector3(reach, 0.09, wide - 0.02), on.call(d + wide * 0.5, rng.randf_range(-0.03, 0.03), -0.05), Vector3(angle, rng.randf_range(-0.7, 0.7), 0), 0.02)
		if i % 2 == 1:      # sarrafo que firma o pé: o degrau da subida
			Craft.block(root, beam, Vector3(width - 0.3, 0.05, 0.08), on.call(d + wide * 0.5, 0.0, 0.015), Vector3(angle, 0, 0), 0.015)
		d += wide
		i += 1
	for s: float in [-1.0, 1.0]:
		var x := s * (width * 0.5 - 0.12)
		Craft.tube(root, beam, [on.call(0.15, x, -0.18), on.call(slope - 0.1, x, -0.18)], 0.10, 8)
		var last := Vector3.ZERO
		for t: float in [0.30, 0.62, 0.95]:
			var head: Vector3 = on.call(slope * t, x, -0.2)
			var foot := Vector3(x, -0.25, head.z)
			Craft.tube(root, beam, [foot, head], [0.12, 0.10], 8)
			if last != Vector3.ZERO:
				Craft.tube(root, beam, [Vector3(x, 0.25, last.z), head - Vector3(0, 0.25, 0)], 0.055, 6)
			last = foot
	for t: float in [0.62, 0.95]:
		var z := length * (0.5 - t)
		Craft.tube(root, beam, [Vector3(-width * 0.5 + 0.1, height * t * 0.55, z), Vector3(width * 0.5 - 0.1, height * t * 0.55, z)], 0.07, 6)
	# Corrimão de corda, só no lado de lá para não tapar o herói.
	var tips: Array = []
	for t: float in [0.04, 0.34, 0.65, 0.97]:
		var at := Vector3(rail * (width * 0.5 + 0.12), height * t, length * (0.5 - t))
		Craft.tube(root, beam, [at - Vector3(0, 0.25, 0), at + Vector3(0, 1.02, 0)], [0.075, 0.06], 7)
		tips.append(at + Vector3(0, 0.92, 0))
	for k in tips.size() - 1:
		var sag: Vector3 = (tips[k] + tips[k + 1]) * 0.5 - Vector3(0, 0.22, 0)
		Craft.tube(root, Craft.mat("cloth", "#b79a68"), Craft.arc_points(tips[k], sag, tips[k + 1], 8), 0.032, 6)
