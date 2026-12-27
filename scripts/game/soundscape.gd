extends Node
## O som de cada lugar: mar, brejo, neve, caverna, mata de dia e grilos à noite.
## Filho do SoundManager. `region()` também escolhe a música do lugar (sound_manager.gd).
## Fundos: assets/audio/ambience (tools/build_ambience.py). Bichos do mar que aparecem na tela
## falam por conta própria em coastal_life.gd e bird_life.gd; aqui ficam só os que estão longe.

const CaveMaps = preload("res://scripts/world/cave_maps.gd")
const FarPlaces = preload("res://scripts/world/far_places.gd")
const SnowMap = preload("res://scripts/world/snow_map.gd")
const DesertStorm = preload("res://scripts/world/desert_storm.gd")

## Arquivo e volume (dB) de cada fundo quando ele está sozinho.
const BEDS := {
	"sea_shore": ["res://assets/audio/ambience/sea_shore.ogg", 7.0],
	"sea_open": ["res://assets/audio/ambience/sea_open.ogg", 7.0],
	"swamp": ["res://assets/audio/ambience/swamp.ogg", 12.0],
	"wind_snow": ["res://assets/audio/ambience/wind_snow.ogg", 11.0],
	"cave": ["res://assets/audio/ambience/cave.ogg", 13.0],
	"night": ["res://assets/audio/ambience/night.ogg", 12.0],
	"forest": ["res://assets/audio/packs/ambience_forest/fb.mp3", -6.0],
}
const ISLAND := Vector2(78.0, 394.0)
const FADE := 0.55            # quanto do caminho até o volume certo se anda por segundo
const SEA_MUSIC := 34.0       # metros terra adentro em que a música do mar começa
const SEA_MUSIC_OUT := 48.0   # e em que ela acaba (folga para não ficar trocando)

var _players := {}            # fundo -> AudioStreamPlayer
var _now := {}                # fundo -> volume atual, 0..1
var _goal := {}
var _region := ""
var _gull := 6.0
var _whale := 25.0


func _ready() -> void:
	for id: String in BEDS:
		var p := AudioStreamPlayer.new()
		p.name = id
		p.bus = "Ambience"
		p.volume_db = -60.0
		add_child(p)
		_players[id] = p
		_now[id] = 0.0
		_goal[id] = 0.0


## Metros da linha da praia: positivo em terra, negativo mar adentro.
static func inland(at: Vector3) -> float:
	return WorldTerrain.coast_z(at.x) - at.z


## Lugar com música própria: "cave", "crypt", "snow", "swamp", "sea" ou "" (campo e vila).
func region(at: Vector3) -> String:
	if CaveMaps.is_underground(at):
		_region = "crypt" if CaveMaps.cave_at(at) == "cripta" else "cave"
	elif SnowMap.holds(at.z):
		_region = "snow"
	elif FarPlaces.swamp_at(at.x, at.z) > (0.05 if _region == "swamp" else 0.35):
		_region = "swamp"
	elif inland(at) < (SEA_MUSIC_OUT if _region == "sea" else SEA_MUSIC):
		_region = "sea"
	else:
		_region = ""
	return _region


## Quanto de cada fundo se ouve ali, 0..1.
static func blend(at: Vector3, phase: String, swimming := false) -> Dictionary:
	if WorldTerrain.Desert.holds(at.x):
		var pond := WorldTerrain.Desert.pool_distance(Vector2(at.x,at.z)-WorldTerrain.Desert.CENTER)
		return {"wind_snow":lerpf(.34,1.,DesertStorm.force),"sea_shore":.34*(1.-smoothstep(1.,2.,pond)),"night":.4 if phase=="night" else 0.}
	if CaveMaps.is_underground(at):
		return {"cave": 1.0}
	if SnowMap.holds(at.z):
		return {"wind_snow": 1.0}
	var land := inland(at)
	var shore := 1.0 - smoothstep(6.0, 62.0, land)
	var out := smoothstep(4.0, 42.0, -land)
	var island := 1.0 - smoothstep(24.0, 48.0, Vector2(at.x, at.z).distance_to(ISLAND))
	shore *= lerpf(1.0, 0.30, out * (1.0 - island))
	var open := maxf(out * (1.0 - island * 0.7), 0.65 if swimming and land < 4.0 else 0.0)
	var bog := smoothstep(0.0, 0.7, FarPlaces.swamp_at(at.x, at.z))
	var field := (1.0 - bog) * smoothstep(4.0, 60.0, land)
	var dark := 1.0 if phase == "night" else (0.45 if phase == "dusk" else 0.0)
	return {"sea_shore": shore, "sea_open": open, "swamp": bog, "night": field * dark, "forest": field * (1.0 - dark)}


func set_place(at: Vector3, phase: String, swimming: bool) -> void:
	var mix := blend(at, phase, swimming)
	for id: String in _goal:
		_goal[id] = float(mix.get(id, 0.0))


func quiet() -> void:
	for id: String in _goal:
		_goal[id] = 0.0


func level(id: String) -> float:
	return float(_now.get(id, 0.0))


func goal(id: String) -> float:
	return float(_goal.get(id, 0.0))


func _process(delta: float) -> void:
	for id: String in _players:
		var v := move_toward(float(_now[id]), float(_goal[id]), delta * FADE)
		var p: AudioStreamPlayer = _players[id]
		if v <= 0.001:
			_now[id] = v
			if p.playing:
				p.stop()
			continue
		if not p.playing:
			_start(p, id)
		elif is_equal_approx(v, float(_now[id])):
			continue
		_now[id] = v
		p.volume_db = float(BEDS[id][1]) + linear_to_db(v)


func _start(p: AudioStreamPlayer, id: String) -> void:
	if p.stream == null:
		var path := str(BEDS[id][0])
		if not ResourceLoader.exists(path):
			return
		p.stream = load(path) as AudioStream
		if p.stream != null and "loop" in p.stream:
			p.stream.set("loop", true)
	if p.stream != null:      # nunca começa do mesmo ponto
		p.play(randf() * p.stream.get_length())


## Vida ao longe: uma gaivota que passa e, no mar fundo, uma baleia que canta.
func distant_life(delta: float, at: Vector3, phase: String, sm: Node) -> void:
	if _region != "sea":
		return
	_gull -= delta
	if _gull <= 0.0:
		_gull = randf_range(9.0, 21.0)
		if phase not in ["night", "dusk"]:
			var a := randf() * TAU
			sm.call("play_3d", "gull_laugh" if randf() < 0.3 else "gull_call", at + Vector3(cos(a) * 24.0, 9.0, sin(a) * 24.0), 44.0, -3.0, 0.08)
	_whale -= delta
	if _whale <= 0.0:
		_whale = randf_range(38.0, 80.0)
		if inland(at) < -14.0:
			sm.call("play_3d", "whale_song", at + Vector3(randf_range(-20.0, 20.0), -3.0, 26.0), 50.0, 0.0, 0.08)
