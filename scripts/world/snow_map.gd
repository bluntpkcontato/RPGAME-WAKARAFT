extends RefCounted
## Terras Nevadas (Capítulo II): relevo, gelo, água, trilhas e lugares. Só números e
## contas; quem monta o cenário é snow_lands.gd. É um mapa à parte, bem ao norte do Ermo
## (z < EDGE_Z), alcançado pela Passagem Gélida. Posições abaixo são locais: some CENTER.

const CENTER := Vector2(0.0, -860.0)
const HALF := Vector2(160.0, 180.0)      # terreno desenhado
const PLAY := Vector2(130.0, 151.0)      # até onde dá para andar
const EDGE_Z := -600.0
const CELL := 2.0
const W := 161
const D := 181
const ICE_Y := 0.35
const WATER_Y := 0.046
const FAR := 40.0

const ENTRY := Vector2(9.0, 142.0)       # onde o herói chega (pátio em frente ao Portão do Degelo)
const GATE := Vector2(4.0, 137.0)        # boca do Portão do Degelo, voltada para o sudeste (câmera)
const VILLAGE := Vector2(-72, 22)
## Fileira dos ofícios, do lado sul da praça e virada para a fogueira: x, z e giro.
const SMITHY := Vector3(-78.0, 35.4, PI - 0.35)
const CHEST := Vector3(-73.4, 34.6, PI - 0.1)
const POTIONS := Vector3(-68.8, 34.2, PI + 0.2)
const MURAL := Vector2(-104, -4)
const RUIN := Vector2(80, -28)
const TOWER := Vector2(58, -94)
const CRYSTALS := Vector2(2, -120)
const CASTLE := Vector2(-52, 100)
const CABIN := Vector2(102, 10)
const SANCTUARY := Vector2(-58, -104)
const CAMP := Vector2(38, 98)
const DOCK := Vector2(72, 66)
const ALTAR := Vector2(34, -128)       # boca da masmorra de gelo (cave_maps.gd, "altar")
const LAKE := Vector2(8, 30)
const LAKE_R := Vector2(36, 24)
const BAY := Vector2(97, 60)
const BAY_R := Vector2(24, 19)
const RIVER := [Vector2(8, 16), Vector2(2, -14), Vector2(-7, -42), Vector2(-4, -70)]

## Lugares aplainados: centro, raio plano, raio da borda, altura.
const SITES := [
	[ENTRY, 16.0, 28.0, 1.6], [GATE, 15.0, 26.0, 1.6], [VILLAGE, 25.0, 38.0, 2.4], [Vector2(-97, 3), 9.0, 15.0, 2.4],
	[RUIN, 17.0, 28.0, 1.6], [TOWER, 13.0, 22.0, 7.4], [CRYSTALS, 16.0, 28.0, 7.4], [CASTLE, 15.0, 25.0, 1.5], [CABIN, 8.0, 16.0, 1.8],
	[SANCTUARY, 13.0, 22.0, 7.4], [CAMP, 11.0, 19.0, 1.5], [Vector2(69, 66), 5.0, 9.0, 1.1], [ALTAR, 10.0, 18.0, 7.4],
]
## Trilhas de neve pisada: x, altura, z.
const TRAILS := [
	[Vector3(9.0, 1.6, 142.0), Vector3(15.5, 1.6, 135.5), Vector3(14.0, 1.6, 124.0), Vector3(4, 1.6, 112), Vector3(-8, 1.5, 92), Vector3(-26, 1.6, 74), Vector3(-44, 2.0, 52), Vector3(-58, 2.4, 34), Vector3(-68, 2.4, 25)],
	[Vector3(-76, 2.4, 22), Vector3(-87, 2.4, 22), Vector3(-95, 2.4, 14), Vector3(-97, 2.4, 3)],
	[Vector3(-70, 2.4, 14), Vector3(-62, 2.4, -14), Vector3(-56, 3.0, -44), Vector3(-52, 4.9, -66), Vector3(-46, 7.3, -90), Vector3(-28, 7.4, -108), Vector3(-6, 7.4, -116)],
	[Vector3(-8, 1.5, 92), Vector3(18, 1.4, 82), Vector3(44, 1.4, 76), Vector3(60, 1.4, 60), Vector3(61, 1.6, 34), Vector3(66, 1.6, 6), Vector3(75, 1.6, -18)],
	[Vector3(78, 1.6, -38), Vector3(74, 3.4, -58), Vector3(66, 6.2, -78), Vector3(58, 7.4, -88), Vector3(36, 7.4, -108), Vector3(12, 7.4, -118)],
	[Vector3(-8, 1.5, 92), Vector3(-26, 1.5, 99), Vector3(-42, 1.5, 101)],
	[Vector3(62, 1.6, 22), Vector3(82, 1.6, 15), Vector3(95, 1.8, 12)],
	[Vector3(-46, 7.3, -90), Vector3(-51, 7.4, -97)],
	[Vector3(44, 1.4, 76), Vector3(41, 1.5, 88)],
	[Vector3(60, 1.4, 60), Vector3(69, 1.1, 65)],
	[Vector3(36, 7.4, -108), Vector3(40, 7.4, -116), Vector3(39, 7.4, -122.5)],
]

## Nomes no mapa: posição no mundo.
const PLACES := {
	"Portão do Degelo / Thaw Gate": Vector3(4.0, 1.6, -723.0),
	"Vila Galhada / Antler Village": Vector3(-72, 2.4, -838),
	"Paredão do Cervo / Stag Wall": Vector3(-97, 2.4, -857),
	"Lago Espelhado / Mirror Lake": Vector3(8, 0.35, -830),
	"Enseada Turquesa / Turquoise Cove": Vector3(76, 0.8, -800),
	"Cais do Gelo / Ice Harbor": Vector3(74, 0.9, -794),
	"Acampamento dos Batedores / Scout Camp": Vector3(38, 1.5, -762),
	"Forte Caído / Fallen Keep": Vector3(-46, 1.5, -759),
	"Arco Partido / Broken Arch": Vector3(76, 1.6, -878),
	"Cabana Soterrada / Buried Cabin": Vector3(96, 1.8, -848),
	"Santuário da Aurora / Aurora Sanctuary": Vector3(-58, 7.4, -964),
	"Torre da Lanterna / Lantern Tower": Vector3(56, 7.4, -946),
	"Picos de Gelo / Ice Peaks": Vector3(0, 7.4, -976),
	"Altar do Inverno / Winter Altar": Vector3(34, 7.4, -988),
}

static var _h := PackedFloat32Array()
static var _trail := PackedFloat32Array()
static var _ice := PackedFloat32Array()
static var _deep := PackedFloat32Array()
static var _low: FastNoiseLite
static var _mid: FastNoiseLite
static var _crag: FastNoiseLite


## Nível dos bichos comuns: vale o do lugar mais perto. Sobe do portão ao planalto; Yeti (18) e
## Dragão de Gelo (19) têm nível próprio em game_data.gd.
const LEVELS := [
	[GATE, 10], [Vector2(-8, 88), 10], [CAMP, 11], [CASTLE, 11], [Vector2(104, 112), 11], [VILLAGE, 12], [DOCK, 12], [LAKE, 13], [CABIN, 13],
	[MURAL, 13], [Vector2(-24, 0), 13], [RUIN, 14], [Vector2(20, -34), 14], [Vector2(-62, -30), 14],
	[Vector2(-58, -62), 15], [Vector2(72, -64), 15], [Vector2(28, -68), 15], [SANCTUARY, 16], [TOWER, 16], [CRYSTALS, 17], [ALTAR, 17],
	[Vector2(-14, -112), 17], [Vector2(32, -106), 17], [Vector2(88, -108), 17],
]


static func level_at(at: Vector3) -> int:
	var flat := Vector2(at.x, at.z) - CENTER
	var best := INF
	var level := 10
	for row: Array in LEVELS:
		var away := flat.distance_squared_to(row[0])
		if away < best:
			best = away
			level = int(row[1])
	return level


static func holds(z: float) -> bool:
	return z < EDGE_Z


static func in_play(flat: Vector2, margin := 0.0) -> bool:
	var l := (flat - CENTER).abs()
	return l.x < PLAY.x - margin and l.y < PLAY.y - margin


static func world(l: Vector2) -> Vector3:
	return Vector3(l.x + CENTER.x, height_at(l.x + CENTER.x, l.y + CENTER.y), l.y + CENTER.y)


## Chegada pela passagem e volta de quem cai (praça da vila).
static func arrival() -> Vector3:
	return world(ENTRY) + Vector3.UP * 0.1


static func rest_point() -> Vector3:
	return world(VILLAGE + Vector2(5, 7)) + Vector3.UP * 0.1


static func _noise(seed_value: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


static func _smooth(a: float, b: float, v: float) -> float:
	var t := clampf((v - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func ensure() -> void:
	if not _h.is_empty():
		return
	_low = _noise(311, 0.016, 2)
	_mid = _noise(77, 0.055, 2)
	_crag = _noise(904, 0.045, 3)
	var h := PackedFloat32Array()
	h.resize(W * D)
	_trail.resize(W * D)
	_ice.resize(W * D)
	var segs: Array = []
	for path: Array in TRAILS:
		for i in path.size() - 1:
			var a: Vector3 = path[i]
			var b: Vector3 = path[i + 1]
			segs.append([Vector2(a.x, a.z), Vector2(b.x, b.z), a.y, b.y, Rect2(a.x, a.z, 0, 0).expand(Vector2(b.x, b.z)).grow(14.0)])
	for iz in D:
		for ix in W:
			var p := Vector2(ix * CELL - HALF.x, iz * CELL - HALF.y)
			var near := FAR
			var weight := 0.0
			var sum := 0.0
			for s: Array in segs:
				if not (s[4] as Rect2).has_point(p):
					continue
				var ab: Vector2 = s[1] - s[0]
				var t := clampf((p - s[0]).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var d := p.distance_to(s[0] + ab * t)
				near = minf(near, d)
				var w := 1.0 - _smooth(2.6, 11.0, d)
				weight += w
				sum += w * lerpf(s[2], s[3], t)
			var i := iz * W + ix
			_trail[i] = near + _mid.get_noise_2d(p.x * 3.0, p.y * 3.0) * 0.7
			_ice[i] = ice_edge(p)
			h[i] = _compute(p, minf(weight, 1.0), sum / maxf(weight, 0.0001))
	_h = h
	_deep.resize(W * D)
	for i in W * D:
		_deep[i] = _depth(i, Vector2((i % W) * CELL - HALF.x, floorf(float(i) / W) * CELL - HALF.y))


## Distância (m) até a margem do gelo; negativa = em cima dele.
static func ice_edge(p: Vector2) -> float:
	var wob := _mid.get_noise_2d(p.x, p.y) * 3.4
	var lake := (((p - LAKE) / LAKE_R).length() - 1.0) * LAKE_R.y + wob
	var river := FAR
	for i in RIVER.size() - 1:
		river = minf(river, p.distance_to(Geometry2D.get_closest_point_to_segment(p, RIVER[i], RIVER[i + 1])))
	return minf(lake, river - 4.8 + wob * 0.35)


static func _bay_edge(p: Vector2) -> float:
	return (((p - BAY) / BAY_R).length() - 1.0) * BAY_R.y + _mid.get_noise_2d(p.x + 90.0, p.y) * 3.0


static func _compute(p: Vector2, road: float, road_y: float) -> float:
	# Dunas macias de neve.
	var low := _low.get_noise_2d(p.x, p.y) * 0.5 + 0.5
	var mid := _mid.get_noise_2d(p.x, p.y)
	var h := 1.1 + low * low * 4.6 + mid * 0.55
	# Planalto do norte, com paredão.
	var rim := -76.0 + sin(p.x * 0.075) * 5.0 + mid * 3.0
	h = lerpf(h, 7.0 + low * 1.8 + mid * 0.5, 1.0 - _smooth(rim - 3.0, rim + 2.0, p.y))
	# Morro atrás do Paredão do Cervo.
	var hill := p.distance_to(Vector2(-127, -27))
	h = maxf(h, lerpf(20.0, 0.0, _smooth(9.0, 31.0, hill)))
	# Cordilheira em volta: baixa ao sul e a leste, para não tapar a câmera.
	var out := maxf(absf(p.x) - 119.0, absf(p.y) - 138.0)
	if out > 0.0:
		var peak := 1.0 - absf(_crag.get_noise_2d(p.x, p.y)) * 1.7
		var tall := (9.0 + peak * 15.0) * lerpf(1.15, 0.5, maxf(_smooth(70.0, 125.0, p.x), _smooth(90.0, 145.0, p.y)))
		h = maxf(h, lerpf(h, tall, _smooth(0.0, 24.0, out)))
	h = lerpf(h, road_y, road)
	for site: Array in SITES:
		var d := p.distance_to(site[0])
		if d < float(site[2]):
			h = lerpf(h, site[3], 1.0 - _smooth(site[1], site[2], d))
	var ice := ice_edge(p)
	if ice < 9.0:
		h = lerpf(h, minf(h, ICE_Y + 0.75), 1.0 - _smooth(1.5, 9.0, ice))
		h = lerpf(h, ICE_Y, 1.0 - _smooth(-0.8, 1.4, ice))
	var bay := _bay_edge(p)
	if bay < 9.0:
		h = lerpf(h, minf(h, 0.75), 1.0 - _smooth(1.0, 9.0, bay))
		h = lerpf(h, -2.3, 1.0 - _smooth(-4.5, 0.6, bay))
	return h


static func _sample(grid: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x - CENTER.x + HALF.x) / CELL, 0.0, W - 1.0001)
	var fz := clampf((z - CENTER.y + HALF.y) / CELL, 0.0, D - 1.0001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * W + ix
	var a := grid[i]
	var c := grid[i + W + 1]
	# Mesma diagonal dos triângulos desenhados.
	if tx >= tz:
		var b := grid[i + 1]
		return a + (b - a) * tx + (c - b) * tz
	var e := grid[i + W]
	return a + (e - a) * tz + (c - e) * tx


static func height_at(x: float, z: float) -> float:
	ensure()
	return _sample(_h, x, z)


static func trail_at(x: float, z: float) -> float:
	ensure()
	return _sample(_trail, x, z)


## Neve fofa (m) por cima do chão: rala na praça e na trilha, até o joelho nas dunas.
static func depth_at(x: float, z: float) -> float:
	ensure()
	return _sample(_deep, x, z)


static func _depth(i: int, p: Vector2) -> float:
	var swell := _low.get_noise_2d(p.x * 2.3 + 400.0, p.y * 2.3) * 0.5 + 0.5
	var d := 0.16 + 0.46 * _smooth(0.40, 0.68, swell) + 0.05 * _mid.get_noise_2d(p.x * 2.0, p.y * 2.0)
	d *= _smooth(1.5, 3.6, _trail[i]) * _smooth(0.4, 3.4, _ice[i]) * _smooth(1.0, 4.5, _bay_edge(p))
	for site: Array in SITES:
		d *= lerpf(0.0, 1.0, _smooth(float(site[1]) * 0.55, float(site[1]) + 2.0, p.distance_to(site[0])))
	# Ladeira não segura neve fofa.
	var ix := i % W
	if ix > 0 and ix < W - 1 and i >= W and i < W * (D - 1):
		d *= 1.0 - _smooth(0.28, 0.55, Vector2(_h[i + 1] - _h[i - 1], _h[i + W] - _h[i - W]).length() / (CELL * 2.0))
	return maxf(d, 0.0)


## r altura, g fundura da neve, b trilha / 8, a gelo / 16 + 0,5 (como a COLOR do chão).
static func field_texture() -> ImageTexture:
	ensure()
	var data := PackedFloat32Array()
	data.resize(W * D * 4)
	for i in W * D:
		data[i * 4] = _h[i]
		data[i * 4 + 1] = _deep[i]
		data[i * 4 + 2] = clampf(_trail[i] / 8.0, 0.0, 1.0)
		data[i * 4 + 3] = clampf(_ice[i] / 16.0 + 0.5, 0.0, 1.0)
	return ImageTexture.create_from_image(Image.create_from_data(W, D, false, Image.FORMAT_RGBAF, data.to_byte_array()))


static func ice_at(x: float, z: float) -> float:
	ensure()
	return _sample(_ice, x, z)


static func water_at(at: Vector3) -> float:
	var p := Vector2(at.x, at.z) - CENTER
	if ((p - BAY) / (BAY_R + Vector2(7, 7))).length() < 1.0 and height_at(at.x, at.z) < WATER_Y:
		return WATER_Y
	return NAN


## Malha do chão em blocos e a colisão, com os mesmos triângulos.
## COLOR: r = distância da trilha / 8, g = margem do gelo / 16 + 0,5.
static func build_ground(parent: Node3D, material: Material, block := 40) -> void:
	ensure()
	var faces := PackedVector3Array()
	for z0 in range(0, D - 1, block):
		for x0 in range(0, W - 1, block):
			var w := mini(block, W - 1 - x0) + 1
			var d := mini(block, D - 1 - z0) + 1
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var c := PackedColorArray()
			var ix := PackedInt32Array()
			for z in d:
				for x in w:
					var gx := x0 + x
					var gz := z0 + z
					var i := gz * W + gx
					v.append(Vector3(gx * CELL - HALF.x + CENTER.x, _h[i], gz * CELL - HALF.y + CENTER.y))
					n.append(Vector3(_h[i - 1 if gx > 0 else i] - _h[i + 1 if gx < W - 1 else i], CELL * 2.0, _h[i - W if gz > 0 else i] - _h[i + W if gz < D - 1 else i]).normalized())
					c.append(Color(clampf(_trail[i] / 8.0, 0.0, 1.0), clampf(_ice[i] / 16.0 + 0.5, 0.0, 1.0), 0.0))
			for z in d - 1:
				for x in w - 1:
					var a := z * w + x
					for k: int in [a, a + 1, a + w + 1, a, a + w + 1, a + w]:
						ix.append(k)
						faces.append(v[k])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = v
			arrays[Mesh.ARRAY_NORMAL] = n
			arrays[Mesh.ARRAY_COLOR] = c
			arrays[Mesh.ARRAY_INDEX] = ix
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi := MeshInstance3D.new()
			mi.name = "SnowGround_%d_%d" % [x0, z0]
			mi.mesh = mesh
			mi.material_override = material
			parent.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "SnowGroundBody"
	body.collision_layer = 1
	body.collision_mask = 1
	WorldTerrain.mark_relief(body)
	var shape := CollisionShape3D.new()
	var tri := ConcavePolygonShape3D.new()
	tri.set_faces(faces)
	shape.shape = tri
	body.add_child(shape)
	# Limite invisível na cordilheira: corpo à parte, porque parede não é relevo.
	var edge := StaticBody3D.new()
	edge.name = "SnowEdgeBody"
	edge.collision_mask = 1
	for side: float in [-1.0, 1.0]:
		for wall: Array in [[Vector3(CENTER.x + side * (PLAY.x + 1.0), 30, CENTER.y), Vector3(2, 80, PLAY.y * 2.0 + 8.0)], [Vector3(CENTER.x, 30, CENTER.y + side * (PLAY.y + 1.0)), Vector3(PLAY.x * 2.0 + 8.0, 80, 2)]]:
			var box := CollisionShape3D.new()
			box.shape = BoxShape3D.new()
			(box.shape as BoxShape3D).size = wall[1]
			box.position = wall[0]
			edge.add_child(box)
	parent.add_child(body)
	parent.add_child(edge)
