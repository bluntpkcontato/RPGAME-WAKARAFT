extends RefCounted
## Ícones dos lugares, os mesmos no minimapa e no mapa M: uma medalha escura com
## aro colorido e a figura do lugar. As figuras saem de tools/icones_mapa.py.

const SHEET := "res://assets/ui/map/map_icons.png"
const CELL := 64.0
## Mesma ordem da folha, 8 por linha.
const ORDER := ["village", "cave", "crypt", "tree", "tower", "ruins", "drop", "reeds", "pines", "crystal", "abbey", "mill",
	"teapot", "palm", "arch", "ship", "camp", "mine", "anchor", "falls", "sun", "antler", "lantern", "peaks", "altar", "wagon",
	"bazaar", "bones", "pit", "pyramid", "colossus", "waystone", "flag", "fire", "swords", "bag", "hammer", "chest"]

const PLATE := Color(0.075, 0.058, 0.048, 0.94)
const INK := Color(0.03, 0.025, 0.02, 0.85)
const TOWN := Color("#f0c46a")
const DANGER := Color("#e8714f")
const WILD := Color("#dccfae")
const ICE := Color("#74e4ff")
const TRAVEL := Color("#5bd6e7")

## Começo do nome do lugar -> [figura, cor do aro, importância (3 = vila, 2 = lugar, 1 = detalhe)].
const PLACES := {
	"Portão do Sol": ["sun", Color("#ffca49"), 3],
	"Ponte Sul": ["", WILD, 0], "Ponte": ["", WILD, 0],
	"Bosque das Brumas": ["pines", WILD, 2], "Bosque": ["tree", WILD, 1],
	"Caverna": ["cave", DANGER, 2], "Toca": ["cave", DANGER, 2], "Cripta": ["crypt", DANGER, 2],
	"Pomar": ["tree", WILD, 2], "Vigia": ["tower", WILD, 2], "Mirante dos Rochedos": ["tower", WILD, 2], "Mirante": ["tower", WILD, 1],
	"Ruínas": ["ruins", WILD, 2], "Lagoa": ["drop", WILD, 1], "Vila dos Mineiros": ["ruins", DANGER, 2],
	"Vila Galhada": ["antler", TOWN, 3], "Vila": ["village", TOWN, 3], "Baixada": ["tree", WILD, 1], "Brejo": ["reeds", WILD, 2],
	"Torre dos Cristais": ["crystal", WILD, 2], "Abadia": ["abbey", WILD, 2], "Moinho": ["mill", TOWN, 3], "Colinas": ["teapot", WILD, 2],
	"Ilha": ["palm", WILD, 2], "Passagem": ["arch", ICE, 3], "Enseada do Naufrágio": ["ship", WILD, 2], "Acampamento das Marés": ["camp", WILD, 2],
	"Mina Desabada": ["mine", DANGER, 2], "Porto": ["anchor", TOWN, 3], "Cachoeira": ["falls", WILD, 2],
	"Portão do Degelo": ["arch", ICE, 3], "Paredão": ["antler", WILD, 1], "Lago": ["drop", WILD, 2], "Enseada Turquesa": ["drop", WILD, 1],
	"Cais": ["anchor", TOWN, 2], "Acampamento": ["camp", WILD, 2], "Forte": ["tower", DANGER, 2], "Arco Partido": ["ruins", WILD, 2],
	"Cabana": ["village", WILD, 1], "Santuário": ["altar", ICE, 2], "Torre da Lanterna": ["lantern", WILD, 2], "Picos": ["peaks", WILD, 1],
	"Altar": ["altar", DANGER, 2],
	"Caravana": ["wagon", WILD, 2], "Oásis": ["palm", WILD, 2], "Mercado": ["bazaar", TOWN, 3], "Arcos": ["arch", WILD, 2],
	"Garganta": ["bones", DANGER, 2], "Sepulcros": ["crypt", DANGER, 2], "Poço": ["pit", DANGER, 2], "Pirâmide": ["pyramid", TOWN, 3],
	"Minas": ["mine", WILD, 2], "Aldeia": ["village", TOWN, 3], "Cemitério": ["ship", DANGER, 2], "Campo de Vidro": ["crystal", WILD, 2],
	"Colosso": ["colossus", WILD, 2], "Avenida": ["ruins", WILD, 2],
}

static var _sheet: Texture2D


## [figura, cor, importância] de um lugar pelo nome; o começo mais longo ganha.
static func of(place: String) -> Array:
	var best := ""
	for start: String in PLACES:
		if place.begins_with(start) and start.length() > best.length():
			best = start
	return PLACES[best] if best != "" else ["waystone", WILD, 1]


## Só a figura, centrada em `at`, com `side` pixels de lado.
static func glyph(on: CanvasItem, at: Vector2, icon: String, side: float, color: Color) -> void:
	if _sheet == null:
		_sheet = load(SHEET) as Texture2D
	var i := ORDER.find(icon)
	if _sheet == null or i < 0:
		return
	var from := Rect2(Vector2(i % 8, i / 8) * CELL, Vector2(CELL, CELL))
	on.draw_texture_rect_region(_sheet, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), from, color)


static func medal(on: CanvasItem, at: Vector2, icon: String, r: float, ring: Color, lit := false) -> void:
	on.draw_circle(at + Vector2(0, r * 0.12), r + 1.8, Color(0, 0, 0, 0.45), true, -1.0, true)
	on.draw_circle(at, r, PLATE.lightened(0.16) if lit else PLATE, true, -1.0, true)
	on.draw_arc(at, r - 0.4, 0.0, TAU, 40, ring, maxf(1.2, r * 0.13), true)
	glyph(on, at, icon, r * 1.42, Color("#fff6e2") if lit else Color("#f3e6cb"))
