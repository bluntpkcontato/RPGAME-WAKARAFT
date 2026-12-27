extends RefCounted
## Os seis lugares que ocupam os vazios do mapa: onde ficam, o relevo de cada um, as
## trilhas que levam até lá e onde o mato pode crescer. Só números e contas: quem monta
## os cenários é far_place_*.gd, e quem planta é wilds.gd (_scatter_far).

const MIST := Vector2(-165.0, -182.0)      # Bosque das Brumas, noroeste
const TOWER := Vector2(112.0, -187.0)      # Torre dos Cristais, nordeste
const ABBEY := Vector2(-190.0, 114.0)      # Abadia das Fitas, oeste
const MILL := Vector2(-188.0, 206.0)       # Moinho dos Ventos, sudoeste
const HILLS := Vector2(110.0, 205.0)       # Colinas do Bule, sudeste
const ISLAND := Vector2(78.0, 394.0)       # Ilha dos Náufragos, no mar
const PASS := Vector2(28.0, -206.0)        # Passagem Gélida, extremo norte (entrada para a Neve)
const PASS_H := 3.6
const WRECK := Vector2(-162.0, 314.0)      # Enseada do Naufrágio, praia oeste
const BEACH_CAMP := Vector2(-104.0, 306.0) # Acampamento das Marés, praia centro-oeste
const HEADLAND := Vector2(104.0, 314.0)    # Mirante dos Rochedos, praia leste
const HEADLAND_H := 2.6

## Centro e raio que o mato antigo deixa livre (o novo entra por outra semente).
const SITES := {
	"mist": [MIST, 40.0],
	"tower": [TOWER, 40.0],
	"abbey": [ABBEY, 33.0],
	"mill": [MILL, 33.0],
	"hills": [HILLS, 34.0],
	"pass": [PASS, 38.0],
	"wreck": [WRECK, 25.0],
	"beach_camp": [BEACH_CAMP, 23.0],
	"headland": [HEADLAND, 26.0],
}

const MIST_TOP := 4.4
## Miolo da ravina: ilhota com o altar, ligada só pela segunda ponte.
const ISLET := Vector2(-165.0, -197.0)
const MIST_WATER := Vector2(10.0, 31.0)
const MILL_POND := Vector2(-176.0, 222.0)
const MILL_POND_R := Vector2(8.6, 6.4)
const PODIUM := Rect2(-202.0, 96.0, 24.0, 14.0)
const PODIUM_H := 3.4

const ROUTES := [
	# Encosta oeste -> Bosque das Brumas
	[Vector3(-139, 0.025, -48), Vector3(-130, 0.025, -64), Vector3(-122, 0.025, -86), Vector3(-128, 0.025, -108), Vector3(-142, 0.025, -128), Vector3(-150, 0.025, -146), Vector3(-151.6, 0.025, -160.5)],
	# Mirante da Vigia -> Torre dos Cristais
	[Vector3(130, 0.025, -106), Vector3(133, 0.025, -122), Vector3(125, 0.025, -138), Vector3(115, 0.025, -148), Vector3(112, 0.025, -159)],
	# Pomar -> Abadia das Fitas
	[Vector3(-110, 0.025, 38), Vector3(-130, 0.025, 58), Vector3(-150, 0.025, 82), Vector3(-168, 0.025, 104), Vector3(-188, 0.025, 121.5)],
	# Brejo -> Moinho dos Ventos
	[Vector3(-104, 0.025, 214), Vector3(-126, 0.025, 217), Vector3(-148, 0.025, 209), Vector3(-166, 0.025, 207), Vector3(-169.4, 0.025, 207)],
	# Moinho -> Abadia
	[Vector3(-166, 0.025, 207), Vector3(-165, 0.025, 186), Vector3(-173, 0.025, 164), Vector3(-184, 0.025, 144), Vector3(-190, 0.025, 122)],
	# Baixada -> Colinas do Bule
	[Vector3(54, 0.025, 152), Vector3(68, 0.025, 165), Vector3(80, 0.025, 178), Vector3(92, 0.025, 187), Vector3(108, 0.025, 194), Vector3(117, 0.025, 205), Vector3(112, 0.025, 216), Vector3(107, 0.025, 225)],
	# Prado norte -> Passagem Gélida (sobe pela serra cinza e Vila dos Mineiros até o portão)
	[Vector3(28, 0.025, -64), Vector3(31, 0.025, -80), Vector3(33, 0.025, -94), Vector3(34, 0.025, -108), Vector3(36.5, 0.025, -118), Vector3(31, 0.025, -130), Vector3(29, 0.025, -152), Vector3(28, 0.025, -172), Vector3(28, 0.025, -187.0)],
	# Moinho dos Ventos -> Enseada do Naufrágio (praia oeste)
	[Vector3(-169.4, 0.025, 207), Vector3(-160, 0.025, 232), Vector3(-152, 0.025, 256), Vector3(-154, 0.025, 282), Vector3(-158, 0.025, 304)],
	# Enseada do Naufrágio -> Acampamento das Marés (trilha costeira oeste)
	[Vector3(-154, 0.025, 304), Vector3(-136, 0.025, 303), Vector3(-118, 0.025, 303), Vector3(-106, 0.025, 304)],
	# Brejo -> Acampamento das Marés (ligação sul-oeste)
	[Vector3(-104, 0.025, 214), Vector3(-102, 0.025, 240), Vector3(-98, 0.025, 268), Vector3(-102, 0.025, 290), Vector3(-104, 0.025, 300)],
	# Porto da Foz -> Mirante dos Rochedos (trilha costeira leste)
	[Vector3(48.5, 0.025, 311.5), Vector3(58, 0.025, 312.5), Vector3(74, 0.025, 313), Vector3(90, 0.025, 310), Vector3(102, 0.025, 307.5)],
	# Colinas do Bule -> Mirante dos Rochedos (sai a sul do guincho e contorna o mirante por leste)
	[Vector3(112, 0.025, 216), Vector3(119, 0.025, 224), Vector3(118, 0.025, 248), Vector3(112, 0.025, 276), Vector3(106, 0.025, 296), Vector3(102.5, 0.025, 307.5)],
]

## Lajes sextavadas do Bosque das Brumas; z = 1 leva moldura de madeira.
const MIST_SLABS := [
	Vector3(-151.6, -160.5, 0), Vector3(-150.4, -164.6, 1), Vector3(-154, -165.6, 0), Vector3(-151.4, -168.8, 0), Vector3(-147.6, -168.4, 1), Vector3(-151, -173, 0), Vector3(-147.2, -172.6, 0),
	Vector3(-178.2, -172, 1), Vector3(-181.8, -174.2, 0), Vector3(-180.6, -178.2, 0), Vector3(-182.2, -182, 1), Vector3(-181, -186, 0), Vector3(-182, -190, 0), Vector3(-180.6, -194.4, 1), Vector3(-184.4, -194, 0), Vector3(-184.8, -178, 0),
]

## Brejo: charcos rasos (dá para atravessar a pé e lutar dentro) entre a estrada do sul e a
## Toca. Não entra em SITES: o sorteio do resto do mundo fica como era.
const SWAMP := Vector2(-113.0, 214.0)
const SWAMP_BOAT := Vector2(-113.5, 223.6)
const SWAMP_DRY := 0.24
const SWAMP_BED := -0.42      # até 0,47 m de água: ninguém nada, bicho nenhum fica preso
const SWAMP_WALK := [Vector2(-105.4, 213.4), Vector2(-108.4, 199.2)]      # passarela de tábuas
## Centro x, z e raios x, z de cada charco.
const SWAMP_POOLS := [
	Vector4(-121, 206, 10.5, 6.8), Vector4(-107.6, 206.4, 6.5, 4.6), Vector4(-94, 199.5, 9.5, 7.0),
	Vector4(-119, 229.5, 11.5, 7.6), Vector4(-91, 224.5, 8.5, 7.6), Vector4(-137, 203, 5.0, 5.0),
	Vector4(-111, 188, 7.5, 5.0), Vector4(-134, 226, 6.0, 5.0),
]
## Ilhotas dentro dos charcos (x, z, raio): é nelas que ficam as árvores grandes.
const SWAMP_ISLETS := [
	Vector3(-124, 205, 2.6), Vector3(-116, 207.5, 2.0), Vector3(-93, 198, 2.6), Vector3(-122, 230, 2.8),
	Vector3(-114, 228, 2.0), Vector3(-90, 226, 2.6), Vector3(-111, 187, 2.0),
]
## Trilhas de frontier.gd que cruzam o Brejo; as outras estão em ROUTES.
const SWAMP_TRAILS := [
	[Vector2(-70, 204), Vector2(-90, 210)], [Vector2(-90, 210), Vector2(-104, 214)],
	[Vector2(-108, 200), Vector2(-120, 194)], [Vector2(-120, 194), Vector2(-131.4, 184.6)],
]

static var _boxes: Array[Rect2] = []


## 1 no miolo do Brejo, 0 fora. Mesma conta em shaders/swamp_zone.gdshaderinc.
static func swamp_at(x: float, z: float) -> float:
	var rel := Vector2(x, z) - SWAMP
	var d := rel.length()
	if d > 33.0:
		return 0.0
	return 1.0 - _smooth(24.0, 33.0, d + 1.5 * (1.0 + sin(rel.angle() * 3.0)))


## Metros até a trilha mais perto (sem contar a passarela).
static func swamp_trail(p: Vector2) -> float:
	var best := route_distance(Vector3(p.x, 0, p.y))
	for t: Array in SWAMP_TRAILS:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, t[0], t[1])))
	return best


static func swamp_walk(p: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, SWAMP_WALK[0], SWAMP_WALK[1]))


static func _swamp(x: float, z: float, h: float) -> float:
	var zone := swamp_at(x, z)
	if zone <= 0.0:
		return h
	var p := Vector2(x, z)
	var wet := 0.0
	for pool: Vector4 in SWAMP_POOLS:
		var e := Vector2((x - pool.x) / pool.z, (z - pool.y) / pool.w).length()
		e += sin(x * 0.83 + z * 0.47) * 0.10 + sin(z * 1.07 - x * 0.39) * 0.09
		wet = maxf(wet, 1.0 - _smooth(0.72, 1.08, e))
	for islet: Vector3 in SWAMP_ISLETS:
		wet *= _smooth(islet.z * 0.45, islet.z * 1.25, p.distance_to(Vector2(islet.x, islet.y)))
	wet *= _smooth(2.0, 4.2, swamp_trail(p))
	var dry := SWAMP_DRY + sin(x * 0.61 + 1.3) * sin(z * 0.53) * 0.10 * _smooth(1.5, 4.0, swamp_trail(p))
	var out := lerpf(h, lerpf(dry, SWAMP_BED, wet), zone)
	return maxf(out, 0.14 * _smooth(0.0, 0.3, zone)) if wet <= 0.0 else out


static func _smooth(a: float, b: float, v: float) -> float:
	var t := clampf((v - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func ravine_x(z: float) -> float:
	return MIST.x + sin((z + 182.0) * 0.10) * 1.3


## Meia largura do fundo da ravina; abre em volta da ilhota.
static func ravine_half(z: float) -> float:
	return 4.4 + 5.2 * exp(-pow((z - ISLET.y) / 9.0, 2.0))


## Relevo dos lugares por cima do terreno já calculado.
static func shape(x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	var d := p.distance_to(MIST)
	if d < 46.0:
		h = lerpf(h, MIST_TOP, 1.0 - _smooth(30.0, 43.0, d))
		var off := absf(x - ravine_x(z))
		var half := ravine_half(z)
		var cut := (1.0 - _smooth(half, half + 3.6, off)) * _smooth(-217.0, -210.0, z) * (1.0 - _smooth(-146.0, -134.0, z))
		cut *= _smooth(3.4, 5.6, p.distance_to(ISLET))
		return lerpf(h, -0.45, cut)
	d = p.distance_to(TOWER)
	if d < 44.0:
		h = lerpf(h, 1.6, 1.0 - _smooth(30.0, 44.0, d))
		h = maxf(h, lerpf(3.2, 1.6, _smooth(17.0, 21.5, d)) if d < 21.5 else h)
		h = maxf(h, lerpf(5.2, 3.2, _smooth(9.0, 13.0, d)) if d < 13.0 else h)
		h = _ramp(h, x, z, TOWER.x, 3.0, TOWER.y + 17.0, TOWER.y + 23.0, 3.2, 1.6)
		return _ramp(h, x, z, TOWER.x, 2.4, TOWER.y + 7.0, TOWER.y + 13.0, 5.2, 3.2)
	d = p.distance_to(ABBEY)
	if d < 40.0:
		h = lerpf(h, 1.4, 1.0 - _smooth(24.0, 40.0, d))
		var out := Vector2(maxf(0.0, maxf(PODIUM.position.x - x, x - PODIUM.end.x)), maxf(0.0, maxf(PODIUM.position.y - z, z - PODIUM.end.y))).length()
		h = lerpf(h, PODIUM_H, 1.0 - clampf(out / 2.0, 0.0, 1.0))
		return _ramp(h, x, z, ABBEY.x, 4.0, PODIUM.end.y, PODIUM.end.y + 6.0, PODIUM_H, 1.4)
	d = p.distance_to(MILL)
	if d < 42.0:
		h = lerpf(h, 0.5, 1.0 - _smooth(27.0, 42.0, d))
		var pond := ((p - MILL_POND) / MILL_POND_R).length()
		return lerpf(h, -1.85, 1.0 - _smooth(0.55, 1.12, pond))
	if p.distance_to(SWAMP) < 33.0:
		return _swamp(x, z, h)
	d = p.distance_to(HILLS)
	if d < 44.0:
		var soft := 1.0
		for hill: Array in [[Vector2(97, 199), 17.0, 3.0], [Vector2(125, 193), 15.0, 2.4], [Vector2(126, 219), 14.0, 1.9], [Vector2(92, 222), 11.0, 1.3]]:
			soft += (1.0 - _smooth(0.0, hill[1], p.distance_to(hill[0]))) * float(hill[2])
		return lerpf(h, soft, 1.0 - _smooth(28.0, 44.0, d))
	d = p.distance_to(PASS)
	if d < 44.0:
		h = lerpf(h, 1.4, 1.0 - _smooth(28.0, 44.0, d))
		h = maxf(h, lerpf(PASS_H, 1.4, _smooth(12.0, 16.5, d)) if d < 16.5 else h)
		h = _ramp(h, x, z, PASS.x, 3.6, PASS.y + 11.5, PASS.y + 18.5, PASS_H, 1.4)
		# Encosta alta atrás do portão para fundir com a cordilheira norte.
		if z < PASS.y - 6.0:
			var back := _smooth(PASS.y - 6.0, PASS.y - 18.0, z) * (1.0 - _smooth(6.0, 24.0, absf(x - PASS.x)))
			h = maxf(h, lerpf(PASS_H, 11.5, back))
		return h
	d = p.distance_to(WRECK + Vector2(4.0, -8.0))
	if d < 22.0 and z < 316.0:
		h = lerpf(h, 0.72, (1.0 - _smooth(12.0, 22.0, d)) * (1.0 - _smooth(310.0, 316.0, z)))
	d = p.distance_to(BEACH_CAMP + Vector2(0.0, -2.0))
	if d < 22.0 and z < 314.0:
		h = lerpf(h, 0.78, (1.0 - _smooth(12.0, 22.0, d)) * (1.0 - _smooth(309.0, 314.0, z)))
	var head_top := HEADLAND + Vector2(2.0, 7.0)  # (106, 321)
	d = p.distance_to(head_top)
	if d < 20.0:
		var mound := lerpf(HEADLAND_H, h, _smooth(8.2, 15.5, d))
		h = maxf(h, mound)
		# Rampa larga na encosta noroeste (z: 307.5..313.5, x ~ 102.5) para a escadaria.
		if z >= head_top.y - 14.0 and z <= head_top.y - 7.0 and absf(x - (head_top.x - 3.5)) < 3.2:
			var t_r := clampf((z - (head_top.y - 13.5)) / 6.0, 0.0, 1.0)
			h = lerpf(0.72, HEADLAND_H, t_r)
		return h
	if z > 340.0:
		return maxf(h, _island(p, h))
	return h


static func _ramp(h: float, x: float, z: float, cx: float, half: float, z_top: float, z_low: float, top: float, low: float) -> float:
	if z < z_top - 0.01 or z > z_low + 0.01 or absf(x - cx) > half + 1.0:
		return h
	return lerpf(top, low, (z - z_top) / (z_low - z_top))


static func _island(p: Vector2, sea: float) -> float:
	var rel := p - ISLAND
	if rel.length() > 44.0:
		return sea
	var a := rel.angle()
	var edge := 16.5 + sin(a * 3.0 + 0.7) * 2.2 + sin(a * 5.0 - 1.1) * 1.1
	# A oeste a praia desce devagar; a leste e ao sul a pedra cai de uma vez.
	var beach := clampf(cos(a - PI) * 1.2, 0.0, 1.0)
	var d := rel.length()
	var h := lerpf(1.7, -4.2, _smooth(edge - lerpf(1.0, 7.0, beach), edge + lerpf(4.0, 9.0, beach), d))
	for islet: Array in [[Vector2(57, 377), 3.4], [Vector2(104, 377), 4.0], [Vector2(55, 412), 4.4]]:
		h = maxf(h, lerpf(1.1, -4.2, _smooth(float(islet[1]) - 1.0, float(islet[1]) + 5.0, p.distance_to(islet[0]))))
	# O baixio se desfaz no fundo do mar, sem degrau na borda.
	return lerpf(h, minf(h, sea), _smooth(27.0, 43.0, d))


## Água dos lugares novos; NAN fora dela.
static func water_at(at: Vector3) -> float:
	var p := Vector2(at.x, at.z)
	if ((p - MIST) / MIST_WATER).length() < 0.99 or ((p - MILL_POND) / MILL_POND_R).length() < 0.99:
		return 0.046
	return NAN


static func is_walkway(at: Vector3) -> bool:
	return (absf(at.x - MILL_POND.x) <= 1.6 and at.z >= 212.0 and at.z <= 223.0) \
		or (absf(at.x - BEACH_CAMP.x) <= 1.8 and at.z >= 312.0 and at.z <= 327.0)


static func site_at(p: Vector3) -> String:
	for id: String in SITES:
		if Vector2(p.x, p.z).distance_to(SITES[id][0]) < float(SITES[id][1]):
			return id
	return ""


static func route_distance(p: Vector3) -> float:
	var flat := Vector2(p.x, p.z)
	if _boxes.is_empty():
		for route: Array in ROUTES:
			var box := Rect2(route[0].x, route[0].z, 0, 0)
			for q: Vector3 in route:
				box = box.expand(Vector2(q.x, q.z))
			_boxes.append(box.grow(6.0))
	var best := INF
	for r in ROUTES.size():
		if not _boxes[r].has_point(flat):
			continue
		var route: Array = ROUTES[r]
		for i in range(1, route.size()):
			var a := Vector2(route[i - 1].x, route[i - 1].z)
			var b := Vector2(route[i].x, route[i].z)
			best = minf(best, flat.distance_to(Geometry2D.get_closest_point_to_segment(flat, a, b)))
	return best


## Laje onde planta nenhuma atravessa.
static func paved(p: Vector3) -> bool:
	if p.z < -156.0 and p.x < -140.0:
		for s: Vector3 in MIST_SLABS:
			if Vector2(p.x - s.x, p.z - s.y).length_squared() < 3.6:
				return true
	return false


## Relva aparada: a trilha não leva pedrinhas na beira.
static func is_lawn(p: Vector3) -> bool:
	return Vector2(p.x, p.z).distance_to(HILLS) < 36.0


## O mato do mundo antigo não nasce nos lugares nem nas trilhas novas.
static func clears_old(p: Vector3) -> bool:
	return not site_at(p).is_empty() or route_distance(p) < 2.7


## Pode nascer planta aqui? `tall` = árvore ou pedra grande, que barra caminho e vista.
static func plant_free(p: Vector3, tall: bool) -> bool:
	if route_distance(p) < (3.4 if tall else 2.1):
		return false
	var q := Vector2(p.x, p.z)
	match site_at(p):
		"mist":
			var off := absf(p.x - ravine_x(p.z))
			if off < ravine_half(p.z) + (5.0 if tall else 2.6) and p.z < -134.0:
				return false
			# Clareiras das lajes, dos dois lados das pontes.
			for c: Vector3 in [Vector3(-152, -164, 4.5), Vector3(-151, -172, 4.5), Vector3(-179, -172, 4.5), Vector3(-181, -180, 4.0), Vector3(-181, -188, 4.0), Vector3(-180, -196, 4.5)]:
				# Copa a sudeste taparia as lajes para a câmera.
				if q.distance_to(Vector2(c.x, c.y)) < c.z - (0.0 if tall else 1.6) or tall and q.distance_to(Vector2(c.x + 5.0, c.y + 5.0)) < 5.5:
					return false
		"tower":
			if q.distance_to(TOWER) < (14.5 if tall else 8.6):
				return false
			if absf(p.x - TOWER.x) < (5.5 if tall else 3.6) and p.z > TOWER.y:
				return false
			if tall and p.z > TOWER.y and p.z < TOWER.y + 42.0 and absf(p.x - TOWER.x) < 12.5:
				return false
		"abbey":
			if PODIUM.grow(4.6 if tall else 2.4).has_point(q) or (absf(p.x - ABBEY.x) < 5.0 and p.z > 108.0 and p.z < 118.0):
				return false
			if tall and Rect2(-212, 90, 44, 48).has_point(q):
				return false
		"mill":
			if q.distance_to(MILL) < (28.0 if tall else 9.5):
				return false
			if not tall and (p.z < 199.0 and q.distance_to(MILL) < 24.0 or q.distance_to(Vector2(-204, 206)) < 9.0):
				return false
			if ((q - MILL_POND) / MILL_POND_R).length() < 1.2 or is_walkway(p):
				return false
		"hills":
			# Colina aparada: a relva é desenho do chão. Só moitas, em grupos.
			return false
		"pass":
			if q.distance_to(PASS) < (15.5 if tall else 10.5):
				return false
			if absf(p.x - PASS.x) < (6.2 if tall else 4.0) and p.z > PASS.y and p.z < PASS.y + 34.0:
				return false
			if tall and p.z > PASS.y and p.z < PASS.y + 34.0 and absf(p.x - PASS.x) < 12.0:
				return false
		"wreck", "beach_camp", "headland":
			return false
	return true
