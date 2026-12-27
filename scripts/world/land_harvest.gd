extends RefCounted
## O que se colhe na neve e no deserto: os mesmos materiais do Ermo, com a cara de cada lugar.
## Nomes fixos (a rede e o salvamento usam o nome) e sorteio próprio. Mundo novo: escreva aqui a
## função dele e ponha em tests/land_harvest_smoke.gd.
const ResourceNode = preload("res://scripts/world/resource_node.gd")
const Art = preload("res://scripts/world/desert_mesh.gd")
const Goods = preload("res://scripts/world/desert_goods.gd")
const Ores = preload("res://scripts/world/ore_visuals.gd")
const Desert = preload("res://scripts/world/desert_map.gd")
const Snow = preload("res://scripts/world/snow_map.gd")
const Far = preload("res://scripts/world/desert_far.gd")
const Kit = preload("res://scripts/world/snow_kit.gd")
const SEEN := 85.0
## Bicho não nasce dentro de pedra: distância do ponto onde ele aparece.
const LAIR := 4.0
static var _shapes := {}      # nome da malha -> [cheia, resto]


static func _mesh(title: String, make: Callable) -> Mesh:
	if not _shapes.has(title):
		var art := Art.new()
		make.call(art)
		var holder := Node3D.new()
		_shapes[title] = art.finish(holder, title).mesh
		holder.free()
	return _shapes[title]


## Um ponto de colheita: `parts` são as malhas que somem; `bare` é o que fica em pé depois.
static func _put(land: Node3D, title: String, kind: String, at: Vector3, turn: float, size: float, parts: Array, bare: Mesh, mat: Material, body: Vector2, hits: int, label := "") -> void:
	var node := ResourceNode.new()
	node.name = title
	node.position = at
	node.rotation.y = turn
	land.add_child(node)
	var shape := CylinderShape3D.new()
	shape.radius = body.x * size
	shape.height = body.y * size
	node.setup(kind, bare, mat, shape, Vector3(0, shape.height * .5 - .1, 0), hits)
	node.interaction_label = label
	var visual := node.get_node("Visual") as Node3D
	visual.scale = Vector3.ONE * size
	node.remains_scale = size
	for mesh: Mesh in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		visual.add_child(mi)
	for mi: Node in visual.get_children():
		(mi as MeshInstance3D).visibility_range_end = SEEN


static func _lairs(at: Vector2) -> bool:
	for row: Dictionary in ResourceNode.GameData.WILD_ENCOUNTERS:
		if Vector2(row["pos"].x, row["pos"].z).distance_to(at) < LAIR:
			return true
	return false


static func _ore(land: Node3D, title: String, kind: String, at: Vector3, i: int) -> void:
	var node := ResourceNode.new()
	node.name = title
	node.position = at
	land.add_child(node)
	var shape := SphereShape3D.new()
	shape.radius = .83
	node.setup(kind, null, null, shape, Vector3(0, .35, 0), 4)
	Ores.build(node.get_node("Visual") as Node3D, kind, i)


# --- Deserto ----------------------------------------------------------------------------
static func desert(land: Node3D, blocks: Array, mat: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 741209
	var put: Array[Vector2] = []
	var free := func(p: Vector2, gap: float) -> bool:
		if absf(p.x) > Desert.PLAY.x - 3. or absf(p.y) > Desert.PLAY.y - 3. or not Far.roomy(p, 1.5 + gap, .001) or p.distance_to(Desert.ZAHRA) < 28.:
			return false
		for b: Vector3 in blocks:
			if Vector2(b.x, b.y).distance_to(p) < b.z + gap + .6:
				return false
		if _lairs(p + Desert.CENTER):
			return false
		for q in put:
			if q.distance_to(p) < 5.5:
				return false
		return true
	var pos := func(p: Vector2) -> Vector3: return Vector3(p.x, Desert.height_at(p.x + Desert.CENTER.x, p.y), p.y)
	for spec: Array in [["Acacia", 46, 1.], ["Sandstone", 40, 1.2], ["PricklyPear", 36, 1.1], ["Aloe", 28, .7]]:
		var n := 0
		for tries in 6000:
			if n >= int(spec[1]):
				break
			var p := Vector2(rng.randf_range(-Desert.PLAY.x, Desert.PLAY.x), rng.randf_range(-Desert.PLAY.y, Desert.PLAY.y))
			if not free.call(p, spec[2]):
				continue
			put.append(p)
			var turn := rng.randf() * TAU
			var size := rng.randf_range(.85, 1.2)
			var v := n % 3
			var title := "%s_%02d" % [spec[0], n]
			match str(spec[0]):
				"Acacia":
					_put(land, title, "wood", pos.call(p), turn, size, [_mesh("acacia%d" % v, _acacia.bind(v))], null, mat, Vector2(.30, 2.6), 4, "Cortar acácia / Chop acacia")
				"Sandstone":
					_put(land, title, "stone", pos.call(p), turn, size, [_mesh("arenito%d" % v, _sandstone.bind(v))], null, mat, Vector2(.86, 1.5), 4, "Quebrar arenito / Break sandstone")
				"PricklyPear":
					_put(land, title, "fruit", pos.call(p), turn, size, [_mesh("figo%d" % v, _pear.bind(v, true))], _mesh("palma%d" % v, _pear.bind(v, false)), mat, Vector2(.52, 1.3), 1, "Colher figos-da-índia / Pick prickly pears")
				"Aloe":
					_put(land, title, "fiber", pos.call(p), turn, size, [_mesh("babosa%d" % v, _aloe.bind(v))], null, mat, Vector2(.34, .6), 2, "Cortar fibra de babosa / Cut aloe fiber")
			n += 1
	# Cogumelos: só na sombra, encostados ao norte das pedras grandes.
	var n := 0
	for tries in 2000:
		if n >= 22 or blocks.is_empty():
			break
		var b: Vector3 = blocks[rng.randi() % blocks.size()]
		if b.z < 2.:
			continue
		var p := Vector2(b.x, b.y) + Vector2.from_angle(rng.randf_range(-PI, 0.) * .8 - .3) * (b.z + 1.1)
		if not free.call(p, .1):
			continue
		put.append(p)
		_put(land, "SandMushrooms_%02d" % n, "mushroom", pos.call(p), rng.randf() * TAU, rng.randf_range(.9, 1.2), [_mesh("cogumeloareia%d" % (n % 3), _mushrooms.bind(n % 3, ["e8a55a", "c9743a", "fbe6bd"]))], null, mat, Vector2(.14, .3), 1)
		n += 1
	for i in 4:
		_ore(land, "ShipIron%d" % i, "iron", pos.call(Desert.SHIPS + Vector2(-13.5 + i * 3.4, -14.5 + sin(i * 2.) * .9)), i)
		_ore(land, "GlassCrystal%d" % i, "crystal", pos.call(Desert.GLASS + Vector2.from_angle(.35 + i * 1.57) * 17.2), i)


static func _acacia(a: Art, v: int) -> void:
	var bend := [.30, -.22, .12][v] as float
	var fork := Vector3(bend, 1.35, .1)
	a.rod(Vector3(0, -.3, 0), Vector3(bend * .5, .7, 0), .25, .19, "7a4a30")
	a.rod(Vector3(bend * .5, .7, 0), fork, .19, .17, "8a5638")
	for i in 4:
		var t := i * 1.7 + v
		a.rod(Vector3(0, .12, 0), Vector3(cos(t) * .46, -.12, sin(t) * .46), .11, .04, "6b3f2a", 5)
	for i in 4 + v % 2:
		var t := TAU * i / (4. + v % 2) + v * .7
		var tip := fork + Vector3(cos(t) * (1.0 + .2 * (i % 2)), 1.15 + .28 * (i % 3), sin(t) * (1.0 + .2 * (i % 2)))
		var mid := fork.lerp(tip, .5) + Vector3(0, -.12, 0)
		a.rod(fork, mid, .13, .09, "8a5638", 6)
		a.rod(mid, tip, .09, .05, "9c6544", 5)
		# copa chata de guarda-sol: ramos de folha miúda abertos em volta da ponta
		for k in 15:
			var u := k * 2.399
			var far := .22 + .82 * sqrt(k / 15.)
			var o := tip + Vector3(cos(u) * far, .16 - far * .20 + .05 * sin(k * 3.), sin(u) * far)
			var way := Vector3(cos(u), .22, sin(u)) * .52
			var side := Vector3(-sin(u), 0, cos(u)) * .22
			var hex: String = ["7f9440", "95a84c", "6a8038", "aebb5c"][(k + i) % 4]
			a.quad(o - way * .35, o + side, o + way, o - side, hex)
			a.quad(o - way * .3 + Vector3.UP * .10, o + side * .8 + Vector3.UP * .13, o + way * .7 + Vector3.UP * .08, o - side * .8 + Vector3.UP * .13, "a4b456" if k % 2 else "8a9e46")


static func _sandstone(a: Art, v: int) -> void:
	var tone := ["a44a2d", "c36537", "e88949", "ffc579"]
	for i in 3:
		var at: Vector3 = [Vector3.ZERO, Vector3(.72, -.05, .30), Vector3(-.52, -.08, .55)][i]
		var r: float = [.78, .46, .36][i] * (1. + .1 * v)
		var y := -.25
		for j in 4:
			var h: float = [.42, .34, .30, .18][j] * (1.15 if i == 0 else .62)
			a.taper(at + Vector3(.03 * j * (v - 1), y, .02 * j), Vector2(r, r * .85) * [1., .97, .86, .70][j], Vector2(r, r * .85) * [1.02, .90, .74, .46][j], h, tone[j], 6 + v, i * 1.1 + v + j * .06)
			y += h


static func _pear(a: Art, v: int, fruit: bool) -> void:
	var pads := [[Vector3(0, .36, 0), .42, .2], [Vector3(.36, .86, .06), .34, -.5], [Vector3(-.34, .84, -.04), .36, .55], [Vector3(.06, 1.02, .16), .30, .05],
		[Vector3(.62, 1.24, .02), .25, -.75], [Vector3(-.56, 1.24, .06), .26, .7], [Vector3(-.10, 1.42, .10), .24, .25]]
	for i in pads.size() - v % 2:
		var c: Vector3 = pads[i][0]
		var r: float = pads[i][1]
		var rot := Basis(Vector3.UP, i * .5 + v * .4) * Basis(Vector3.BACK, pads[i][2])
		if fruit:
			pass
		else:
			a.gem(c, Vector3(r * .82, r, r * .24), ["4f8f55", "5fa05c", "458250"][i % 3], 9, rot)
			for k in 7:      # espinhos em estrela
				var o := c + rot * Vector3(sin(k * 2.1) * r * .5, cos(k * 1.7) * r * .6, r * .20)
				a.rod(o, o + rot * Vector3(.02, .03, .10), .012, .002, "f3e6c4", 3)
		if i > 2:
			for k in 3:
				var t := (k - 1) * .55
				var base := c + rot * Vector3(sin(t) * r * .80, cos(t) * r * .96, 0)
				var way := rot * Basis(Vector3.BACK, -t)
				if fruit:      # figo-da-índia: ovalado, com a coroa afundada
					Goods.lathe(a, base, [Vector2(.035, 0), Vector2(.085, .06), Vector2(.095, .13), Vector2(.075, .20), Vector2(.045, .20), Vector2(0, .17)], ["a8233f", ["c9304a", "d8475a"], "e8604f", "8a1c34", "f0a04a"], 7, way)
				elif k == 1:      # a flor que sobra
					for q in 6:
						var d := way * Vector3(cos(q * TAU / 6.), .55, sin(q * TAU / 6.)) * .11
						a.tri(base, base + d + d.cross(way.y) * .35, base + d - d.cross(way.y) * .35, "ffd24a")


static func _aloe(a: Art, v: int) -> void:
	for i in 17:
		var t := i * 2.399 + v
		var ring := i / 17.
		var out := Vector3(cos(t), 0, sin(t))
		var side := Vector3(-sin(t), 0, cos(t)) * lerpf(.085, .05, ring)
		var long := lerpf(.72, .50, ring)
		var lift := lerpf(.35, 1.3, ring)
		var p := out * .06
		var mid := p + (out + Vector3.UP * lift).normalized() * long * .55
		var tip := mid + (out * .8 + Vector3.UP * (lift + .5)).normalized() * long * .5
		var hex: String = ["5f9e74", "74b283", "4d8a68"][i % 3]
		var fold := Vector3.UP * .035 - out * .03
		a.quad(p - side, p - fold, mid - fold, mid - side * .8, hex)
		a.quad(p - fold, p + side, mid + side * .8, mid - fold, "86c092")
		a.tri(mid - side * .8, mid - fold, tip, hex)
		a.tri(mid - fold, mid + side * .8, tip, "86c092")
	if v != 1:      # haste com a espiga de flores em sino
		a.rod(Vector3.ZERO, Vector3(.05, 1.02, 0), .022, .016, "8a7a4a", 5)
		for i in 14:
			var t := i * 2.399
			var o := Vector3(.04, .66 + i * .028, 0)
			var d := Vector3(cos(t), -.55, sin(t)) * (.12 - i * .005)
			a.rod(o, o + d, .014, .024, "f2663a" if i < 9 else "f9b04a", 5)


static func _mushrooms(a: Art, v: int, tone: Array) -> void:
	for i in 4 + v:
		var t := i * 2.2 + v
		var far := .0 if i == 0 else .20 + .07 * i
		var at := Vector3(cos(t) * far, 0, sin(t) * far)
		var h := .34 - .045 * i
		var r := .19 - .022 * i
		var lean := Basis(Vector3(sin(t), 0, -cos(t)), .0 if i == 0 else .16)
		Goods.lathe(a, at - Vector3.UP * .05, [Vector2(r * .42, 0), Vector2(r * .30, h * .35), Vector2(r * .27, h)], [tone[2]], 7, lean)
		var top := at + lean.y * (h - .05)
		Goods.lathe(a, top, [Vector2(r * .27, -.005), Vector2(r * .98, -r * .10), Vector2(r * 1.04, r * .06), Vector2(r * .82, r * .42), Vector2(r * .42, r * .66), Vector2(0, r * .72)],
			[[tone[2], Color(tone[2]).darkened(.18).to_html(false)], tone[1], tone[1], tone[0], tone[0]], 10, lean)
		for k in 5:      # verrugas claras no chapéu
			var u := k * 2.5 + i
			var o := top + lean * Vector3(cos(u) * r * .55, r * .60, sin(u) * r * .55)
			a.box(o, Vector3(r * .20, r * .07, r * .17), tone[2], u)


# --- Neve -------------------------------------------------------------------------------
static func snow(land: Node3D, wilds: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 860417
	var mat := Kit.mat("#ffffff", .10, 0., .04, .05)
	var stone := Kit.mat("#ffffff", .25)
	var put: Array[Vector2] = []
	var solid: Array[Vector3] = []      # placas e cristais de gelo, que não se colhem
	for body: Node in land.find_children("*", "StaticBody3D", true, false):
		if str(body.get_parent().name) in ["SnowWilds", "SnowFrost"]:
			for col: Node in body.get_children():
				var c := col as CollisionShape3D
				solid.append(Vector3(c.position.x, c.position.z, (c.shape as CylinderShape3D).radius + 1.0))
	for spec: Array in [["SnowBerries", 36], ["FrostMushrooms", 32], ["CottonGrass", 28], ["SnowCopper", 4], ["SnowIron", 5]]:
		var n := 0
		for tries in 9000:
			if n >= int(spec[1]):
				break
			var p := Vector2(rng.randf_range(-122, 122), rng.randf_range(-142, 142))
			if not bool(land.call("_open", p, 1.6)):
				continue
			var at := Snow.world(p)
			if spec[0] in ["SnowCopper", "SnowIron"] and p.y > -40.:      # minério fica perto dos Picos
				continue
			if _lairs(Vector2(at.x, at.z)) or solid.any(func(s: Vector3) -> bool: return Vector2(at.x - s.x, at.z - s.y).length() < s.z):
				continue
			if wilds != null and bool(wilds.call("wild_within", at, 2.6)):
				continue
			if put.any(func(q: Vector2) -> bool: return q.distance_to(p) < 6.) or land.BUILT.any(func(b: Vector3) -> bool: return Vector2(at.x - b.x, at.z - b.z).length() < b.y + 1.5):
				continue
			put.append(p)
			var v := n % 3
			var turn := rng.randf() * TAU
			var size := rng.randf_range(.9, 1.2)
			var title := "%s_%02d" % [spec[0], n]
			at.y += .8 * Snow.depth_at(at.x, at.z) - .04
			match str(spec[0]):
				"SnowBerries":
					_put(land, title, "fruit", at, turn, size, [_mesh("baga%d" % v, _berries.bind(v, true))], _mesh("galho%d" % v, _berries.bind(v, false)), mat, Vector2(.36, 1.1), 1, "Colher bagas de inverno / Pick winterberries")
				"FrostMushrooms":
					_put(land, title, "mushroom", at, turn, size, [_mesh("cogumelogelo%d" % v, _mushrooms.bind(v, ["7fb4e8", "4d7fc4", "eef6ff"]))], null, mat, Vector2(.14, .3), 1)
				"CottonGrass":
					_put(land, title, "fiber", at, turn, size, [_mesh("algodao%d" % v, _cotton.bind(v))], null, mat, Vector2(.22, .9), 2, "Recolher fibra de capim-algodão / Gather cotton grass fiber")
				_:
					_ore(land, title, "copper" if spec[0] == "SnowCopper" else "iron", at, n)
			n += 1


static func _berries(a: Art, v: int, fruit: bool) -> void:
	for i in 7:
		var t := i * 2.399 + v
		var out := Vector3(cos(t), 0, sin(t))
		var root := out * .08
		var knee := root + out * (.20 + .03 * (i % 3)) + Vector3.UP * (.52 + .08 * (i % 2))
		var tip := knee + out * (.24 + .05 * (i % 2)) + Vector3.UP * (.40 - .05 * (i % 3))
		if not fruit:
			a.rod(root - Vector3.UP * .15, knee, .032, .024, "5a3f3c", 5)
			a.rod(knee, tip, .024, .012, "6b4b46", 5)
			for k in 7:
				var o := knee.lerp(tip, k / 6.5)
				var u := t + k * 2.1
				var d := Vector3(cos(u), .35, sin(u)) * .19
				var side := d.cross(Vector3.UP).normalized() * .055
				a.quad(o, o + d * .5 + side, o + d, o + d * .5 - side, ["3f7a5a", "5a9470", "e4f0f4"][k % 3])
		else:
			for k in 6:      # cachinhos: cabinho, baga em gota e o cálice em estrela
				var o := knee.lerp(tip, .15 + k * .16)
				var u := t + k * 2.6
				var hang := o + Vector3(cos(u), -.35, sin(u)) * .10
				a.rod(o, hang, .008, .008, "6b4b46", 3)
				Goods.lathe(a, hang - Vector3.UP * .075, [Vector2(0, 0), Vector2(.034, .014), Vector2(.044, .042), Vector2(.026, .074), Vector2(0, .080)], ["8f1428", ["c81f38", "e0384a"], "e0384a", "8f1428"], 7)
				for q in 4:
					var d := Vector3(cos(q * PI / 2 + u), 0, sin(q * PI / 2 + u)) * .035
					var tipdown := hang - Vector3.UP * .078
					a.tri(tipdown, tipdown + d + d.cross(Vector3.UP) * .3, tipdown + d - d.cross(Vector3.UP) * .3, "3a1a20")


static func _cotton(a: Art, v: int) -> void:
	for i in 26:
		var t := i * 2.399 + v
		var out := Vector3(cos(t), 0, sin(t))
		var far := .05 + .16 * sqrt(i / 26.)
		var h := 1.05 - .28 * (i % 4) / 3. - far * .6
		var root := out * far
		var tip := root + out * (.10 + far * .7) + Vector3.UP * h
		var side := Vector3(-sin(t), 0, cos(t)) * .024
		var mid := root.lerp(tip, .55) + Vector3.UP * .05
		var hex: String = ["9fb8a8", "7f9e94", "c4d6d0"][i % 3]
		a.quad(root - side, root + side, mid + side * .8, mid - side * .8, hex)
		a.tri(mid - side * .8, mid + side * .8, tip, hex)
		if i % 3 == 0:      # pluma de algodão: fios abertos pendendo da ponta
			for k in 9:
				var u := k * 2.399
				var d := Vector3(cos(u) * .10, -.06 - .012 * k, sin(u) * .10)
				var w := Vector3(-sin(u), 0, cos(u)) * .028
				a.quad(tip + Vector3.UP * .05, tip + d * .55 + w + Vector3.UP * .04, tip + d, tip + d * .55 - w + Vector3.UP * .04, "ffffff" if k % 2 else "e6eef6")
