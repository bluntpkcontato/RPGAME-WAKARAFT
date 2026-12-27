extends RefCounted
## Dados das cavernas subterrâneas: onde fica a boca na superfície e o
## mapa de cada galeria lá embaixo. O "subterrâneo" é um terreno à parte, bem a
## leste do mapa (x >= UNDERGROUND_X), com chão próprio em y = 0 — assim quem
## desce não é puxado de volta para a superfície e, no coop, um jogador pode
## explorar enquanto outro fica em cima.
##
## Legenda do mapa (linha 0 = norte, fundo da caverna):
##   # rocha      . chão        ~ água/abismo      = ponte
##   U escada de saída          C baú do tesouro   B guardião
##   s aranha     m gosma       k mago esqueleto   z zoifly
##   w mecalobo   x raposa-escorpião
##   W lobo branco   S gosma de gelo   E elemental de gelo   O coruja das neves
##   A altar de cristal   b caixotes e barris   t estacas   (só na masmorra de gelo)
##   f braseiro   g cristal/cogumelo luminoso      p estalagmite
##   o ossos      y teia        a sarcófago        i ferro     c cristal
##   G soldado congelado   K capelão congelado   (Forte Caído; móveis e celas em cave_fort.gd)
##   ^ espinhos   v jato de veneno   > / < lançador de dardo (leste/oeste)
##   1..4 lajes de sequência (pisar na ordem)      D portão rúnico selado

const UNDERGROUND_X := 400.0
const CELL := 2.0

const MONSTERS := {"s": "spider", "m": "slime", "k": "skeleton_mage", "z": "zoifly", "w": "mecawolf", "x": "scorpion_fox",
	"W": "frost_wolf", "S": "frost_slime", "E": "frost_elemental", "O": "frost_owl",
	"G": "frost_guard", "K": "frost_chaplain"}
const PLATES := ["1", "2", "3", "4"]
const ORDER := ["ferro", "brejo", "cripta", "forte", "altar"]

const CAVES := {
	"ferro": {
		"name": "Caverna do Ferro", "mouth": Vector3(90, 0, -38), "mouth_h": 2.2, "mouth_yaw": 45.0,
		"origin": Vector3(600, 0, -240), "level": 5, "boss": "cave_troll",
		"loot": {"essence": 12, "iron": 10, "crystal": 6}, "xp": 180,
		"weapon": {"guardian": "ember_blade", "arcanist": "horn_staff", "ranger": "amber_bow", "druid": "venom_claws", "necromancer": "horn_staff"},
		"rock": "#75675c", "rock_dark": "#57493f", "floor_a": Color("#58463a"), "floor_b": Color("#7c6652"),
		"flame": "#ffa254", "glow": "#5fd8e8", "water": Color("#163847"), "carved": false,
		"map": [
			"########################",
			"########f.....f#########",
			"#######g..gCg..g########",
			"######............######",
			"#####.c.....B....c.#####",
			"#####..............#####",
			"######.p........p.######",
			"#######f........f#######",
			"##########DDD###########",
			"####~~~~~~===~~~~~~#####",
			"####~~~~~~===~~~~~~#####",
			"######f....3......f#####",
			"#####..s.......2...#####",
			"####....pp....pp...#####",
			"####>..^.....^.....#####",
			"####.i.1..s..z...i.#####",
			"#####.............######",
			"########f....f##########",
			"##########.^.###########",
			"#########....###########",
			"########....############",
			"####f.......f###########",
			"###..i.......###########",
			"###.....m.....##########",
			"###.i...pp..m.##########",
			"###.....pp....##########",
			"####.i.....i.f##########",
			"#####f....m....#########",
			"##########.....#########",
			"###########...##########",
			"###########f..##########",
			"###########...##########",
			"##########.....#########",
			"##########..U..#########",
			"##########.....#########",
			"########################",
		],
	},
	"brejo": {
		"name": "Toca do Brejo", "mouth": Vector3(-134, 0, 182), "mouth_h": 2.6, "mouth_yaw": 45.0,
		"origin": Vector3(600, 0, 0), "level": 8, "boss": "cave_queen",
		"loot": {"essence": 18, "iron": 8, "crystal": 5}, "xp": 250,
		"weapon": {"guardian": "venom_blade", "arcanist": "ring_staff", "ranger": "venom_bow", "druid": "frost_claws", "necromancer": "ring_staff"},
		"rock": "#56624c", "rock_dark": "#3d4836", "floor_a": Color("#424f37"), "floor_b": Color("#677652"),
		"flame": "#c6ff72", "glow": "#6dffa8", "water": Color("#1c4a35"), "carved": false, "toxic": true,
		"map": [
			"########################",
			"########g......g########",
			"#######..y.C.y..########",
			"######..y......y.#######",
			"######.....B.....#######",
			"######g.........g#######",
			"#######..y...y..########",
			"###########DD###########",
			"###########..###########",
			"######g....g.###########",
			"####....s...2.g#########",
			"###..y.....~~...########",
			"###..v....~~~~..########",
			"###g..z...~~~~..v.g#####",
			"####.......~~..3..s#####",
			"#####g..1.........y#####",
			"###########....###~~####",
			"###~~~~~~~~==~~~~~~~####",
			"###~~~~~~~~==~~~~~~~####",
			"#######g.......g########",
			"#####....m.......#######",
			"####...y..v..m....######",
			"####g......~~~....######",
			"#####..s..~~~~.v.g######",
			"######........m..#######",
			"########g.....g#########",
			"##########...###########",
			"##########...###########",
			"#########g....##########",
			"#########..U..##########",
			"#########.....##########",
			"########################",
		],
	},
	"cripta": {
		"name": "Cripta das Ossadas", "mouth": Vector3(2, 0, 134), "mouth_h": 2.9, "mouth_yaw": 45.0,
		"origin": Vector3(600, 0, 240), "level": 9, "boss": "cave_lich",
		"loot": {"essence": 24, "iron": 10, "crystal": 8}, "xp": 350,
		"weapon": {"guardian": "void_blade", "arcanist": "soul_staff", "ranger": "glacial_bow", "druid": "frost_claws", "necromancer": "soul_staff"},
		"rock": "#6a6d80", "rock_dark": "#4a4c5e", "floor_a": Color("#4a4a5c"), "floor_b": Color("#6b6b82"),
		"flame": "#9d7bff", "glow": "#b49bff", "water": Color("#1d1b3a"), "carved": true,
		"map": [
			"########################",
			"#######f........f#######",
			"#######.a..C...a.#######",
			"#######..........#######",
			"#######.a..B...a.#######",
			"#######..........#######",
			"#######f........f#######",
			"###########DD###########",
			"###########..###########",
			"###f....f##..##f....f###",
			"###.a.3..##..##..2.a.###",
			"###...k....^.....k...###",
			"###.a....p.^p......a.###",
			"###..1o..........o4..###",
			"###f....f##..##f....f###",
			"###########..###########",
			"######f.p...k..p.f######",
			"######...........<######",
			"######>....oo.....######",
			"######..p...w..p..######",
			"######f..........f######",
			"###########..###########",
			"###########..###########",
			"########f......f########",
			"########..o^.k.o########",
			"########..k.....########",
			"########f......f########",
			"###########..###########",
			"##########f...f#########",
			"##########..U..#########",
			"##########.....#########",
			"########################",
		],
	},
	# Terras Nevadas. "builder": cenário próprio (cave_fort.gd); "cold": armadilhas de gelo.
	# Origem mais a leste: z < -600 conta como neve aberta e z > 300 cai debaixo do mar da costa.
	"forte": {
		"name": "Masmorra do Forte Caído", "mouth": Vector3(-43.8, 0, -767.6), "mouth_h": 1.5, "mouth_yaw": 45.0,
		"origin": Vector3(1000, 0, -240), "level": 12, "boss": "frost_commander",
		"loot": {"essence": 30, "iron": 16, "crystal": 8}, "xp": 450,
		"weapon": {"guardian": "garrison_blade", "arcanist": "vigil_staff", "ranger": "sentry_bow", "druid": "dragon_claws", "necromancer": "vigil_staff"},
		"rock": "#5b6374", "rock_dark": "#3d4454", "floor_a": Color("#3a4150"), "floor_b": Color("#5a6374"),
		"flame": "#ff9a45", "glow": "#5cc8ff", "water": Color("#0b2a44"), "carved": true, "cold": true,
		"builder": "res://scripts/world/cave_fort.gd",
		"map": [
			"########################",
			"########kh..C.hk########",
			"####f..............f####",
			"####r..s........s...####",
			"####..p..........p.o####",
			"####................####",
			"####r......B......s.####",
			"####................####",
			"####.op..........p..####",
			"####..s..........o..####",
			"####fh............hf####",
			"##########DDDD##########",
			"##########....##########",
			"####f...G......G...f####",
			"####r.3..........4..####",
			"####i........K......####",
			"####r...o......o...b####",
			"####r..........^..bb####",
			"##########....##########",
			"##########.v..##########",
			"###l....jf....fj....l###",
			"###.o...J..K...j..o..###",
			"###lh...j......J.S..l###",
			"#########......#########",
			"###l..1.j.G....j..G.l###",
			"###.....J..^...J.2...###",
			"###l..o.j......jh...l###",
			"#########f....f#########",
			"##########....##########",
			"#####............i.#####",
			"#####.T.......W..b.#####",
			"#####f..G.......bb.#####",
			"#####h........G....#####",
			"#########.v....#########",
			"##########....##########",
			"########f......f########",
			"########........########",
			"########....U...########",
			"########........########",
			"########################",
		],
	},
	# "ice": quem monta o cenário é cave_ice.gd.
	"altar": {
		"name": "Altar do Inverno", "mouth": Vector3(34, 0, -988), "mouth_h": 7.4, "mouth_yaw": 45.0,
		"origin": Vector3(600, 0, -480), "level": 12, "boss": "cave_warden",
		"loot": {"essence": 34, "iron": 12, "crystal": 14}, "xp": 530,
		"weapon": {"guardian": "onyx_blade", "arcanist": "onyx_staff", "ranger": "onyx_bow", "druid": "dragon_claws", "necromancer": "onyx_staff"},
		"rock": "#586aa0", "rock_dark": "#35406e", "floor_a": Color("#3c4c80"), "floor_b": Color("#7f97c8"),
		"flame": "#ff9a45", "glow": "#46dcff", "water": Color("#0b4a7a"), "carved": true, "ice": true,
		"map": [
			"########################",
			"#########......#########",
			"#######g...AA...g#######",
			"######f..........f######",
			"#####......C.......#####",
			"####................####",
			"####................####",
			"####.......B........####",
			"####................####",
			"#####g............g#####",
			"######............######",
			"########f......f########",
			"##########DDDD##########",
			"#########......#########",
			"##~~~~~~~f....f~~~~~~~##",
			"#~~~~~~~~======~~~~~~~~#",
			"#~~~~~~~~==v===~~~~~~~~#",
			"#~~g..~~~======~~~~~~~~#",
			"#~.3..=========~~~~~~~~#",
			"#~....~~~==^===~~~~~~~~#",
			"#~~..~~~~==E===~~~~~~~~#",
			"#~~~~~~~~===^==~~~~~~~~#",
			"#~~~~~~~~======~~~..~~~#",
			"#~~~~~~~~=========.2..~#",
			"#~~~~~~~~==v===~~~...g~#",
			"#~~~~~~~~===O==~~~..~~~#",
			"##~~~~~~~======~~~~~~~##",
			"##~~~~~~~f....f~~~~~~~##",
			"####f..............f####",
			"###.......W.......1..###",
			"###..p..........p....###",
			"###.......v......W...###",
			"###b.................###",
			"###bb..S.......t..o..###",
			"####................####",
			"######f........f########",
			"##########....##########",
			"##########....##########",
			"#######..........#######",
			"######g...S......t######",
			"######b.........o.######",
			"#######.....W....#######",
			"########f......f########",
			"##########...###########",
			"#########.....##########",
			"#########..U..##########",
			"#########.....##########",
			"########################",
		],
	},
}


static func is_underground(pos: Vector3) -> bool:
	return pos.x >= UNDERGROUND_X


## Caverna em que a posição está ("" na superfície).
static func cave_at(pos: Vector3) -> String:
	if pos.x < UNDERGROUND_X:
		return ""
	for id: String in ORDER:
		var origin: Vector3 = CAVES[id]["origin"]
		if absf(pos.z - origin.z) < 100.0 and absf(pos.x - origin.x) < 200.0:
			return id
	return ""


static func rows(id: String) -> int:
	return (CAVES[id]["map"] as Array).size()


static func cols(id: String) -> int:
	return (CAVES[id]["map"][0] as String).length()


static func tile(id: String, col: int, row: int) -> String:
	var map: Array = CAVES[id]["map"]
	if row < 0 or row >= map.size() or col < 0 or col >= (map[row] as String).length():
		return "#"
	return (map[row] as String)[col]


## Centro de uma célula no mundo (o mapa fica centrado na origem da caverna).
static func to_world(id: String, col: int, row: int) -> Vector3:
	var origin: Vector3 = CAVES[id]["origin"]
	return origin + Vector3((float(col) - (cols(id) - 1) * 0.5) * CELL, 0.0, (float(row) - (rows(id) - 1) * 0.5) * CELL)


static func spots(id: String, mark: String) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for row in rows(id):
		for col in cols(id):
			if tile(id, col, row) == mark:
				found.append(to_world(id, col, row))
	return found


static func spot(id: String, mark: String) -> Vector3:
	var all := spots(id, mark)
	return all[0] if not all.is_empty() else CAVES[id]["origin"]


## Onde o herói aparece ao descer: um passo à frente da escada.
static func entry_point(id: String) -> Vector3:
	return spot(id, "U") + Vector3(0, 0.1, -CELL * 1.7)


static func exit_trigger(id: String) -> Vector3:
	return spot(id, "U")


## Base da boca na superfície (o terreno é aplainado nessa altura).
static func mouth_base(id: String) -> Vector3:
	var mouth: Vector3 = CAVES[id]["mouth"]
	return Vector3(mouth.x, float(CAVES[id]["mouth_h"]), mouth.z)


static func mouth_point(id: String, local: Vector3) -> Vector3:
	return mouth_base(id) + Basis(Vector3.UP, deg_to_rad(float(CAVES[id]["mouth_yaw"]))) * local


static func mouth_trigger(id: String) -> Vector3:
	return mouth_point(id, Vector3(0, 0, 0.3))


## Onde o herói volta à superfície: alguns passos na frente da boca.
static func surface_exit(id: String) -> Vector3:
	return mouth_point(id, Vector3(0, 0.15, 4.6))


## Posição usada em mapas: quem está embaixo aparece na boca da caverna.
static func surface_proxy(pos: Vector3) -> Vector3:
	var id := cave_at(pos)
	return mouth_base(id) if not id.is_empty() else pos
