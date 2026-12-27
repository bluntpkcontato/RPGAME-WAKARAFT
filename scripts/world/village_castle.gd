extends Node3D
## O castelo do Ermo, ao norte da vila: muralha com torres e portão, pátio e o
## palácio (salão do trono, quartos do rei, da princesa, de hóspedes e da
## guarda). O rei fica no trono; guardas reais nas portas.
##
## A câmera é fixa e olha do sudeste. Por fora o palácio tem telhado e paredes
## inteiras; quando o jogador local entra, o telhado e a parte alta das paredes
## da frente (grupo "Casca") somem e dá para ver os aposentos. No pátio some só o alto do
## portão e das torres do sudeste (grupo "Frente"), que ficam entre a câmera e o herói.
##
## Fica no alto de uma colina (WorldTerrain.CASTLE_RISE) e toda a alvenaria sai de castle_kit.gd.
##
## Tudo local à posição do castelo: x = leste, z = sul, portão em z = +16.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Props = preload("res://scripts/world/prop_models.gd")
const NpcUniform = preload("res://scripts/player/npc_uniform.gd")
const VillageGuard = preload("res://scripts/world/village_guard.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Kit = preload("res://scripts/world/castle_kit.gd")

const WALL_HALF := 18.0
const WALL_NORTH := -18.0
const WALL_SOUTH := 16.0
const GATE_X := 4.7
const KEEP_HALF := 12.0
const KEEP_NORTH := -16.0
const KEEP_SOUTH := 6.0
const KEEP_HIGH := 4.6
const WING := 7.4          # altura das paredes do palácio vistas de fora
const CUT := 0.95          # altura que sobra das paredes da frente com você dentro
const HALL_HALF := 5.5
const DAIS := 0.36

var _shell: Node3D
var _front: Node3D
var _furn: Node3D
var _in_court := false
var _seated_king: Node3D
var _walking_king: Node3D
var _king_marks: Array[Label3D] = []
var _inside := false
var _cache := {}
var _wall: StandardMaterial3D
var _wall_dark: StandardMaterial3D
var _trim: StandardMaterial3D
var _floor: StandardMaterial3D
var _wood: StandardMaterial3D
var _wood_dark: StandardMaterial3D
var _gold: StandardMaterial3D
var _iron: StandardMaterial3D
var _red: StandardMaterial3D
var _linen: StandardMaterial3D


func _ready() -> void:
	WorldBuild.begin(self)
	name = "Castle"
	add_to_group("castle")
	_wall = Kit.surface("pedra", Kit.IVORY)
	_wall_dark = Kit.surface("pedra", Kit.SHADE)
	_trim = Kit.trim()
	_floor = Kit.surface("pedra", "#8f8474")
	_wood = Craft.mat("wood", "#7d4f2c")
	_wood_dark = Craft.mat("wood", "#4e3019")
	_gold = Craft.mat("iron", "#e2b446")
	_iron = Craft.mat("iron", "#3b3d42")
	_red = Craft.mat("cloth", Kit.CRIMSON)
	_linen = Craft.mat("cloth", "#efe8d8")

	_front = Node3D.new()
	_front.name = "Frente"
	_front.set_meta("live", true)
	add_child(_front)
	_furn = Node3D.new()
	_furn.name = "Interior"
	_furn.set_meta("live", true)
	add_child(_furn)
	_outer_walls()
	await WorldBuild.breathe()
	_gatehouse()
	await WorldBuild.breathe()
	_royal_ramp()
	await WorldBuild.breathe()
	_keep()
	await WorldBuild.breathe()
	_throne_hall()
	await WorldBuild.breathe()
	_bedrooms()
	await WorldBuild.breathe()
	_courtyard()
	await WorldBuild.breathe()
	_shell = Node3D.new()
	_shell.name = "Casca"
	add_child(_shell)
	_keep_shell()
	await WorldBuild.breathe()
	# Uma malha por material: o castelo inteiro custa poucas chamadas de desenho.
	_shell.set_meta("live", true)
	Craft.bake(self)
	await WorldBuild.breathe()
	for found: Node in _furn.find_children("*", "MeshInstance3D", true, false):
		(found as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Craft.bake(_furn)
	for found: Node in _furn.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 62.0
	await WorldBuild.breathe()
	Craft.bake(_shell)
	await WorldBuild.breathe()
	Craft.bake(_front)
	await WorldBuild.breathe()
	await _people()
	WorldBuild.done(self)


var _director: Node
var _players_root: Node
var _marks_wait := 0.0
var _last_player_at := Vector3.INF


func _process(delta: float) -> void:
	_marks_wait -= delta
	if _marks_wait <= 0.0:
		_marks_wait = 0.25
		if _director == null or not is_instance_valid(_director):
			_director = get_tree().get_first_node_in_group("director")
		if _director != null and _walking_king != null:
			var in_court := str(_director.get("phase")) in ["day", "dawn"] and bool(_director.call("is_running"))
			_walking_king.visible = in_court
			_seated_king.visible = not in_court
			_refresh_marks(_director)
	if _players_root == null or not is_instance_valid(_players_root):
		var scene := get_tree().current_scene
		_players_root = scene.get_node_or_null("Players") if scene != null else null
	if _players_root == null:
		return
	for player: Node3D in _players_root.get_children():
		if not player.is_multiplayer_authority():
			continue
		var at := to_local(player.global_position)
		if at.distance_squared_to(_last_player_at) < 0.0025:
			return
		_last_player_at = at
		var inside := absf(at.x) < KEEP_HALF + 0.3 and at.z > KEEP_NORTH - 0.3 and at.z < KEEP_SOUTH + 0.2 \
				and at.y < KEEP_HIGH      # quem passa voando por cima está fora
		if inside != _inside:
			_inside = inside
			_shell.visible = not inside
		var court := absf(at.x) < WALL_HALF and at.z > WALL_NORTH and at.z < WALL_SOUTH + 0.4 and at.y < 9.0
		if court != _in_court:
			_in_court = court
			_front.visible = not court
		return


## 0 a 1: quanto a câmera deve abrir para mostrar o castelo a quem está neste ponto (isometric_camera.gd).
func vista(point: Vector3) -> float:
	var at := to_local(point)
	return smoothstep(44.0, 31.0, at.z) * smoothstep(15.0, 18.0, at.z) * smoothstep(17.0, 9.0, absf(at.x - 2.0))


func _ground(x: float, z: float) -> float:
	return WorldTerrain.height_at(global_position.x + x, global_position.z + z) - global_position.y


## Caixa chanfrada a partir de dois cantos, com colisor opcional.
func _box(parent: Node3D, material: Material, low: Vector3, high: Vector3, collide := false, bevel := 0.03) -> void:
	Craft.block(parent, material, high - low, (low + high) * 0.5, Vector3.ZERO, bevel)
	if collide:
		Craft.solid(parent, (low + high) * 0.5, high - low)


func _light(at: Vector3, energy: float, reach: float, color := Color("#ffc27a")) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 28.0
	light.distance_fade_length = 10.0
	add_child(light)


# --- Muralha ------------------------------------------------------------------

func _outer_walls() -> void:
	var h := 4.4
	for run: Array in [
		[Vector3(-WALL_HALF, 0, WALL_NORTH), Vector3(WALL_HALF, 0, WALL_NORTH)],
		[Vector3(-WALL_HALF, 0, WALL_NORTH), Vector3(-WALL_HALF, 0, WALL_SOUTH)],
		[Vector3(WALL_HALF, 0, WALL_NORTH), Vector3(WALL_HALF, 0, WALL_SOUTH)],
		[Vector3(-WALL_HALF, 0, WALL_SOUTH), Vector3(-GATE_X, 0, WALL_SOUTH)],
		[Vector3(GATE_X, 0, WALL_SOUTH), Vector3(WALL_HALF, 0, WALL_SOUTH)],
	]:
		Kit.rampart(self, run[0], run[1], h, 1.2, Kit.IVORY)
	# Embasamento enterrado: a colina desce e nenhuma torre fica com o pé no ar.
	for x: float in [-WALL_HALF, WALL_HALF]:
		_box(self, _wall_dark, Vector3(x - 0.9, -1.2, WALL_NORTH - 0.9), Vector3(x + 0.9, 0.35, WALL_SOUTH + 0.9), false, 0.0)
	_box(self, _wall_dark, Vector3(-WALL_HALF, -1.2, WALL_NORTH - 0.9), Vector3(WALL_HALF, 0.35, WALL_NORTH + 0.9), false, 0.0)
	_tower(Vector3(-WALL_HALF, 0, WALL_NORTH), 2.6, 9.4, 7.4)
	_tower(Vector3(WALL_HALF, 0, WALL_NORTH), 2.6, 8.6, 7.0)
	_tower(Vector3(-WALL_HALF, 0, WALL_SOUTH), 2.7, 8.6, 7.2)
	_tower(Vector3(WALL_HALF, 0, WALL_SOUTH), 2.7, 8.6, 7.2, true)
	_tower(Vector3(WALL_HALF, 0, -1.0), 1.8, 6.8, 5.2, true)
	_tower(Vector3(-WALL_HALF, 0, -1.0), 1.8, 6.8, 5.2)


## Torre da muralha com colisor; `hides` põe o alto dela no grupo que some para quem está no pátio.
func _tower(at: Vector3, r: float, h: float, roof: float, hides := false) -> void:
	var opts := {"roof": roof, "flag": true, "windows": 4}
	if hides:
		opts["cut"] = 3.4
		opts["low"] = self
	Kit.tower(_front if hides else self, at, r, h, opts)
	Craft.lathe(self, _wall_dark, [Vector2(r * 1.24, -1.4), Vector2(r * 1.24, 0.02)], at, 24)
	Craft.solid(self, at + Vector3(0, 1.5, 0), Vector3(r * 2.0, 5.0, r * 2.0))


## Portão: duas torres gêmeas e, entre elas, a casa da guarda com varanda real e a grade levantada.
func _gatehouse() -> void:
	var z := WALL_SOUTH
	for x: float in [-GATE_X, GATE_X]:
		_tower(Vector3(x, 0, z), 2.0, 9.6, 6.8, true)
		_banner(_front, Vector3(x, 8.2, z + 2.12), 0.0, 1.25, 4.2)
		_banner(_front, Vector3(x + 2.12, 7.6, z), PI * 0.5, 1.0, 2.8)
	# Pilares e arco da passagem (ficam sempre).
	for s: float in [-1.0, 1.0]:
		_box(self, _wall, Vector3(minf(s * 2.35, s * 2.95), 0, z - 1.5), Vector3(maxf(s * 2.35, s * 2.95), 3.4, z + 1.5), false, 0.05)
		_box(self, _trim, Vector3(minf(s * 2.25, s * 3.0), 0, z - 1.6), Vector3(maxf(s * 2.25, s * 3.0), 0.35, z + 1.6), false, 0.05)
		_box(self, _trim, Vector3(minf(s * 2.25, s * 3.0), 3.4, z - 1.6), Vector3(maxf(s * 2.25, s * 3.0), 3.55, z + 1.6), false, 0.05)
	var f := _front
	_box(f, _wall, Vector3(-2.95, 4.0, z - 1.5), Vector3(2.95, 8.0, z + 1.5), false, 0.05)
	_box(f, _trim, Vector3(-3.05, 7.9, z - 1.75), Vector3(3.05, 8.12, z + 1.75))
	for side: float in [-1.0, 1.0]:
		var at := z + side * 1.52
		Craft.tube(f, _trim, Craft.arc_points(Vector3(-2.4, 2.6, at), Vector3(0, 6.0, at), Vector3(2.4, 2.6, at), 22), 0.24, 8)
		for s: float in [-1.0, 1.0]:      # o arco nasce de uma coluna, não do ar
			Kit.column(self, Vector3(s * 2.4, 0, at), 2.6, 0.25)
		for i in 5:
			Craft.block(f, _wall, Vector3(0.7, 0.62, 0.36), Vector3(-2.3 + i * 1.15, 8.42, z + side * 1.42), Vector3.ZERO, 0.05)
			Craft.block(f, _trim, Vector3(0.82, 0.13, 0.48), Vector3(-2.3 + i * 1.15, 8.8, z + side * 1.42), Vector3.ZERO, 0.04)
	for s: float in [-1.0, 1.0]:      # enchimento do arco
		Kit.panel(f, _wall, PackedVector2Array([Vector2(s * 2.95, 2.6), Vector2(s * 2.4, 2.6), Vector2(s * 1.7, 3.42), Vector2(s * 0.9, 4.02), Vector2(s * 2.95, 4.02)]), 2.96, Vector3(0, 0, z))
	Kit.window(f, Vector3(0, 6.5, z + 1.52), 0.0, 1.3, 1.9, ["#2f6fd0", "#e0a93a", "#2f6fd0"])
	for x: float in [-1.75, 1.75]:
		Kit.window(f, Vector3(x, 6.3, z + 1.52), 0.0, 0.55, 1.3)
	_crest(f, Vector3(0, 4.75, z + 1.72), 0.62)
	Kit.gem(f, Vector3(0, 9.6, z), 0.42, 1.0, 0.75, 14.0)
	Craft.lathe(f, _gold, [Vector2(0.7, 8.1), Vector2(0.5, 8.3), Vector2(0.22, 8.5), Vector2(0.34, 8.8), Vector2(0.0, 8.86)], Vector3(0, 0, z), 14)
	for i in 8:
		var x := -1.9 + i * 0.543
		Craft.tube(f, _iron, [Vector3(x, 3.15, z - 0.2), Vector3(x, 4.1, z - 0.2)], [0.02, 0.06], 6)
	Craft.tube(f, _iron, [Vector3(-2.3, 3.45, z - 0.2), Vector3(2.3, 3.45, z - 0.2)], 0.05, 6)


## Brasão do Ermo: escudo azul de borda dourada com o cristal.
func _crest(parent: Node3D, at: Vector3, r: float) -> void:
	var shield := func(k: float) -> PackedVector2Array: return PackedVector2Array([Vector2(-k, k), Vector2(k, k), Vector2(k * 0.96, -k * 0.1), Vector2(k * 0.55, -k * 0.85), Vector2(0, -k * 1.3), Vector2(-k * 0.55, -k * 0.85), Vector2(-k * 0.96, -k * 0.1)])
	Kit.panel(parent, Craft.mat("iron", Kit.GOLD), shield.call(r), 0.14, at)
	Kit.panel(parent, Craft.mat("", "#2b56b8"), shield.call(r * 0.8), 0.2, at)
	Kit.panel(parent, Craft.mat("", "#bfefff"), PackedVector2Array([Vector2(0, r * 0.6), Vector2(r * 0.3, 0), Vector2(0, -r * 0.8), Vector2(-r * 0.3, 0)]), 0.26, at)


## Subida real: guarda-corpo de pedra acompanhando a colina, cavaleiros de pedra e lanternas.
func _royal_ramp() -> void:
	for s: float in [-1.0, 1.0]:
		var x := s * 4.5
		var tops: Array = []
		for i in 4:
			var z := 19.6 + i * 2.5
			var y := _ground(x, z)
			Craft.block(self, _wall, Vector3(0.62, 1.9, 0.62), Vector3(x, y + 0.2, z), Vector3.ZERO, 0.05)
			Craft.block(self, _trim, Vector3(0.8, 0.16, 0.8), Vector3(x, y + 1.2, z), Vector3.ZERO, 0.05)
			if i == 0 or i == 3:
				Craft._lantern(self, Vector3(x, y + 1.46, z), 7.0)
			else:
				Craft.ball(self, _trim, Vector3(x, y + 1.46, z), 0.24)
			tops.append(Vector3(x, y + 1.0, z))
		for i in 3:
			var a: Vector3 = tops[i]
			var b: Vector3 = tops[i + 1]
			# Corrimão e mureta de base seguem a curva do morro; cada balaústre nasce na mureta.
			var rail: Array = []
			for k in 7:
				var z := lerpf(a.z, b.z, k / 6.0)
				rail.append(Vector3(x, _ground(x, z) + 1.02, z))
			Craft.tube(self, _trim, rail, 0.14, 8)
			for k in 6:
				var mid: Vector3 = (rail[k] + rail[k + 1]) * 0.5
				var tilt := rad_to_deg(atan2(rail[k].y - rail[k + 1].y, rail[k + 1].z - rail[k].z))
				Craft.block(self, _trim, Vector3(0.4, 0.62, (rail[k + 1] as Vector3).distance_to(rail[k]) + 0.03), mid - Vector3(0, 1.12, 0), Vector3(tilt, 0, 0), 0.03)
			for k in 4:
				var z := lerpf(a.z, b.z, (k + 0.8) / 4.6)
				Craft.lathe(self, _trim, [Vector2(0.14, -0.86), Vector2(0.14, -0.78), Vector2(0.08, -0.72), Vector2(0.15, -0.46), Vector2(0.07, -0.2), Vector2(0.13, -0.1), Vector2(0.13, 0.0)], Vector3(x, _ground(x, z) + 1.0, z), 10)
			var body := Craft.node(self, (a + b) * 0.5 - Vector3(0, 0.4, 0))
			Craft.solid(body, Vector3.ZERO, Vector3(0.5, 1.9, 2.5))
		var at := Vector3(s * 7.6, 0, 21.6)
		Kit.knight_statue(self, at + Vector3(0, _ground(at.x, at.z), 0), 0.0)
		for z: float in [19.8, 24.2]:
			Kit.cypress(self, Vector3(s * 10.6, _ground(s * 10.6, z) - 0.1, z), 4.2)


## Estandarte carmesim com barra dourada, ponta em V e brasão.
static func hang_banner(parent: Node3D, at: Vector3, yaw: float, width: float, height: float) -> void:
	var n := Craft.node(parent, at, yaw)
	var rows: Array = []
	for i in 7:
		var t := i / 6.0
		var row: Array = []
		for k in 5:
			var u := k / 4.0 - 0.5
			var drop := height * t + (0.28 * (1.0 - absf(u) * 2.0) if i == 6 else 0.0)
			row.append(Vector3(u * width, -drop, sin(t * 5.0 + u * 4.0) * 0.035 + 0.02))
		rows.append(row)
	Craft.cloth(n, Craft.mat("cloth", Kit.CRIMSON), rows)
	for u: float in [-0.5, 0.5]:
		Craft.tube(n, Kit.gold(), [Vector3(u * width, 0, 0.04), Vector3(u * width, -height, 0.04)], 0.025, 6)
	Craft.tube(n, Kit.gold(), [Vector3(-width * 0.62, 0.02, 0.02), Vector3(width * 0.62, 0.02, 0.02)], 0.05, 8)
	for u: float in [-0.66, 0.66]:
		Craft.ball(n, Kit.gold(), Vector3(u * width, 0.02, 0.02), 0.08)
	# Brasão: coroa de três pontas sobre um losango.
	Craft.block(n, Kit.gold(), Vector3(width * 0.34, width * 0.34, 0.03), Vector3(0, -height * 0.45, 0.07), Vector3(0, 0, 45), 0.01)
	for k in 3:
		var x := (k - 1) * width * 0.16
		Craft.tube(n, Kit.gold(), [Vector3(x, -height * 0.45 + width * 0.3, 0.07), Vector3(x * 1.2, -height * 0.45 + width * (0.52 if k == 1 else 0.44), 0.07)], [0.05, 0.01], 6)


func _banner(parent: Node3D, at: Vector3, yaw: float, width: float, height: float) -> void:
	hang_banner(parent, at, yaw, width, height)


# --- Palácio: paredes que ficam sempre ------------------------------------------

func _keep() -> void:
	var k := KEEP_HALF
	# Piso de pedra e soleira.
	_box(_furn, _floor, Vector3(-k, -0.2, KEEP_NORTH), Vector3(k, 0.02, KEEP_SOUTH), false, 0.0)
	var tiles := [Craft.mat("", "#c9bfa9"), Craft.mat("", "#a89c86")]
	var tile := 1.5
	for ix in int(2.0 * k / tile):
		for iz in int((KEEP_SOUTH - KEEP_NORTH) / tile + 0.99):
			var x := -k + ix * tile
			var z := KEEP_NORTH + iz * tile
			Craft.block(_furn, tiles[(ix + iz) % 2], Vector3(tile - 0.04, 0.06, minf(tile, KEEP_SOUTH - z) - 0.04),
					Vector3(x + tile * 0.5, 0.02, z + minf(tile, KEEP_SOUTH - z) * 0.5), Vector3.ZERO, 0.015)
	_box(self, _trim, Vector3(-2.0, -0.2, KEEP_SOUTH), Vector3(2.0, 0.09, KEEP_SOUTH + 0.9))
	# Fundos (norte e oeste): altos.
	_box(self, _wall, Vector3(-k - 0.6, 0, KEEP_NORTH - 0.6), Vector3(k + 0.6, KEEP_HIGH, KEEP_NORTH), true, 0.06)
	_box(self, _wall, Vector3(-k - 0.6, 0, KEEP_NORTH), Vector3(-k, KEEP_HIGH, KEEP_SOUTH + 0.6), true, 0.06)
	_box(self, _trim, Vector3(-k - 0.7, KEEP_HIGH, KEEP_NORTH - 0.7), Vector3(k + 0.7, KEEP_HIGH + 0.2, KEEP_NORTH + 0.08))
	_box(self, _trim, Vector3(-k - 0.7, KEEP_HIGH, KEEP_NORTH), Vector3(-k + 0.08, KEEP_HIGH + 0.2, KEEP_SOUTH + 0.7))
	# Frente (sul e leste): só o rodapé; o resto está na Casca.
	for run: Array in [[Vector3(-k, 0, KEEP_SOUTH), Vector3(-1.7, CUT, KEEP_SOUTH + 0.6)],
			[Vector3(1.7, 0, KEEP_SOUTH), Vector3(k + 0.6, CUT, KEEP_SOUTH + 0.6)],
			[Vector3(k, 0, KEEP_NORTH), Vector3(k + 0.6, CUT, KEEP_SOUTH)]]:
		_box(self, _wall, run[0], run[1], false, 0.05)
		_box(self, _trim, Vector3(run[0].x - 0.06, CUT, run[0].z - 0.06), Vector3(run[1].x + 0.06, CUT + 0.1, run[1].z + 0.06))
		Craft.solid(self, Vector3((run[0].x + run[1].x) * 0.5, 1.4, (run[0].z + run[1].z) * 0.5),
				Vector3(run[1].x - run[0].x, 2.8, run[1].z - run[0].z))
	for x: float in [-1.85, 1.85]:   # umbrais da porta
		Craft.lathe(self, _trim, [Vector2(0.3, 0), Vector2(0.24, 0.12), Vector2(0.2, 0.3), Vector2(0.2, 1.15), Vector2(0.27, 1.25)],
				Vector3(x, 0, KEEP_SOUTH + 0.62), 14)
	# Paredes entre o salão e os quartos, com portas.
	for side: float in [-1.0, 1.0]:
		var x := side * HALL_HALF
		for span: Array in [[KEEP_NORTH, -11.2], [-8.8, -0.7], [1.7, KEEP_SOUTH]]:
			_partition(Vector3(x - 0.16, 0, span[0]), Vector3(x + 0.16, 1.35, span[1]))
		var x0 := minf(side * HALL_HALF, side * KEEP_HALF)
		var x1 := maxf(side * HALL_HALF, side * KEEP_HALF)
		_partition(Vector3(x0, 0, -5.16), Vector3(x1, 1.35, -4.84))


func _partition(low: Vector3, high: Vector3) -> void:
	_box(self, _wall, low, high, true, 0.04)
	_box(self, _trim, Vector3(low.x - 0.05, high.y, low.z - 0.05), Vector3(high.x + 0.05, high.y + 0.09, high.z + 0.05))


# --- Salão do trono -------------------------------------------------------------

func _throne_hall() -> void:
	# Estrado de três degraus, com rampa invisível para subir.
	for i in 3:
		var grow := (2 - i) * 0.42
		_box(_furn, Craft.mat("", "#d6ccb6" if i == 2 else "#b3a791"), Vector3(-3.0 - grow, 0.04 + i * 0.12 - 0.04, KEEP_NORTH), Vector3(3.0 + grow, 0.04 + (i + 1) * 0.12 - 0.02, -11.6 + grow), false, 0.04)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var ramp := ConvexPolygonShape3D.new()
	ramp.points = PackedVector3Array([Vector3(-3.4, 0, -10.5), Vector3(3.4, 0, -10.5), Vector3(3.4, DAIS, -11.7), Vector3(-3.4, DAIS, -11.7),
			Vector3(3.4, DAIS, KEEP_NORTH), Vector3(-3.4, DAIS, KEEP_NORTH), Vector3(3.4, 0, KEEP_NORTH), Vector3(-3.4, 0, KEEP_NORTH)])
	var col := CollisionShape3D.new()
	col.shape = ramp
	body.add_child(col)
	add_child(body)
	# Tapete vermelho do portão até o trono, com friso dourado.
	var strips := [[KEEP_SOUTH + 8.6, -10.76, 0.07], [-10.76, -11.18, 0.16], [-11.18, -11.6, 0.28], [-11.6, -13.9, 0.41]]
	for strip: Array in strips:
		var z0: float = strip[1]
		var z1: float = strip[0]
		var y: float = strip[2]
		_box(_furn, _red, Vector3(-1.15, y - 0.06, z0), Vector3(1.15, y, z1), false, 0.0)
		for x: float in [-1.02, 0.94]:
			_box(_furn, _gold, Vector3(x, y - 0.02, z0), Vector3(x + 0.08, y + 0.008, z1), false, 0.0)
	_throne(Vector3(0, DAIS, -14.4))
	# Parede do fundo: vitrais e estandartes.
	for x: float in [-3.4, 3.4]:
		_banner(_furn, Vector3(x, 4.2, KEEP_NORTH + 0.06), 0.0, 1.3, 2.7)
	_window(_furn, Vector3(0, 2.5, KEEP_NORTH + 0.04), 0.0, 1.9, 1.5)
	for x: float in [-9.0, 9.0]:
		_window(_furn, Vector3(x, 2.1, KEEP_NORTH + 0.04), 0.0, 1.2, 1.2)
	# Colunas com braseiros ao longo do tapete.
	for x: float in [-3.9, 3.9]:
		for z: float in [-7.4, -2.6, 2.2]:
			_column(Vector3(x, 0, z))
		_brazier(Vector3(x * 0.62, DAIS, -12.6), _furn)
	_light(Vector3(0, 4.2, -9.5), 0.55, 9.0)
	_light(Vector3(0, 3.8, -2.0), 0.6, 8.0)
	_light(Vector3(0, 3.8, 3.0), 0.5, 8.0)


func _throne(at: Vector3) -> void:
	var n := Craft.node(_furn, at)
	_box(n, _gold, Vector3(-0.85, 0, -0.55), Vector3(0.85, 0.16, 0.65), false, 0.06)
	for x: float in [-0.55, 0.55]:
		for z: float in [-0.3, 0.42]:
			Craft.lathe(n, _gold, [Vector2(0.1, 0.16), Vector2(0.06, 0.24), Vector2(0.09, 0.4), Vector2(0.07, 0.52)], Vector3(x, 0, z), 10)
	_box(n, _gold, Vector3(-0.66, 0.5, -0.4), Vector3(0.66, 0.62, 0.52), false, 0.05)
	_box(n, _red, Vector3(-0.5, 0.6, -0.3), Vector3(0.5, 0.69, 0.5), false, 0.04)
	# Encosto alto em arco.
	_box(n, _gold, Vector3(-0.66, 0.6, -0.56), Vector3(0.66, 2.0, -0.36), false, 0.05)
	_box(n, _red, Vector3(-0.46, 0.76, -0.37), Vector3(0.46, 1.9, -0.3), false, 0.05)
	Craft.tube(n, _gold, Craft.arc_points(Vector3(-0.66, 1.95, -0.45), Vector3(0, 2.85, -0.45), Vector3(0.66, 1.95, -0.45), 18), 0.11, 10)
	Craft.lathe(n, _red, [Vector2(0.0, 0.0), Vector2(0.34, 0.01)], Vector3(0, 2.0, -0.46), 16)
	for x: float in [-0.66, 0.66]:
		Craft.tube(n, _gold, [Vector3(x, 0.55, -0.45), Vector3(x, 2.05, -0.45)], 0.09, 10)
		Craft.ball(n, _gold, Vector3(x, 2.14, -0.45), 0.13)
		# braços com voluta na ponta
		Craft.tube(n, _gold, [Vector3(x, 0.6, 0.38), Vector3(x, 0.93, 0.38)], 0.06, 8)
		Craft.tube(n, _gold, [Vector3(x, 0.95, -0.42), Vector3(x, 0.98, 0.1), Vector3(x, 0.95, 0.42)], 0.075, 8)
		Craft.ball(n, _gold, Vector3(x, 0.96, 0.47), 0.11)
	Craft.ball(n, Craft.mat("glow", "#e8404a", 0.8), Vector3(0, 2.44, -0.33), 0.1)
	Craft.solid(n, Vector3(0, 0.8, -0.1), Vector3(1.6, 1.6, 1.2))


func _column(at: Vector3) -> void:
	Craft.lathe(_furn, _trim, [Vector2(0.55, 0), Vector2(0.52, 0.2), Vector2(0.38, 0.32), Vector2(0.32, 0.5), Vector2(0.27, 2.6),
			Vector2(0.34, 2.75), Vector2(0.48, 2.95), Vector2(0.5, 3.05), Vector2(0.0, 3.05)], at, 18)
	Craft.lathe(_furn, _gold, [Vector2(0.34, 0.52), Vector2(0.36, 0.58), Vector2(0.32, 0.64)], at, 18)
	_flame(at + Vector3(0, 3.05, 0), 0.75, _furn)
	Craft.solid(self, at + Vector3(0, 1.2, 0), Vector3(0.8, 2.4, 0.8))


func _flame(at: Vector3, scale_by: float, parent: Node3D = null) -> void:
	var host := parent if parent != null else self
	Craft.lathe(host, _iron, [Vector2(0.08, 0), Vector2(0.28, 0.14), Vector2(0.3, 0.22), Vector2(0.24, 0.2)], at, 12)
	Craft.lathe(host, Craft.mat("glow", "#ff7a2a", 1.2), [Vector2(0.18 * scale_by, 0.18), Vector2(0.2 * scale_by, 0.3), Vector2(0.09 * scale_by, 0.48),
			Vector2(0.0, 0.68 * scale_by + 0.1)], at, 10)
	Craft.lathe(host, Craft.mat("glow", "#ffd86a", 1.4), [Vector2(0.09 * scale_by, 0.22), Vector2(0.1 * scale_by, 0.3), Vector2(0.0, 0.5 * scale_by + 0.08)],
			at + Vector3(0.02, 0, 0.03), 8)


func _brazier(at: Vector3, parent: Node3D = null) -> void:
	var host := parent if parent != null else self
	for i in 3:
		var a := TAU * i / 3.0
		var d := Vector3(sin(a), 0, cos(a))
		Craft.tube(host, _iron, [at + d * 0.32, at + d * 0.08 + Vector3(0, 0.5, 0), at + d * 0.2 + Vector3(0, 0.86, 0)], 0.035, 6)
	_flame(at + Vector3(0, 0.82, 0), 1.0, host)
	Craft.solid(self, at + Vector3(0, 0.55, 0), Vector3(0.6, 1.1, 0.6))


## Vitral em arco: vidro colorido em faixas, com moldura de pedra.
func _window(parent: Node3D, at: Vector3, yaw: float, width: float, height: float) -> void:
	var n := Craft.node(parent, at, yaw)
	var colors := ["#3a6fc4", "#d9a02f", "#b9343f", "#2f8f6b", "#6a4fb0"]
	var panes := 5
	var w := width / panes
	for i in panes:
		var u := (i + 0.5) / float(panes) * 2.0 - 1.0
		var top := height * 0.5 + sqrt(maxf(0.0, 1.0 - u * u)) * width * 0.42
		var glass := Craft.mat("glass", colors[i])
		Craft.block(n, glass, Vector3(w - 0.03, top + height * 0.5, 0.04), Vector3(u * width * 0.5, (top - height * 0.5) * 0.5, 0.02), Vector3.ZERO, 0.01)
		Craft.tube(n, _iron, [Vector3(u * width * 0.5 + w * 0.5, -height * 0.5, 0.05), Vector3(u * width * 0.5 + w * 0.5, top - 0.06, 0.05)], 0.018, 5)
	var frame: Array = [Vector3(-width * 0.54, -height * 0.5, 0.06)]
	for i in 17:
		var u := i / 8.0 - 1.0
		frame.append(Vector3(u * width * 0.54, height * 0.5 + sqrt(maxf(0.0, 1.0 - u * u)) * width * 0.46, 0.06))
	frame.append(Vector3(width * 0.54, -height * 0.5, 0.06))
	Craft.tube(n, _trim, frame, 0.09, 8)
	_box(n, _trim, Vector3(-width * 0.62, -height * 0.5 - 0.14, 0), Vector3(width * 0.62, -height * 0.5, 0.18))
	Craft.tube(n, _iron, [Vector3(-width * 0.5, 0, 0.05), Vector3(width * 0.5, 0, 0.05)], 0.02, 5)


# --- Quartos ----------------------------------------------------------------------

func _bedrooms() -> void:
	# Quarto do rei (noroeste): cama de dossel, lareira, baú, guarda-roupa.
	_rug(Vector3(-8.8, 0, -10.4), Vector2(4.2, 4.6), "#7d1f2a")
	_bed(Vector3(-9.0, 0, -13.6), "#8e2430", 1.9, true)
	_fireplace(Vector3(-6.9, 0, KEEP_NORTH + 0.1), 0.0)
	_chest(Vector3(-9.0, 0, -11.2), 0.0)
	_wardrobe(Vector3(-11.55, 0, -8.0), PI * 0.5)
	_table(Vector3(-7.6, 0, -7.2))
	# Quarto da princesa (nordeste): cama rosa, penteadeira, baú, estante.
	_rug(Vector3(8.8, 0, -10.0), Vector2(4.0, 4.4), "#6b4f9a")
	_bed(Vector3(9.2, 0, -13.7), "#c4648a", 1.6, true)
	_vanity(Vector3(6.7, 0, -15.4))
	_chest(Vector3(9.2, 0, -11.4), 0.0)
	_bookshelf(Vector3(11.6, 0, -8.0), -PI * 0.5)
	# Quarto de hóspedes (sudoeste): duas camas e mesa.
	_rug(Vector3(-8.6, 0, 1.0), Vector2(3.6, 4.0), "#2f5d70")
	for z: float in [-2.9, 3.6]:
		_bed(Vector3(-10.2, 0, z), "#3f7486", 1.2, false, PI * 0.5)
	_table(Vector3(-7.6, 0, 0.4))
	_chest(Vector3(-11.3, 0, 0.4), PI * 0.5)
	# Dormitório da guarda (sudeste): três camas, suporte de armas.
	for x: float in [6.8, 8.9, 11.0]:
		_bed(Vector3(x, 0, -2.9), "#4a5a3c", 1.1, false)
	_weapon_rack(Vector3(9.0, 0, 5.5))
	_table(Vector3(8.2, 0, 2.0))
	for at: Vector3 in [Vector3(-8.8, 2.6, -10.5), Vector3(8.8, 2.6, -10.5), Vector3(-8.6, 2.6, 0.5), Vector3(8.6, 2.6, 0.5)]:
		_light(at, 0.8, 6.0)
	for at: Vector3 in [Vector3(-11.6, 0, -15.6), Vector3(11.6, 0, -15.6), Vector3(-11.6, 0, -4.2), Vector3(-11.6, 0, 5.6)]:
		_candle_stand(at)


func _rug(at: Vector3, size: Vector2, hex: String) -> void:
	_box(_furn, _gold, at + Vector3(-size.x * 0.5, 0.0, -size.y * 0.5), at + Vector3(size.x * 0.5, 0.062, size.y * 0.5), false, 0.0)
	_box(_furn, Craft.mat("cloth", hex), at + Vector3(-size.x * 0.5 + 0.14, 0.0, -size.y * 0.5 + 0.14), at + Vector3(size.x * 0.5 - 0.14, 0.07, size.y * 0.5 - 0.14), false, 0.0)


## Cabeceira em z negativo (ou x negativo com yaw = PI/2).
func _bed(at: Vector3, cover_hex: String, width: float, canopy: bool, yaw := 0.0) -> void:
	var n := Craft.node(_furn, at, yaw)
	var h := width * 0.5
	var cover := Craft.mat("cloth", cover_hex)
	_box(n, _wood, Vector3(-h, 0.2, -1.2), Vector3(h, 0.48, 1.2), false, 0.05)
	for x: float in [-h + 0.06, h - 0.06]:
		for z: float in [-1.16, 1.16]:
			Craft.lathe(n, _wood_dark, [Vector2(0.09, 0), Vector2(0.07, 0.2), Vector2(0.09, 0.5), Vector2(0.05, 0.62)], Vector3(x, 0, z), 10)
			Craft.ball(n, _gold, Vector3(x, 0.66, z), 0.065)
	_box(n, _linen, Vector3(-h + 0.07, 0.46, -1.13), Vector3(h - 0.07, 0.68, 1.13), false, 0.1)
	_box(n, cover, Vector3(-h + 0.02, 0.52, -0.35), Vector3(h - 0.02, 0.74, 1.18), false, 0.09)
	_box(n, _linen, Vector3(-h + 0.02, 0.72, -0.4), Vector3(h - 0.02, 0.77, -0.14), false, 0.02)
	for k in (2 if width > 1.4 else 1):
		var x := 0.0 if width <= 1.4 else (k - 0.5) * width * 0.46
		Craft.ball(n, _linen, Vector3(x, 0.76, -0.82), 0.3, Vector3(1.15, 0.42, 0.75))
	_box(n, _wood, Vector3(-h, 0.3, -1.3), Vector3(h, 1.15, -1.18), false, 0.05)
	Craft.tube(n, _wood_dark, Craft.arc_points(Vector3(-h, 1.12, -1.24), Vector3(0, 1.75, -1.24), Vector3(h, 1.12, -1.24), 14), 0.08, 8)
	if canopy:
		for x: float in [-h - 0.04, h + 0.04]:
			for z: float in [-1.26, 1.22]:
				Craft.tube(n, _wood_dark, [Vector3(x, 0, z), Vector3(x, 2.25, z)], 0.055, 8)
				Craft.ball(n, _gold, Vector3(x, 2.32, z), 0.08)
		for z: float in [-1.26, 1.22]:
			Craft.tube(n, _wood_dark, [Vector3(-h - 0.04, 2.22, z), Vector3(h + 0.04, 2.22, z)], 0.04, 6)
		# cortinas recolhidas nos pés da cabeceira
		for x: float in [-h - 0.02, h + 0.02]:
			var rows: Array = []
			for i in 6:
				var t := i / 5.0
				var wide := 0.5 - sin(t * PI) * 0.02 - absf(t - 0.62) * -0.0 - (0.3 if i == 3 else 0.0)
				rows.append([Vector3(x, 2.2 - t * 1.75, -1.24), Vector3(x * 1.03, 2.2 - t * 1.75, -1.24 + wide * 0.5), Vector3(x, 2.2 - t * 1.75, -1.24 + wide)])
			Craft.cloth(n, cover, rows)
			Craft.ball(n, _gold, Vector3(x, 1.16, -1.14), 0.07)
	Craft.solid(n, Vector3(0, 0.5, 0), Vector3(width, 1.0, 2.5))


func _chest(at: Vector3, yaw: float) -> void:
	var n := Craft.node(_furn, at, yaw)
	Props.chest(n, true)
	Craft.solid(n, Vector3(0, 0.4, 0), Vector3(1.1, 0.8, 0.7))


func _wardrobe(at: Vector3, yaw: float) -> void:
	var n := Craft.node(_furn, at, yaw)
	_box(n, _wood, Vector3(-0.85, 0.12, -0.32), Vector3(0.85, 2.1, 0.32), false, 0.05)
	_box(n, _wood_dark, Vector3(-0.95, 2.1, -0.38), Vector3(0.95, 2.24, 0.4))
	_box(n, _wood_dark, Vector3(-0.9, 0.0, -0.34), Vector3(0.9, 0.14, 0.36))
	for x: float in [-0.42, 0.42]:
		_box(n, _wood_dark, Vector3(x - 0.34, 0.35, 0.3), Vector3(x + 0.34, 1.9, 0.35))
		Craft.tube(n, _wood, Craft.arc_points(Vector3(x - 0.26, 1.55, 0.36), Vector3(x, 1.95, 0.36), Vector3(x + 0.26, 1.55, 0.36), 10), 0.03, 6)
		Craft.ball(n, _gold, Vector3(x - signf(x) * 0.24, 1.1, 0.39), 0.05)
	Craft.solid(n, Vector3(0, 1.1, 0), Vector3(1.7, 2.2, 0.7))


func _table(at: Vector3) -> void:
	Craft.lathe(_furn, _wood, [Vector2(0.0, 0.8), Vector2(0.66, 0.8), Vector2(0.68, 0.74), Vector2(0.0, 0.73)], at, 20)
	Craft.lathe(_furn, _wood_dark, [Vector2(0.36, 0.0), Vector2(0.12, 0.08), Vector2(0.09, 0.4), Vector2(0.15, 0.73)], at, 12)
	Craft.lathe(_furn, _gold, [Vector2(0.0, 0.8), Vector2(0.09, 0.82), Vector2(0.03, 0.86), Vector2(0.11, 0.98), Vector2(0.09, 0.99)], at + Vector3(0.18, 0, -0.1), 10)
	Craft.ball(_furn, Craft.mat("cloth", "#b9343f"), at + Vector3(-0.18, 0.85, 0.12), 0.07)
	Craft.ball(_furn, Craft.mat("cloth", "#d9a02f"), at + Vector3(-0.02, 0.85, 0.2), 0.065)
	for a: float in [0.6, 3.6]:
		var d := Vector3(sin(a), 0, cos(a)) * 1.02
		Craft.lathe(_furn, _wood, [Vector2(0.0, 0.46), Vector2(0.23, 0.46), Vector2(0.24, 0.4), Vector2(0.09, 0.38), Vector2(0.07, 0.06), Vector2(0.18, 0.0)], at + d, 14)
	Craft.solid(self, at + Vector3(0, 0.4, 0), Vector3(1.2, 0.8, 1.2))


func _fireplace(at: Vector3, yaw: float) -> void:
	var n := Craft.node(_furn, at, yaw)
	for x: float in [-0.75, 0.75]:
		_box(n, _trim, Vector3(x - 0.22, 0, 0), Vector3(x + 0.22, 1.25, 0.55), false, 0.07)
	_box(n, _trim, Vector3(-1.15, 1.25, 0), Vector3(1.15, 1.5, 0.7), false, 0.05)
	_box(n, _wall_dark, Vector3(-0.6, 1.5, 0), Vector3(0.6, 4.55, 0.35), false, 0.06)
	_box(n, _iron, Vector3(-0.55, 0, 0.02), Vector3(0.55, 1.2, 0.08), false, 0.0)
	Craft.tube(n, _trim, Craft.arc_points(Vector3(-0.55, 0.8, 0.52), Vector3(0, 1.45, 0.52), Vector3(0.55, 0.8, 0.52), 12), 0.09, 8)
	for i in 3:
		Craft.tube(n, _wood_dark, [Vector3(-0.35 + i * 0.1, 0.1 + i * 0.06, 0.2), Vector3(0.35 - i * 0.08, 0.14 + i * 0.05, 0.42)], 0.07, 8)
	for i in 3:
		var x := (i - 1) * 0.22
		Craft.lathe(n, Craft.mat("glow", "#ff7a2a" if i != 1 else "#ffc24a", 2.4), [Vector2(0.11, 0.2), Vector2(0.12, 0.34), Vector2(0.0, 0.72 if i == 1 else 0.56)], Vector3(x, 0, 0.3), 8)
	_light(at + Vector3(0, 0.6, 0.9), 1.4, 5.5, Color("#ff9a48"))
	Craft.solid(n, Vector3(0, 0.75, 0.3), Vector3(2.0, 1.5, 0.6))


func _vanity(at: Vector3) -> void:
	var n := Craft.node(_furn, at)
	_box(n, _wood, Vector3(-0.65, 0.68, -0.3), Vector3(0.65, 0.8, 0.3), false, 0.04)
	for x: float in [-0.56, 0.56]:
		Craft.tube(n, _wood_dark, [Vector3(x, 0, 0.22), Vector3(x * 0.9, 0.35, 0.16), Vector3(x, 0.68, 0.2)], 0.045, 8)
		Craft.tube(n, _wood_dark, [Vector3(x, 0, -0.22), Vector3(x, 0.68, -0.2)], 0.045, 8)
	Craft.ball(n, Craft.mat("glass", "#bfe4ee"), Vector3(0, 1.35, -0.24), 0.36, Vector3(0.82, 1.15, 0.08))
	Craft.tube(n, _gold, Craft.circle_points(Vector3.ZERO, 1.0, 0.0, TAU, 28).map(func(p: Vector3) -> Vector3: return Vector3(p.x * 0.32, 1.35 + p.z * 0.44, -0.23)), 0.035, 8)
	for i in 3:
		Craft.lathe(n, Craft.mat("glass", ["#d94f7a", "#6a4fb0", "#3a9a8c"][i]), [Vector2(0.06, 0.8), Vector2(0.07, 0.9), Vector2(0.02, 0.94), Vector2(0.03, 1.02)], Vector3(-0.3 + i * 0.3, 0, 0.05), 10)
	Craft.lathe(n, Craft.mat("cloth", "#c4648a"), [Vector2(0.0, 0.5), Vector2(0.26, 0.48), Vector2(0.25, 0.38), Vector2(0.06, 0.34), Vector2(0.05, 0.05), Vector2(0.16, 0.0)], Vector3(0, 0, 0.75), 16)
	Craft.solid(n, Vector3(0, 0.45, 0), Vector3(1.35, 0.9, 0.65))


func _bookshelf(at: Vector3, yaw: float) -> void:
	var n := Craft.node(_furn, at, yaw)
	_box(n, _wood_dark, Vector3(-1.0, 0, -0.28), Vector3(1.0, 1.9, -0.2))
	for x: float in [-1.0, 0.94]:
		_box(n, _wood, Vector3(x, 0, -0.28), Vector3(x + 0.06, 1.9, 0.2))
	var colors := ["#8e2430", "#2f5d70", "#4a5a3c", "#8a6a2a", "#6b4f9a"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for level in 4:
		var y := 0.08 + level * 0.46
		_box(n, _wood, Vector3(-1.0, y - 0.05, -0.26), Vector3(1.0, y, 0.22))
		var x := -0.9
		while x < 0.82:
			var w := rng.randf_range(0.07, 0.13)
			_box(n, Craft.mat("cloth", colors[rng.randi() % 5]), Vector3(x, y, -0.18), Vector3(x + w, y + rng.randf_range(0.24, 0.36), 0.12), false, 0.012)
			x += w + rng.randf_range(0.005, 0.06)
	_box(n, _wood, Vector3(-1.08, 1.9, -0.32), Vector3(1.08, 1.98, 0.26))
	Craft.solid(n, Vector3(0, 1.0, 0), Vector3(2.0, 2.0, 0.55))


func _weapon_rack(at: Vector3) -> void:
	var n := Craft.node(_furn, at)
	for x: float in [-1.1, 1.1]:
		Craft.tube(n, _wood_dark, [Vector3(x, 0, 0), Vector3(x, 1.3, 0)], 0.07, 8)
	for y: float in [0.45, 1.15]:
		Craft.tube(n, _wood, [Vector3(-1.15, y, 0), Vector3(1.15, y, 0)], 0.05, 8)
	for i in 3:
		var x := -0.75 + i * 0.42
		Craft.tube(n, _wood, [Vector3(x, 0.05, 0.16), Vector3(x, 1.95, -0.06)], 0.03, 6)
		Craft.lathe(n, _iron, [Vector2(0.05, 1.94), Vector2(0.09, 2.04), Vector2(0.0, 2.28)], Vector3(x, 0, -0.06), 8)
	Craft.ball(n, _red, Vector3(0.68, 0.68, 0.1), 0.42, Vector3(1.0, 1.15, 0.22))
	Craft.ball(n, _gold, Vector3(0.68, 0.68, 0.19), 0.13, Vector3(1.0, 1.0, 0.6))
	Craft.solid(n, Vector3(0, 0.6, 0), Vector3(2.3, 1.2, 0.5))


func _candle_stand(at: Vector3) -> void:
	Craft.lathe(_furn, _gold, [Vector2(0.2, 0), Vector2(0.05, 0.08), Vector2(0.035, 1.25), Vector2(0.16, 1.32), Vector2(0.14, 1.36)], at, 12)
	for o: Vector3 in [Vector3(0, 0, 0), Vector3(0.11, 0, 0.04), Vector3(-0.08, 0, -0.09)]:
		Craft.tube(_furn, _linen, [at + o + Vector3(0, 1.34, 0), at + o + Vector3(0, 1.55, 0)], 0.032, 6)
		Craft.ball(_furn, Craft.mat("glow", "#ffcf6a", 2.6), at + o + Vector3(0, 1.61, 0), 0.035, Vector3(1, 1.7, 1))


# --- Pátio -----------------------------------------------------------------------

func _courtyard() -> void:
	for x: float in [-4.7, 4.7]:
		_brazier(Vector3(x, 0, KEEP_SOUTH + 2.0))
		_light(Vector3(x, 1.8, KEEP_SOUTH + 2.4), 0.7, 6.0)
	for side: float in [-1.0, 1.0]:
		for z: float in [10.2, 13.0]:
			var at := Vector3(side * 7.4, 0, z)
			Craft.lathe(self, _trim, [Vector2(0.42, 0), Vector2(0.6, 0.45), Vector2(0.66, 0.55), Vector2(0.55, 0.55)], at, 18)
			var leaf := Craft.mat("cloth", "#3f7a3a")
			for i in 3:
				Craft.ball(self, leaf, at + Vector3(0, 0.82 + i * 0.42, 0), 0.5 - i * 0.12, Vector3(1, 0.85, 1))
			for i in 6:
				var a := TAU * i / 6.0
				Craft.ball(self, Craft.mat("cloth", "#d9344a"), at + Vector3(sin(a) * 0.45, 0.66, cos(a) * 0.45), 0.08)
			Craft.solid(self, at + Vector3(0, 0.6, 0), Vector3(1.1, 1.2, 1.1))
	# Bonecos de treino e barris.
	for x: float in [-13.0, -10.6]:
		var at := Vector3(x, 0, 11.0)
		Craft.tube(self, _wood_dark, [at, at + Vector3(0, 1.55, 0)], 0.09, 8)
		Craft.tube(self, _wood, [at + Vector3(-0.5, 1.15, 0), at + Vector3(0.5, 1.15, 0)], 0.055, 8)
		var straw := Craft.mat("cloth", "#c9a85a")
		Craft.lathe(self, straw, [Vector2(0.0, 0.6), Vector2(0.24, 0.7), Vector2(0.3, 1.1), Vector2(0.12, 1.34)], at, 12)
		Craft.ball(self, straw, at + Vector3(0, 1.62, 0), 0.2)
		Craft.solid(self, at + Vector3(0, 0.8, 0), Vector3(0.6, 1.6, 0.6))
	for at: Vector3 in [Vector3(14.8, 0, 8.6), Vector3(15.6, 0, 9.6), Vector3(14.7, 0, 10.4), Vector3(-15.4, 0, -10.0), Vector3(15.4, 0, -9.0)]:
		Craft.barrel(self, at)
		Craft.solid(self, at + Vector3(0, 0.46, 0), Vector3(0.75, 0.92, 0.75))
	Craft.sack(self, Vector3(13.6, 0, 9.4))
	Craft.sack(self, Vector3(13.9, 0, 10.6))


# --- Casca (some quando você entra) ----------------------------------------------

func _keep_shell() -> void:
	var k := KEEP_HALF
	var s := _shell
	var z0 := KEEP_SOUTH
	var y := CUT + 0.1
	var glass := ["#2f6fd0", "#5bb6e8", "#e8b23c", "#5bb6e8", "#2f6fd0"]
	# Paredes da frente até as ameias; atrás a parede fixa já sobe até KEEP_HIGH.
	_box(s, _wall, Vector3(-k - 0.6, y, z0), Vector3(-1.7, WING, z0 + 0.6), false, 0.05)
	_box(s, _wall, Vector3(1.7, y, z0), Vector3(k + 0.6, WING, z0 + 0.6), false, 0.05)
	_box(s, _wall, Vector3(-1.7, 3.3, z0), Vector3(1.7, WING, z0 + 0.6), false, 0.05)
	_box(s, _wall, Vector3(k, y, KEEP_NORTH), Vector3(k + 0.6, WING, z0), false, 0.05)
	_box(s, _wall, Vector3(-k - 0.6, KEEP_HIGH + 0.2, KEEP_NORTH - 0.6), Vector3(k + 0.6, WING, KEEP_NORTH), false, 0.05)
	_box(s, _wall, Vector3(-k - 0.6, KEEP_HIGH + 0.2, KEEP_NORTH), Vector3(-k, WING, z0 + 0.6), false, 0.05)
	for edge: Array in [[Vector3(-k, 0, z0 + 0.3), Vector3(k, 0, z0 + 0.3)], [Vector3(k + 0.3, 0, KEEP_NORTH), Vector3(k + 0.3, 0, z0)],
			[Vector3(-k, 0, KEEP_NORTH - 0.3), Vector3(k, 0, KEEP_NORTH - 0.3)], [Vector3(-k - 0.3, 0, KEEP_NORTH), Vector3(-k - 0.3, 0, z0)]]:
		_parapet(edge[0], edge[1])
	_box(s, _wall_dark, Vector3(-k + 0.05, WING - 0.35, KEEP_NORTH + 0.05), Vector3(k - 0.05, WING - 0.2, z0 - 0.05), false, 0.0)      # terraço
	# Alas: um telhado de cada lado da nave.
	for side: float in [-1.0, 1.0]:
		var x0 := minf(side * 6.4, side * 11.2)
		var x1 := maxf(side * 6.4, side * 11.2)
		Kit.hipped(s, Vector3(x0, WING + 0.1, KEEP_NORTH + 0.8), Vector2(x1, z0 - 0.8), 3.6, Kit.ROYAL)
		for z: float in [-11.0, -5.0, 1.0]:      # trapeiras
			var at := Vector3(side * 10.6, WING + 0.9, z)
			_box(s, _wall, at + Vector3(-0.75, -0.7, -0.6), at + Vector3(0.75, 0.8, 0.6), false, 0.04)
			Kit.gabled(s, at + Vector3(0, 0.95, 0), Vector2(0.62, 0.95), 0.8, Kit.ROYAL, true)
			Kit.window(s, at + Vector3(side * 0.76, 0.05, 0), side * PI * 0.5, 0.6, 1.1)
	_nave(glass)
	# Fachada: contrafortes, vitrais altos e estandartes compridos.
	for x: float in [-6.3, 6.3]:
		_pier(Vector3(x, 0, z0 + 0.6), 0.0, false)      # aqui sobe a agulha da nave
		_banner(s, Vector3(x, 5.9, z0 + 1.52), 0.0, 1.0, 3.6)
	for x: float in [-8.7, -4.5, 4.5, 8.7]:
		Kit.window(s, Vector3(x, 3.5, z0 + 0.62), 0.0, 1.35, 3.0, glass)
	for z: float in [-14.4, -10.2, -5.0, 0.2]:
		_pier(Vector3(k + 0.6, 0, z), PI * 0.5)
	for z: float in [-12.3, -7.6, -2.4, 2.6]:
		Kit.window(s, Vector3(k + 0.62, 3.5, z), PI * 0.5, 1.35, 3.0, glass)
	_portal()
	# Torres do palácio: as da frente mais baixas, as do fundo mais altas, a mestra acima de todas.
	for spot: Array in [[Vector3(-k - 0.3, 0, z0 + 0.3), 1.8, 11.5, 6.4], [Vector3(k + 0.3, 0, z0 + 0.3), 1.8, 10.8, 6.2],
			[Vector3(-k - 0.3, 0, KEEP_NORTH - 0.3), 2.2, 16.5, 8.4], [Vector3(k + 0.3, 0, KEEP_NORTH - 0.3), 2.2, 13.6, 7.6]]:
		Kit.tower(s, spot[0], spot[1], spot[2], {"roof": spot[3], "flag": true, "windows": 4, "turn": 0.0})
	for x: float in [-k - 0.3, k + 0.3]:
		var at := Vector3(x, 0, z0 + 0.3)
		Craft.lathe(self, _wall, [Vector2(1.1, 0.0), Vector2(0.95, CUT)], at, 18)
		Craft.solid(self, at + Vector3(signf(x) * 0.85, 1.5, 0.6), Vector3(2.2, 5.0, 2.2))
	_great_tower(Vector3(0, 0, -9.4))


## Ameias sobre a parede do palácio.
func _parapet(a: Vector3, b: Vector3) -> void:
	var along := (b - a).normalized()
	var side := Vector3(absf(along.z), 0, absf(along.x))
	_box(_shell, _trim, a - side * 0.5 + Vector3(0, WING, 0), b + side * 0.5 + Vector3(0, WING + 0.2, 0))
	var count := int(a.distance_to(b) / 1.25)
	for i in count:
		var at := a.lerp(b, (i + 0.5) / count) + Vector3(0, WING + 0.5, 0)
		Craft.block(_shell, _wall, Vector3(0.66, 0.6, 0.42) if along.x != 0.0 else Vector3(0.42, 0.6, 0.66), at, Vector3.ZERO, 0.05)
		Craft.block(_shell, _trim, Vector3(0.78, 0.12, 0.54) if along.x != 0.0 else Vector3(0.54, 0.12, 0.78), at + Vector3(0, 0.35, 0), Vector3.ZERO, 0.04)


## Contraforte em degraus com pináculo.
func _pier(at: Vector3, yaw: float, tip := true) -> void:
	var n := Craft.node(_shell, at, yaw)
	Craft.block(n, _wall, Vector3(1.0, 3.6, 1.1), Vector3(0, 1.8, 0.3), Vector3.ZERO, 0.04)
	Craft.block(n, _trim, Vector3(1.14, 0.18, 1.24), Vector3(0, 3.62, 0.3), Vector3.ZERO, 0.05)
	Craft.block(n, _wall, Vector3(0.84, WING - 3.0, 0.8), Vector3(0, 3.6 + (WING - 3.0) * 0.5, 0.2), Vector3.ZERO, 0.04)
	Craft.block(n, _trim, Vector3(1.0, 0.18, 0.98), Vector3(0, WING + 0.65, 0.2), Vector3.ZERO, 0.05)
	if tip:
		Kit.hat_roof(n, Vector3(0, WING + 0.78, 0.2), 0.52, 1.9, Kit.ROYAL)


## Nave central: empena alta com rosácea, telhado íngreme e agulhas nos cantos.
func _nave(glass: Array) -> void:
	var s := _shell
	var eave := 10.2
	var peak := 5.4
	for x: float in [-6.0, 6.0]:
		_box(s, _wall, Vector3(x - 0.3, WING - 0.2, KEEP_NORTH - 0.3), Vector3(x + 0.3, eave, KEEP_SOUTH + 0.4), false, 0.04)
		for z: float in [-13.0, -9.4, -5.8, -2.2, 1.4]:
			Kit.window(s, Vector3(x + signf(x) * 0.32, 9.0, z), signf(x) * PI * 0.5, 0.8, 1.5, glass.slice(1, 4))
	for z: float in [KEEP_NORTH - 0.25, KEEP_SOUTH + 0.42]:
		Kit.panel(s, _wall, PackedVector2Array([Vector2(-6.3, WING - 0.1), Vector2(6.3, WING - 0.1), Vector2(6.3, eave), Vector2(0, eave + peak), Vector2(-6.3, eave)]), 0.7, Vector3(0, 0, z))
	Kit.gabled(s, Vector3(0, eave, (KEEP_NORTH + KEEP_SOUTH) * 0.5 + 0.1), Vector2(6.3, 11.6), peak, Kit.ROYAL)
	var face := KEEP_SOUTH + 0.8
	_box(s, _trim, Vector3(-6.4, WING + 0.0, face - 0.1), Vector3(6.4, WING + 0.24, face + 0.16))
	# Rosácea.
	var c := Vector3(0, 10.5, face)
	for i in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		var petal := PackedVector2Array([Vector2(cos(a), sin(a)) * 0.62, Vector2(cos(a), sin(a)) * 1.75, Vector2(cos((a + b) * 0.5), sin((a + b) * 0.5)) * 1.82, Vector2(cos(b), sin(b)) * 1.75, Vector2(cos(b), sin(b)) * 0.62])
		Kit.panel(s, Kit._pane(["#2f6fd0", "#e8b23c", "#c23a48"][i % 3], 0.45), petal, 0.06, c)
		Craft.tube(s, _trim, [c + Vector3(cos(a) * 0.6, sin(a) * 0.6, 0.06), c + Vector3(cos(a) * 1.8, sin(a) * 1.8, 0.06)], 0.055, 5)
	for ring: Array in [[1.9, 0.18], [0.62, 0.09]]:
		Craft.tube(s, _trim if ring[1] > 0.1 else _gold, Craft.circle_points(Vector3.ZERO, ring[0], 0.0, TAU, 32).map(func(p: Vector3) -> Vector3: return c + Vector3(p.x, p.z, 0.08)), ring[1], 7)
	Craft.ball(s, Craft.mat("glow", "#bff2ff", 0.9), c + Vector3(0, 0, 0.04), 0.5, Vector3(1, 1, 0.3))
	_crest(s, Vector3(0, 13.6, face), 0.7)
	for x: float in [-6.2, 6.2]:
		_box(s, _wall, Vector3(x - 0.55, WING, face - 0.75), Vector3(x + 0.55, eave + 1.1, face + 0.35), false, 0.04)
		_box(s, _trim, Vector3(x - 0.66, eave + 1.05, face - 0.86), Vector3(x + 0.66, eave + 1.25, face + 0.46))
		Kit.hat_roof(s, Vector3(x, eave + 1.32, face - 0.2), 0.72, 3.0, Kit.ROYAL)


## Pórtico: pilares, frontão e o brasão sobre a porta do salão.
func _portal() -> void:
	var s := _shell
	var z := KEEP_SOUTH + 0.6
	for x: float in [-2.3, 2.3]:
		_box(s, _trim, Vector3(x - 0.5, 0, z), Vector3(x + 0.5, 0.4, z + 0.86), false, 0.06)
		_box(s, _wall, Vector3(x - 0.4, 0.4, z), Vector3(x + 0.4, 4.6, z + 0.72), false, 0.04)
		_box(s, _trim, Vector3(x - 0.55, 4.6, z), Vector3(x + 0.55, 4.82, z + 0.9), false, 0.05)
		Kit.hat_roof(s, Vector3(x, 4.86, z + 0.4), 0.5, 1.9, Kit.ROYAL)
	for ring in 3:
		var w := 1.78 - ring * 0.0 + ring * 0.13
		Craft.tube(s, _gold if ring == 1 else _trim, Craft.arc_points(Vector3(-w, 2.35, z + 0.12 + ring * 0.13), Vector3(0, 4.1 + ring * 0.3, z + 0.12 + ring * 0.13), Vector3(w, 2.35, z + 0.12 + ring * 0.13), 18), 0.13, 8)
		for x: float in [-w, w]:
			Craft.tube(s, _trim, [Vector3(x, 0.0, z + 0.12 + ring * 0.13), Vector3(x, 2.4, z + 0.12 + ring * 0.13)], 0.11, 7)
	Kit.panel(s, _wall, PackedVector2Array([Vector2(-1.95, 4.3), Vector2(1.95, 4.3), Vector2(0, 6.7)]), 0.5, Vector3(0, 0, z + 0.3))
	for x: float in [-1.0, 1.0]:
		Craft.tube(s, _trim, [Vector3(x * 2.15, 4.3, z + 0.55), Vector3(0, 6.95, z + 0.55)], 0.14, 7)
	_crest(s, Vector3(0, 5.15, z + 0.56), 0.46)
	Kit.finial(s, Vector3(0, 6.95, z + 0.5), 0.8)


## Torre mestra: fuste nervurado, galeria com quatro torrinhas e, na ponta, o cristal que guarda o reino.
func _great_tower(at: Vector3) -> void:
	var s := _shell
	var r := 3.3
	var h := 21.0
	Kit.tower(s, at, r, h, {"from": 9.0, "roof": 0.0, "windows": 0})
	for i in 8:
		var a := TAU * i / 8.0 + PI / 8.0
		var d := Vector3(sin(a), 0, cos(a))
		Craft.block(s, _wall, Vector3(0.62, 8.6, 0.5), at + d * (r + 0.02) + Vector3(0, 15.6, 0), Vector3(0, rad_to_deg(a), 0), 0.05)
		Craft.block(s, _trim, Vector3(0.74, 0.2, 0.64), at + d * (r + 0.02) + Vector3(0, 19.9, 0), Vector3(0, rad_to_deg(a), 0), 0.05)
	for i in 4:
		var a := PI * 0.5 * i
		var d := Vector3(sin(a), 0, cos(a))
		Kit.window(s, at + d * (r + 0.0) + Vector3(0, 18.2, 0), a, 1.3, 3.0, ["#2f6fd0", "#5bb6e8", "#2f6fd0"])
		var b := a + PI * 0.25
		var e := Vector3(sin(b), 0, cos(b)) * (r + 0.35)
		Craft.lathe(s, _trim, [Vector2(0.1, 17.6), Vector2(0.95, 19.2)], at + e, 14)
		Kit.tower(s, at + e, 0.95, 23.0, {"from": 19.2, "roof": 4.4, "windows": 0})
	Craft.lathe(s, _trim, [Vector2(r * 1.24, h + 0.2), Vector2(r * 1.24, h + 0.36), Vector2(r * 0.8, h + 0.36)], at, 28)
	Kit.turned(s, Kit.surface("pedra", Kit.IVORY, true), [Vector2(r * 0.78, h + 0.3), Vector2(r * 0.78, h + 2.6)], at, 28, 4, Kit.STONE_M)
	for i in 8:
		var a := TAU * i / 8.0
		Kit.window(s, at + Vector3(sin(a), 0, cos(a)) * r * 0.79 + Vector3(0, h + 1.5, 0), a, 0.6, 1.4)
	Kit.hat_roof(s, at + Vector3(0, h + 2.7, 0), r * 1.12, 9.0, Kit.ROYAL, false, false)
	# Dois chifres dourados abraçam o cristal, abertos de frente para a câmera.
	var top := at + Vector3(0, h + 11.3, 0)
	var n := Craft.node(s, top, PI * 0.25)
	Craft.lathe(n, _gold, [Vector2(0.5, -1.2), Vector2(0.3, -0.5), Vector2(0.55, -0.1), Vector2(0.55, 0.05), Vector2(0.0, 0.2)], Vector3.ZERO, 14)
	for side: float in [-1.0, 1.0]:
		var pts := Craft.arc_points(Vector3(side * 0.2, -0.1, 0), Vector3(side * 2.7, 1.0, 0), Vector3(side * 0.85, 4.4, 0), 14)
		var radii: Array = []
		for i in pts.size():
			radii.append(lerpf(0.26, 0.03, pow(i / 14.0, 1.4)))
		Craft.tube(n, _gold, pts, radii, 8)
	Kit.gem(s, top + Vector3(0, 2.1, 0), 0.8, 1.9, 1.5, 18.0)


# --- Rei e guarda ---------------------------------------------------------------

func _people() -> void:
	var king := King.new()
	king.name = "Rei"
	king.position = Vector3(0, DAIS, -14.4)
	add_child(king)
	await WorldBuild.breathe()
	_seated_king = king
	_king_marks.append(_royal_mark(king, 3.05))
	var court := preload("res://scripts/world/route_villager.gd").new()
	court.name = "KingCourtWalk"
	court.display_name = "Rei Aldemar / King Aldemar"
	court.model_path = "res://assets/world/incoming_tripo/king.glb"
	court.stops.append_array([to_global(Vector3(0, 0, 9)), to_global(Vector3(5, 0, 10)), to_global(Vector3(-4, 0, 11))])
	add_child(court)
	await WorldBuild.breathe()
	_walking_king = court
	court.add_to_group("journal_contacts")
	court.set_meta("contact", "king")
	_king_marks.append(_royal_mark(court, 2.75))
	var posts := [Vector3(-2.3, 0, -10.2), Vector3(2.3, 0, -10.2), Vector3(-3.3, 0, KEEP_SOUTH + 2.0),
			Vector3(3.3, 0, KEEP_SOUTH + 2.0), Vector3(-3.1, 0, WALL_SOUTH + 2.8), Vector3(3.1, 0, WALL_SOUTH + 2.8)]
	for i in posts.size():
		var guard: Node3D = VillageGuard.new()
		guard.name = "GuardaReal%d" % i
		guard.set("title", "Guarda Real")
		guard.set("knight", true)
		guard.set("role", "royal")
		guard.set("model_id", ["royal_guard", "royal_halberd", "royal_crossbow"][i % 3])
		guard.set("position", posts[i])
		guard.set("rest_dir", Vector3(0, 0, 1))
		guard.set("appearance", {"skin": ["clara", "morena", "oliva", "bronzeada"][i % 4], "hair_color": "castanho", "height": 1.07, "muscle": 0.7})
		add_child(guard)
		await WorldBuild.breathe()
		guard.rotation.y = PI


## Sinal da missão do rei: "!" para aceitar, "?" em andamento, "!" verde para entregar.
func _royal_mark(king: Node3D, height: float) -> Label3D:
	var mark := Label3D.new()
	mark.font_size = 96
	mark.outline_size = 24
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.position.y = height
	mark.visible = false
	king.add_child(mark)
	return mark


func _refresh_marks(director: Node) -> void:
	var quests: Node = director.get("quests")
	if quests == null or not bool(director.call("is_running")):
		return
	var state := str(quests.call("side_quest_marker_state", "king_dragon", director))
	var open := state != "done" and (state != "new" or str(quests.call("level_problem", "king_dragon", director)).is_empty())
	for mark: Label3D in _king_marks:
		mark.visible = open and not mark.get_parent().has_meta("talking_to")
		mark.text = "?" if state == "active" else "!"
		mark.modulate = Color("#7cf29c") if state == "ready" else (Color("#c8d6e8") if state == "active" else Color("#ffd24a"))


## O rei sentado: o herói 3D com coroa, manto e barba, pernas dobradas no trono.
class King extends Node3D:
	const LIMBS := {"upperleg": 0.105, "lowerleg": 0.12}   # raio da coxa e da canela (medido no modelo)
	const HEM := 0.86      # abaixo do cinto, na malha de pé
	const SEAT := 0.69     # altura do assento sobre o estrado
	const LINES := [
		"Bem-vindo ao meu salão, viajante. / Welcome to my hall, traveler.",
		"Os rasgos não passam destas muralhas enquanto eu viver. / The rifts will not pass these walls while I live.",
		"O Capitão Tarlon precisa de braços fortes. Procure-o na vila. / Captain Tarlon needs strong arms. Find him in the village.",
		"Há um dragão dormindo em cima do meu tesouro. Só trato disso com quem chegou ao nível 10. / A dragon sleeps on my treasure. I only discuss it with those who reached level 10.",
	]
	var display_name := "Rei Aldemar / King Aldemar"
	var _visual: Node3D
	var _wait := 0.0
	var _line := 0

	func interaction_radius() -> float:
		return 3.2

	func distance_to(point: Vector3) -> float:
		return global_position.distance_to(point)

	func interaction_info(_player: Node) -> Dictionary:
		return {"kind": "resident", "hold": 0.3, "priority": 2, "ok": true, "text": "Falar com o Rei Aldemar / Talk to King Aldemar"} if is_visible_in_tree() else {}

	func _ready() -> void:
		add_to_group("interactable")
		add_to_group("journal_contacts")
		set_meta("contact", "king")
		_visual = preload("res://scripts/world/tripo_npc_visual.gd").new()   # o mesmo rei que passeia de dia
		_visual.set("model_id", "king")
		add_child(_visual)
		_visual.rotation.y = PI   # o visual olha para -Z: o trono olha para o salão (+Z)
		var sk: Skeleton3D = _visual.find_children("*", "Skeleton3D", true, false)[0]
		_settle_tunic(sk)
		var pose := Seated.new()
		sk.add_child(pose)
		# Apoia o quadril no assento, medindo a articulação da coxa no próprio corpo.
		var joint: Vector3 = sk.global_transform * sk.get_bone_global_rest(sk.find_bone("upperleg.l")).origin
		_visual.position = Vector3(0, SEAT - (joint.y - _visual.global_position.y - 0.11), -0.12)
		var velvet := Craft.mat("cloth", "#8d222c")
		var fur := Craft.mat("cloth", "#e4dccb")
		var rows: Array = []
		var profile := [Vector2(0.92, 0.04), Vector2(1.03, 0.16), Vector2(1.03, 0.36), Vector2(0.94, 0.5), Vector2(0.64, 0.59), Vector2(0.28, 0.66), Vector2(0.07, 0.74)]
		for point: Vector2 in profile:
			var row: Array = []
			var wide := 0.33 + 0.14 * clampf((0.86 - point.x) / 0.8, 0.0, 1.0)
			for k in 9:
				var u := k / 4.0 - 1.0
				row.append(Vector3(u * wide, point.x - u * u * 0.035, point.y - u * u * 0.05 + sin(u * 11.0) * 0.018))
			rows.append(row)
		Craft.cloth(self, velvet, rows)
		Craft.tube(self, fur, rows[rows.size() - 1], 0.045, 8)
		for u: int in [0, 8]:
			var edge: Array = []
			for row: Array in rows:
				edge.append(row[u])
			Craft.tube(self, Craft.mat("iron", "#e2b446"), edge, 0.018, 6)
		var tag := Label3D.new()
		tag.text = "Rei Aldemar"
		tag.font_size = 30
		tag.outline_size = 8
		tag.pixel_size = 0.006
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.modulate = NpcUniform.GOLD
		tag.position = Vector3(0, 2.6, 0)
		add_child(tag)

	## De pé a túnica e o manto caem soltos em volta das pernas; sentado eles
	## seguiam as pernas e viravam pontas no colo. Numa cópia da malha, tira o que está
	## longe do membro que o puxa; a manta cobre o resto (o arquivo do Tripo não muda).
	func _settle_tunic(sk: Skeleton3D) -> void:
		for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
			if mi.skin == null or not mi.mesh is ArrayMesh:
				continue
			var limbs := {}
			var hips := -1
			for b in mi.skin.get_bind_count():
				var bone := str(mi.skin.get_bind_name(b))
				if bone.is_empty():
					bone = sk.get_bone_name(mi.skin.get_bind_bone(b))
				if bone == "hips":
					hips = b
				if LIMBS.has(bone.get_slice(".", 0)):
					limbs[b] = [mi.skin.get_bind_pose(b), LIMBS[bone.get_slice(".", 0)]]
			var settled := ArrayMesh.new()
			for i in mi.mesh.get_surface_count():
				var data: Array = mi.mesh.surface_get_arrays(i)
				var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
				var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
				var per := bones.size() / maxi(points.size(), 1)
				var loose := PackedByteArray()
				loose.resize(points.size())
				for v in points.size():
					if points[v].y < HEM and points[v].z > 0.0 and absf(points[v].x) < 0.3 and _pulls(bones, weights, v, per, hips):
						loose[v] = 1     # barra da túnica entre as coxas
					for k in per:
						var limb: Array = limbs.get(bones[v * per + k], [])
						if limb.is_empty() or weights[v * per + k] < 0.3:
							continue
						var at: Vector3 = (limb[0] as Transform3D) * points[v]
						if Vector2(at.x, at.z).length() > float(limb[1]):
							loose[v] = 1
				var kept := PackedInt32Array()
				var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
				for t in range(0, index.size(), 3):
					if loose[index[t]] + loose[index[t + 1]] + loose[index[t + 2]] == 0:
						kept.append_array([index[t], index[t + 1], index[t + 2]])
				data[Mesh.ARRAY_INDEX] = kept
				settled.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
				settled.surface_set_material(i, mi.mesh.surface_get_material(i))
			mi.mesh = settled

	func _pulls(bones: PackedInt32Array, weights: PackedFloat32Array, v: int, per: int, bone: int) -> bool:
		for k in per:
			if bones[v * per + k] == bone and weights[v * per + k] > 0.3:
				return true
		return false

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait > 0.0 or not visible or has_meta("talking_to"):
			return
		var scene := get_tree().current_scene
		var players: Node = scene.get_node_or_null("Players") if scene != null else null
		if players == null:
			return
		for player: Node3D in players.get_children():
			if player.is_multiplayer_authority() and player.global_position.distance_to(global_position) < 5.5:
				Fx.floating_text(scene, global_position + Vector3(0, 2.9, 0.4), str(LINES[_line % LINES.size()]).get_slice(" / ", 0), Color("#f4e7c6"), 26)
				_line += 1
				_wait = 12.0
				return
		_wait = 0.3


class Seated extends SkeletonModifier3D:
	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		for s: String in ["l", "r"]:
			_turn(skeleton, "upperleg." + s, -84.0)
			_turn(skeleton, "lowerleg." + s, 82.0)
			_turn(skeleton, "upperarm." + s, 0.0)
			_turn(skeleton, "lowerarm." + s, -30.0)

	func _turn(skeleton: Skeleton3D, bone_name: String, degrees: float) -> void:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			return
		var at := skeleton.get_bone_global_pose(bone)
		var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
		var turn := Basis(Vector3.RIGHT, deg_to_rad(degrees))
		skeleton.set_bone_pose_rotation(bone, (parent.basis.inverse() * turn * at.basis).get_rotation_quaternion())
