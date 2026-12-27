extends RefCounted
## Foto "satélite" do mundo: o Ermo fotografado de cima, ao meio-dia, por
## tests/bake_satellite_map.gd e tratado por tools/tratar_mapa.py. O minimapa e o mapa M desenham esta imagem por
## baixo dos marcadores. Norte (-z) no topo, PX_PER_M pixels por metro.

const TEXTURE_PATH := "res://assets/ui/map/world_satellite.png"
## Retângulo do mundo fotografado (x, z), em metros: o terreno inteiro.
const AREA := Rect2(-300.0, -270.0, 560.0, 820.0)
const PX_PER_M := 6.0

const SnowMap = preload("res://scripts/world/snow_map.gd")
const Desert = preload("res://scripts/world/desert_map.gd")
const DESERT_PATH := "res://assets/ui/map/azhar_satellite.png"
## Terras Nevadas: foto própria.
const SNOW_PATH := "res://assets/ui/map/snow_satellite.png"
const SNOW_AREA := Rect2(-160.0, -1040.0, 320.0, 360.0)

static var _tex := {}


## A textura, ou null se o bake ainda não foi feito.
static func texture(snow := false, desert := false) -> Texture2D:
	var path := DESERT_PATH if desert else (SNOW_PATH if snow else TEXTURE_PATH)
	if _tex.has(path):
		return _tex[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_tex[path] = tex
	return tex


## Coordenada de textura (0..1) de um ponto do mundo.
static func uv(x: float, z: float) -> Vector2:
	var area := Desert.AREA if Desert.holds(x) else (SNOW_AREA if SnowMap.holds(z) else AREA)
	return Vector2((x - area.position.x) / area.size.x, (z - area.position.y) / area.size.y)
