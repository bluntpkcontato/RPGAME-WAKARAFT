extends RefCounted
## Deserto de Azhar. Coordenadas locais para construir, absolutas para rede e mapa.
const CENTER := Vector2(-720, 0)
const EDGE := -480.0
const PLAY := Vector2(156, 144)
## Metade da malha de 1 m. AREA, W e D saem daqui.
const HALF := Vector2i(180, 168)
const AREA := Rect2(-900, -168, 360, 336)
const LAND_GATE := Vector3(-151, 0, -2)
const GATE := Vector3(-720, 3, 83)
const ARRIVAL := Vector3(-713.8, 3.12, 84)
const POOL := Vector2(-28, 13)
## A cidade miragem. De propósito fora de PLACES: não aparece no mapa (desert_mirage.gd).
const ZAHRA := Vector2(80, 66)
## Deserto de fora (desert_far.gd)
const TAMAR := Vector2(-118, 70)
const SHIPS := Vector2(-128, -92)
const GLASS := Vector2(120, -104)
const COLOSSUS := Vector2(128, 6)
const CAMP := Vector2(62, 124)
const AVENUE := Vector2(-30, -122)
const PLACES := {
	"Portão do Sol / Sun Gate": GATE,
	"Caravana Perdida / Lost Caravan": Vector3(-696, 3, 54),
	"Oásis de Safira / Sapphire Oasis": Vector3(-748, 2, 13),
	"Mercado de Azhar / Azhar Bazaar": Vector3(-779, 3, 15),
	"Arcos do Exílio / Exile Arches": Vector3(-661, 3, 23),
	"Garganta dos Ossos / Bone Gorge": Vector3(-664, 3, -26),
	"Sepulcros / Sun Tombs": Vector3(-729,3,-25),
	"Poço do Devorador / Devourer's Pit": Vector3(-720, 3, -43),
	"Pirâmide Solar / Solar Pyramid": Vector3(-720, 3, -69),
	"Minas de Cobre / Copper Mines": Vector3(-789, 3, -49),
	"Aldeia de Tamar / Tamar Village": Vector3(-838, 3, 70),
	"Cemitério de Navios / Ship Graveyard": Vector3(-848, 3, -92),
	"Campo de Vidro / Glass Field": Vector3(-600, 3, -104),
	"Colosso Caído / Fallen Colossus": Vector3(-592, 3, 6),
	"Acampamento Abandonado / Abandoned Camp": Vector3(-658, 3, 124),
	"Avenida dos Reis / Avenue of Kings": Vector3(-750, 3, -122)
}
const ROADS := [
	[Vector2(3,88),Vector2(6,78),Vector2(4,67),Vector2(-9,50),Vector2(-16,32),Vector2(-30,25),Vector2(-43,20),Vector2(-58,15)],
	[Vector2(4,67),Vector2(20,58),Vector2(37,43),Vector2(59,23),Vector2(63,5),Vector2(56,-25),Vector2(38,-40),Vector2(14,-42),Vector2(0,-43),Vector2(0,-60)],
	[Vector2(-58,15),Vector2(-62,-10),Vector2(-69,-49),Vector2(-47,-52),Vector2(-19,-44),Vector2(0,-43)],
	[Vector2(-16,32),Vector2(-5,12),Vector2(-8,-9),Vector2(1,-23),Vector2(0,-43)],
	# de fora: nenhuma passa perto de Zahra
	[Vector2(-62,-10),Vector2(-86,-4),Vector2(-98,24),Vector2(-98,62),Vector2(-108,70)],
	[Vector2(-108,70),Vector2(-98,84),Vector2(-84,104),Vector2(-40,109),Vector2(0,100),Vector2(3,88)],
	[Vector2(3,88),Vector2(24,106),Vector2(58,121)],
	[Vector2(62,121),Vector2(112,122),Vector2(138,90),Vector2(140,50),Vector2(128,18)],
	[Vector2(63,5),Vector2(92,12),Vector2(118,8)],
	[Vector2(128,-4),Vector2(126,-44),Vector2(120,-92)],
	[Vector2(108,-108),Vector2(62,-118),Vector2(22,-122),Vector2(-12,-122)],
	[Vector2(-48,-122),Vector2(-84,-114),Vector2(-114,-98)],
	[Vector2(-118,-78),Vector2(-100,-56),Vector2(-94,-34),Vector2(-86,-4)]
]
const FLATS := [[Vector2(0,83),11.0],[Vector2(-59,15),19.0],[Vector2(0,-65),21.0],[Vector2(0,-43),15.0],[Vector2(59,23),13.0],[Vector2(24,54),8.0],[Vector2(56,-26),12.0],[Vector2(-69,-49),10.0],[ZAHRA,21.0],
	[TAMAR,20.0],[SHIPS,17.0],[GLASS,15.0],[COLOSSUS,15.0],[CAMP,9.0],[AVENUE,17.0]]
## Trilhas e clareiras do deserto antigo: o sorteio dele só conhece estas.
const OLD_ROADS := 4
const OLD_FLATS := 9
static var heights := PackedFloat32Array()
static var paths := PackedFloat32Array()
const W := 361
const D := 337

static func holds(x: float) -> bool:
	return x < EDGE

static func pool_distance(p: Vector2) -> float:
	return ((p - POOL) / Vector2(12.0, 8.0)).length() + 0.045 * sin(p.x * 0.8 + p.y * 0.25) + 0.03 * sin(p.y * 1.2)

static func _road(p: Vector2, count := 99) -> float:
	var dist := 100.0
	for route: Array in ROADS.slice(0,count):
		for i in range(1, route.size()):
			var a: Vector2 = route[i-1]
			var v: Vector2 = route[i] - a
			var d := p - a
			dist = minf(dist, (d - v * clampf(d.dot(v) / v.length_squared(), 0, 1)).length_squared())
	return 1.0 - smoothstep(1.05,2.6,sqrt(dist) + 0.24*sin(p.x*0.87+p.y*0.36))

static func build() -> void:
	if not heights.is_empty():
		return
	heights.resize(W*D)
	paths.resize(W*D)
	for j in D:
		for i in W:
			var p := Vector2(i-HALF.x,j-HALF.y)
			var path := _road(p)
			var ridge := sin(p.x*0.144 + p.y*0.086 + sin(p.y*0.108)*1.8)
			var wind := 0.65*sin(p.y*0.23 - p.x*0.082) + 1.4*sin(p.x*0.058 - p.y*0.089)
			var dune := 3.4*pow(0.5 + 0.5*ridge, 2.6) + wind - 0.65
			var relief := 1.0 - path*0.25
			for site: Array in FLATS:
				var r: float = site[1]
				relief = minf(relief, smoothstep(r,r+11,p.distance_to(site[0])))
			var y := 3.0 + dune*relief
			var pond := pool_distance(p)
			y = lerpf(0.85 + 2.15*smoothstep(0.48,1.31,pond),y,smoothstep(1.35,2.25,pond))
			var rim := maxf(absf(p.x)-PLAY.x,absf(p.y)-PLAY.y)
			heights[j*W+i] = y + smoothstep(-5,16,rim)*(10.5+3.0*ridge)
			paths[j*W+i] = path

static func height_at(x: float,z: float) -> float:
	if heights.is_empty():
		build()
	var a := clampf(x-AREA.position.x,0,W-1.001)
	var b := clampf(z-AREA.position.y,0,D-1.001)
	var k := int(a)+int(b)*W
	a -= int(a)
	b -= int(b)
	if a+b <= 1:
		return heights[k]*(1-a-b)+heights[k+1]*a+heights[k+W]*b
	return heights[k+W+1]*(a+b-1)+heights[k+W]*(1-a)+heights[k+1]*(1-b)

static func world(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x+CENTER.x,height_at(p.x+CENTER.x,p.y)+up,p.y)

