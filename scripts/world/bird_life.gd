extends Node3D
## Pássaros de ambiente, só na tela de cada um (nada de rede): gaivotas na costa, pombos na
## vila e nas ruínas, gralhas-azuis na mata. Cada colônia vive num lugar e segue o relógio do jogo:
##   amanhecer  acorda, dá uma volta em bando e desce para comer
##   manhã      cisca no chão
##   meio-dia   descansa e arruma as penas no alto
##   tarde      volta a comer
##   entardecer revoada e volta ao poleiro
##   noite      dorme encolhido
## Quem chega perto espanta o bando, um puxando o outro. Árvore cortada também.
## Malhas em tools/blender/birds.py; poleiros medidos por tools/bird_perches.gd. A pose é do
## shader (bird.gdshaderinc): aqui só se escreve posição e quatro números por pássaro.

const DIR := "res://assets/world/birds/"
const SHADER := preload("res://shaders/bird.gdshader")
const INK := preload("res://shaders/bird_ink.gdshader")
const GLIDE := 0.10
const WAKE := 58.0            # distância do que a câmera olha até a colônia acordar
const ROOM := 40              # pássaros desenhados ao mesmo tempo, por espécie e pose
const SKY_ROOM := 9
const LOOK_EVERY := 0.2

## speed: voo em m/s; beat: batidas por segundo; swing: abertura da batida; glide: quanto plana.
const KINDS := {
	"gull": {"speed": 8.0, "beat": 2.6, "swing": 0.62, "glide": 0.75, "walk": 0.55, "step": 9.0, "hop": false, "size": 1.0, "ink": 0.014,
		"plan": {"dawn": [2, 2, 6], "morning": [5, 2, 4], "noon": [2, 5, 3], "afternoon": [5, 2, 4], "dusk": [0, 5, 3], "night": [0, 1, 0]}},
	"pigeon": {"speed": 8.5, "beat": 5.4, "swing": 0.85, "glide": 0.22, "walk": 0.62, "step": 13.0, "hop": false, "size": 1.05, "ink": 0.011,
		"plan": {"dawn": [4, 4, 1], "morning": [8, 2, 0], "noon": [3, 7, 0], "afternoon": [8, 2, 0], "dusk": [0, 1, 0], "night": [0, 1, 0]}},
	"jay": {"speed": 7.0, "beat": 4.4, "swing": 0.80, "glide": 0.40, "walk": 1.10, "step": 11.0, "hop": true, "size": 1.05, "ink": 0.011,
		"plan": {"dawn": [3, 6, 0], "morning": [6, 5, 0], "noon": [2, 8, 0], "afternoon": [6, 5, 0], "dusk": [0, 1, 0], "night": [0, 1, 0]}},
}
## Colônias de lugar fixo: espécie, quantos, onde comem ([x, z, raio]), altura da revoada.
const COLONIES := [
	["pigeon", "village", 14, [[-197.0, 4.5, 7.2], [-179.0, 4.0, 5.0], [-196.0, 14.0, 4.0]], 13.0],
	["pigeon", "castle", 8, [[-196.0, -43.0, 5.0], [-188.0, -44.0, 5.0]], 27.0],
	["pigeon", "abbey", 7, [[-190.0, 120.0, 6.5], [-196.0, 125.0, 5.0]], 12.0],
	["pigeon", "mill", 7, [[-186.0, 208.0, 7.0], [-176.0, 208.0, 5.0]], 13.0],
	["gull", "harbor", 9, [[18.0, 309.0, 7.0], [-14.0, 312.0, 6.0], [54.0, 316.0, 6.0]], 10.0],
	["gull", "wreck", 6, [[-160.0, 313.0, 7.0], [-146.0, 314.0, 6.0]], 9.5],
	["gull", "camp", 6, [[-112.0, 313.0, 6.0], [-94.0, 314.0, 6.0]], 9.0],
	["gull", "headland", 6, [[92.0, 319.0, 6.0], [118.0, 321.0, 6.0]], 11.0],
	["gull", "island", 7, [[70.0, 398.0, 6.0], [80.0, 402.0, 6.0]], 10.0],
	["gull", "", 5, [[-60.0, 315.0, 7.0], [-28.0, 314.0, 6.0]], 9.0],
]
const TREES := ["oak_a", "oak_b", "oak_c", "birch", "blossom", "autumn", "pine_a", "pine_b", "pine_c", "dead"]
const JAY_COLONIES := 26
const JAY_GAP := 42.0

enum { PERCH, GROUND, FLY, SOAR }
enum { LOOK, WALK, PECK, PREEN }


class Bird:
	var kind := ""
	var colony: Colony
	var state := PERCH
	var pos := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var bank := 0.0
	var size := 1.0
	var perch := -1
	var wait := 0.0           # até a próxima decisão
	var alarm := -1.0         # susto a caminho (cada um levanta num instante diferente)
	var asleep := 0.0
	# no chão ou no poleiro
	var act := LOOK
	var act_left := 0.0
	var goal := Vector3.ZERO
	var step := 0.0
	var head := 0.0
	var head_goal := 0.0
	var peck := 0.0
	# no ar
	var path := PackedVector3Array()
	var along := 0.0
	var length := 1.0
	var heading := Vector3.FORWARD
	var next_state := PERCH
	var beat := 0.0
	var power := 1.0
	var angle := 0.0
	var turn := 1.0
	var ring := 8.0
	var soar_left := 0.0
	var home_after := false   # acabada a volta, vai para o poleiro


class Colony:
	var kind := ""
	var place := ""
	var center := Vector3.ZERO
	var reach := 0.0
	var perches: Array[Vector3] = []
	var trees: Array = []      # entrada da árvore de cada poleiro (ou null)
	var taken := PackedInt32Array()
	var feed: Array = []
	var high := 11.0
	var birds: Array[Bird] = []
	var awake := false
	var period := ""
	var cry := 2.5             # até o próximo grito (gaivotas)
	var outing := 40.0         # até a próxima revoada de todos


var colonies: Array[Colony] = []
var _rng := RandomNumberGenerator.new()
var _wilds: Node
var _director: Node
var _draw := {}               # "gull_fly" -> MultiMesh
var _used := {}
var _look := 0.0
var _hero_was := {}
var _threats: Array[Vector4] = []      # xyz + raio do susto
var _sky := {"kind": "", "count": 0, "from": Vector3.ZERO, "dir": Vector3.RIGHT, "t": -8.0, "length": 1.0}
static var _rigs := {}


func setup(wilds: Node) -> void:
	_wilds = wilds


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.randomize()
	if _rigs.is_empty():
		_rigs = JSON.parse_string(FileAccess.get_file_as_string(DIR + "birds.json"))
	for kind: String in KINDS:
		for pose: String in ["fly", "rest"]:
			_draw["%s_%s" % [kind, pose]] = _batch(kind, pose)
	var spots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "perches.json"))
	for c: Array in COLONIES:
		_settle(c, spots)
	_settle_jays()


func _batch(kind: String, pose: String) -> MultiMesh:
	var rig: Dictionary = _rigs[kind][pose]
	var overlay := ShaderMaterial.new()
	var skin := ShaderMaterial.new()
	skin.shader = SHADER
	overlay.shader = INK
	overlay.set_shader_parameter("outline_max_m", KINDS[kind]["ink"])
	for mat: ShaderMaterial in [skin, overlay]:
		mat.set_shader_parameter("flying", pose == "fly")
		for joint: String in rig:
			var v: Variant = rig[joint]
			mat.set_shader_parameter(joint, Vector2(v[0], v[1]) if v is Array else float(v))
	var scene := (load(DIR + "%s_%s.glb" % [kind, pose]) as PackedScene).instantiate()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	scene.free()
	mm.instance_count = ROOM + (SKY_ROOM if pose == "fly" else 0)
	mm.visible_instance_count = 0
	# Os pássaros andam com a câmera: a caixa vale para o mundo todo.
	mm.custom_aabb = AABB(Vector3(-400, -20, -350), Vector3(800, 120, 950))
	var inst := MultiMeshInstance3D.new()
	inst.name = "%s_%s" % [kind, pose]
	inst.multimesh = mm
	inst.material_override = skin
	inst.material_overlay = overlay
	add_child(inst)
	return mm


# --- Quem mora onde -------------------------------------------------------------------

func _settle(c: Array, spots: Dictionary) -> void:
	var colony := Colony.new()
	colony.kind = c[0]
	colony.place = c[1]
	colony.high = c[4]
	for f: Array in c[3]:
		colony.feed.append([Vector3(f[0], WorldTerrain.height_at(f[0], f[1]), f[1]), float(f[2])])
	for p: Array in spots.get(c[1], []):
		colony.perches.append(Vector3(p[0], p[1], p[2]))
		colony.trees.append(null)
	if colony.perches.is_empty() and _wilds != null:
		_trees_near(colony, colony.feed[0][0], 26.0)
	_people(colony, int(c[2]))


## Gralhas: grupos pequenos espalhados pela mata, cada um dono das copas em volta.
func _settle_jays() -> void:
	if _wilds == null:
		return
	var seats: Array[Vector3] = []
	var all: Dictionary = _wilds.get("_harvestables")
	var keys := all.keys()
	keys.sort()
	var pick := RandomNumberGenerator.new()
	pick.seed = 20261224
	for tries in 2600:
		if seats.size() >= JAY_COLONIES or keys.is_empty():
			break
		var entry: Dictionary = all[keys[pick.randi() % keys.size()]]
		var at: Vector3 = entry["pos"]
		if not str(entry["kind"]) in TREES or at.z > 285.0 or at.z < WorldTerrain.SnowMap.EDGE_Z + 30.0 or at.distance_to(Vector3(-196, 2.6, 4)) < 48.0:
			continue
		if seats.any(func(s: Vector3) -> bool: return s.distance_to(at) < JAY_GAP):
			continue
		var colony := Colony.new()
		colony.kind = "jay"
		colony.high = 11.0
		_trees_near(colony, at, 15.0)
		if colony.perches.size() < 6:
			continue
		colony.feed.append([at, 10.0])
		seats.append(at)
		_people(colony, pick.randi_range(4, 7))


func _trees_near(colony: Colony, at: Vector3, reach: float) -> void:
	var all: Dictionary = _wilds.get("_harvestables")
	for entry: Dictionary in all.values():
		var p: Vector3 = entry["pos"]
		var kind := str(entry["kind"])
		if not (kind in TREES or kind.begins_with("palm")) or Vector2(p.x - at.x, p.z - at.z).length() > reach:
			continue
		for top: Vector3 in _crown(kind, (entry["mm"] as MultiMesh).mesh):
			colony.perches.append((entry["frame"] as Transform3D) * top)
			colony.trees.append(entry)


## As pontas mais altas da copa, tiradas da própria malha.
static var _crowns := {}

func _crown(kind: String, mesh: Mesh) -> Array:
	if _crowns.has(kind):
		return _crowns[kind]
	var points: Array = []
	for s in mesh.get_surface_count():
		points.append_array(Array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	points.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
	var out: Array = []
	for p: Vector3 in points:
		if out.size() >= 2 or p.y < (points[0] as Vector3).y * 0.72:
			break
		if out.all(func(o: Vector3) -> bool: return Vector2(o.x - p.x, o.z - p.z).length() > 0.55):
			out.append(p + Vector3(0, -0.02, 0))
	_crowns[kind] = out
	return out


func _people(colony: Colony, count: int) -> void:
	var middle := Vector3.ZERO
	for f: Array in colony.feed:
		middle += f[0] / float(colony.feed.size())
	colony.center = middle
	for f: Array in colony.feed:
		colony.reach = maxf(colony.reach, middle.distance_to(f[0]) + float(f[1]))
	for p in colony.perches:
		colony.reach = maxf(colony.reach, Vector2(p.x - middle.x, p.z - middle.z).length())
	colony.taken.resize(colony.perches.size())
	for i in mini(count, colony.perches.size() - 2):      # sempre sobra poleiro para trocar
		var b := Bird.new()
		b.kind = colony.kind
		b.colony = colony
		b.size = float(KINDS[colony.kind]["size"]) * _rng.randf_range(0.92, 1.08)
		b.yaw = _rng.randf() * TAU
		colony.birds.append(b)
	colonies.append(colony)


# --- Relógio ---------------------------------------------------------------------------

func _period() -> String:
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().current_scene.get_node_or_null("GameDirector") if get_tree().current_scene != null else null
	var c := fposmod(float(_director.call("cycle")), 1.0) if _director != null else 0.45
	if c < 0.20 or c >= 0.79:
		return "night"
	if c < 0.30:
		return "dawn"
	if c < 0.42:
		return "morning"
	if c < 0.55:
		return "noon"
	return "afternoon" if c < 0.70 else "dusk"


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	delta = minf(delta, 0.1)
	var focus := _focus_of(camera)
	visible = focus.x < WorldTerrain.UNDERGROUND_X and focus.z > WorldTerrain.SnowMap.EDGE_Z
	if not visible:
		return
	var period := _period()
	_look -= delta
	var fresh := _look <= 0.0
	if fresh:
		_look = LOOK_EVERY
	for key: String in _draw:
		_used[key] = 0
	var gathered := false
	for colony in colonies:
		var d := Vector2(colony.center.x - focus.x, colony.center.z - focus.z).length()
		var near := d < colony.reach + WAKE + (8.0 if colony.awake else 0.0)
		if not near:
			colony.awake = false
			continue
		if not colony.awake:
			colony.awake = true
			colony.period = period
			_place_all(colony, period)
		if fresh and not gathered:
			_find_threats()
			gathered = true
		_live(colony, period, delta, fresh)
		if colony.kind == "gull":
			_gossip(colony, period, delta)
	_fly_over(focus, delta, period)
	for key: String in _draw:
		(_draw[key] as MultiMesh).visible_instance_count = _used[key]


## Gaivotas gritam do poleiro e do ar: mais de manhã e na revoada, nada enquanto dormem.
func _gossip(colony: Colony, period: String, delta: float) -> void:
	colony.cry -= delta
	if colony.cry > 0.0:
		return
	colony.cry = _rng.randf_range(4.0, 11.0) * (0.7 if period in ["dawn", "dusk"] else 1.0)
	var b := colony.birds[_rng.randi() % colony.birds.size()] if not colony.birds.is_empty() else null
	if b != null and period != "night" and b.asleep < 0.5:
		_cry("gull_laugh" if _rng.randf() < 0.28 else "gull_call", b)


func _cry(key: String, b: Bird) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", key, b.pos, 48.0, 0.0, 0.08)


func _focus_of(camera: Camera3D) -> Vector3:
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	if forward.y < -0.05:
		return origin + forward * (origin.y / -forward.y)
	return origin + Vector3(forward.x, 0, forward.z).normalized() * 20.0


# --- A rotina da colônia ---------------------------------------------------------------

## A colônia entra em cena já no meio do que estaria fazendo a esta hora.
func _place_all(colony: Colony, period: String) -> void:
	colony.taken.fill(0)
	colony.outing = _rng.randf_range(25.0, 70.0)
	for b in colony.birds:
		b.alarm = -1.0
		b.perch = -1
		b.asleep = 1.0 if period == "night" else 0.0
		b.wait = _rng.randf_range(2.0, 14.0)
		b.act_left = 0.0
		b.pitch = 0.0
		b.bank = 0.0
		var what := _choose(b, period)
		if what == GROUND:
			var spot := _ground_spot(colony, Vector3.INF)
			if spot.is_finite():
				b.pos = spot
				b.state = GROUND
				continue
		if what == SOAR:
			b.pos = colony.center + Vector3(0, colony.high, 0)
			_begin_soar(b, _rng.randf_range(8.0, 24.0))
			b.pos = _ring_point(b, b.angle)
			b.state = SOAR
			continue
		_sit(b, _free_perch(b, Vector3.INF))


func _choose(b: Bird, period: String) -> int:
	var odds: Array = KINDS[b.kind]["plan"][period]
	var roll := _rng.randi_range(1, int(odds[0]) + int(odds[1]) + int(odds[2]))
	if roll <= int(odds[0]):
		return GROUND
	return PERCH if roll <= int(odds[0]) + int(odds[1]) else SOAR


func _live(colony: Colony, period: String, delta: float, fresh: bool) -> void:
	if colony.period != period:
		_change_hour(colony, period)
	colony.outing -= delta
	if colony.outing <= 0.0:
		colony.outing = _rng.randf_range(50.0, 110.0)
		if period in ["morning", "afternoon"] and colony.kind != "gull":
			_all_up(colony, _rng.randf_range(7.0, 12.0), false)
	for b in colony.birds:
		if fresh:
			_watch(b)
		if b.alarm >= 0.0:
			b.alarm -= delta
			if b.alarm < 0.0:
				_flee(b)
		match b.state:
			PERCH, GROUND:
				_stand(b, period, delta)
			FLY:
				_glide_path(b, delta)
			SOAR:
				_circle(b, period, delta)
		_show(b, delta)


func _change_hour(colony: Colony, period: String) -> void:
	var was := colony.period
	colony.period = period
	if period == "dawn" or (was == "night" and period == "morning"):
		_all_up(colony, _rng.randf_range(6.0, 10.0), false)
	elif period == "dusk":
		_all_up(colony, _rng.randf_range(9.0, 15.0), true)     # última revoada antes de dormir
	elif period == "night":
		for b in colony.birds:
			if b.state == GROUND:
				b.wait = _rng.randf_range(0.2, 3.0)
			elif b.state == SOAR:
				b.soar_left = minf(b.soar_left, _rng.randf_range(0.5, 5.0))
				b.home_after = true
	else:
		for b in colony.birds:
			b.wait = minf(b.wait, _rng.randf_range(1.0, 12.0))


## O bando levanta quase junto e dá umas voltas por cima do lugar.
func _all_up(colony: Colony, seconds: float, home: bool) -> void:
	for b in colony.birds:
		if b.state == FLY:
			continue
		b.wait = _rng.randf_range(0.0, 1.8)
		b.soar_left = seconds + _rng.randf_range(0.0, 4.0)
		b.next_state = SOAR
		b.home_after = home
		b.alarm = -1.0


func _next_move(b: Bird, period: String) -> void:
	if b.next_state == SOAR and b.soar_left > 0.0 and b.state != SOAR:      # revoada marcada
		_go_soar(b, b.soar_left)
		return
	b.wait = _rng.randf_range(7.0, 20.0)
	if period == "night" or b.home_after:
		b.home_after = false
		if b.state != PERCH:
			_go_perch(b, Vector3.INF)
		return
	var what := _choose(b, period)
	if what == GROUND:
		if b.state != GROUND or _rng.randf() < 0.3:
			var spot := _ground_spot(b.colony, _nearest_hero(b.colony.center))
			if spot.is_finite():
				_go(b, spot, GROUND)
				return
		if b.state != SOAR:
			return
	elif what == SOAR:
		_go_soar(b, _rng.randf_range(12.0, 30.0))
		return
	if b.state != PERCH or _rng.randf() < 0.25:
		_go_perch(b, Vector3.INF)


# --- Parado, andando, ciscando -----------------------------------------------------------

func _stand(b: Bird, period: String, delta: float) -> void:
	b.pitch = move_toward(b.pitch, 0.0, delta * 3.0)
	b.bank = 0.0
	var sleepy := period == "night" and b.state == PERCH
	b.asleep = move_toward(b.asleep, 1.0 if sleepy else 0.0, delta * (0.25 if sleepy else 1.2))
	if b.state == PERCH and b.perch >= 0 and _felled(b.colony, b.perch) and b.alarm < 0.0:
		b.alarm = _rng.randf_range(0.0, 0.3)
	b.wait -= delta
	if b.wait <= 0.0 and b.alarm < 0.0:
		if sleepy and b.next_state != SOAR:
			b.wait = 20.0
		else:
			_next_move(b, period)
			if b.state == FLY:
				return
	b.act_left -= delta
	if b.act_left <= 0.0:
		_next_act(b, sleepy)
	var kind: Dictionary = KINDS[b.kind]
	match b.act:
		WALK:
			var to := b.goal - b.pos
			var flat := Vector2(to.x, to.z)
			var pace := float(kind["walk"]) * delta
			if flat.length() <= pace:
				b.act_left = 0.0
			else:
				b.yaw = rotate_toward(b.yaw, atan2(-to.x, -to.z), delta * 9.0)
				b.pos += to / flat.length() * pace
				b.step += delta * float(kind["step"])
			b.peck = move_toward(b.peck, 0.0, delta * 5.0)
			b.head = lerpf(b.head, 0.0, minf(1.0, delta * 10.0))
		PECK:
			# Três bicadas secas e uma pausa olhando em volta.
			var t := fposmod(b.act_left, 1.5)
			b.peck = lerpf(b.peck, pow(maxf(0.0, sin(t * TAU * 2.0)), 0.6) if t < 1.05 else 0.0, minf(1.0, delta * 22.0))
			b.head = lerpf(b.head, 0.0, minf(1.0, delta * 10.0))
		PREEN:
			b.head = lerpf(b.head, b.head_goal, minf(1.0, delta * 6.0))
			b.peck = lerpf(b.peck, 0.42 + 0.10 * sin(b.act_left * 17.0), minf(1.0, delta * 8.0))
		_:
			# Cabeça de pássaro vira de estalo e fica.
			b.head = lerpf(b.head, b.head_goal, minf(1.0, delta * 16.0))
			b.peck = move_toward(b.peck, 0.0, delta * 5.0)


func _next_act(b: Bird, sleepy: bool) -> void:
	b.act = LOOK
	b.act_left = _rng.randf_range(0.5, 1.8)
	b.head_goal = _rng.randf_range(-1.1, 1.1)
	if sleepy:
		b.head_goal = 0.0
		b.act_left = 5.0
		return
	var roll := _rng.randf()
	if b.state == GROUND:
		if roll < 0.40:
			b.act = PECK
			b.act_left = 1.5 * _rng.randi_range(1, 3)
		elif roll < 0.80:
			var a := b.yaw + _rng.randf_range(-1.3, 1.3)
			var to := b.pos + Vector3(-sin(a), 0, -cos(a)) * _rng.randf_range(0.5, 1.7)
			var seat := _floor_at(to)
			if seat.is_finite() and _clear(b.pos, seat):
				b.act = WALK
				b.goal = seat
				b.act_left = 5.0
	elif roll < 0.28:
		b.act = PREEN
		b.head_goal = 1.9 * (1.0 if _rng.randf() < 0.5 else -1.0)
		b.act_left = _rng.randf_range(1.6, 3.5)
	elif roll < 0.38:
		b.yaw += _rng.randf_range(-0.9, 0.9)


# --- Susto -------------------------------------------------------------------------------

func _find_threats() -> void:
	_threats.clear()
	for hero: Node3D in get_tree().get_nodes_in_group("players"):
		var at := hero.global_position
		var moved: float = at.distance_to(_hero_was.get(hero.get_instance_id(), at)) / LOOK_EVERY
		_hero_was[hero.get_instance_id()] = at
		_threats.append(Vector4(at.x, at.y, at.z, 2.6 + clampf(moved, 0.0, 9.0) * 0.32))      # correr espanta de mais longe
	for foe: Node3D in get_tree().get_nodes_in_group("enemies"):
		_threats.append(Vector4(foe.global_position.x, foe.global_position.y, foe.global_position.z, 3.6))
	for body: Node in get_tree().get_nodes_in_group("npc_bodies"):
		if body is Node3D:
			var at := (body as Node3D).global_position
			_threats.append(Vector4(at.x, at.y, at.z, 1.1))


func _watch(b: Bird) -> void:
	if b.state > GROUND or b.alarm >= 0.0:
		return
	var reach := 1.0 if b.state == GROUND else 0.62      # no alto ele se sente mais seguro
	for t in _threats:
		var dx := t.x - b.pos.x
		var dz := t.z - b.pos.z
		var r := t.w * reach
		if dx * dx + dz * dz < r * r and absf(t.y - b.pos.y) < (3.0 if b.state == GROUND else 2.2):
			b.alarm = _rng.randf_range(0.0, 0.10)
			if t.w > 2.0:      # um levanta, os vizinhos vão atrás
				for other in b.colony.birds:
					if other != b and other.state == GROUND and other.alarm < 0.0 and other.pos.distance_to(b.pos) < 5.0:
						other.alarm = _rng.randf_range(0.08, 0.55)
			return


func _flee(b: Bird) -> void:
	if b.state > GROUND:
		return
	var from := _nearest_hero(b.pos)
	b.next_state = PERCH
	if b.kind == "gull" and _rng.randf() < 0.45:
		_cry("gull_alarm", b)
	if b.kind == "gull" and _rng.randf() < 0.6:
		_go_soar(b, _rng.randf_range(8.0, 16.0))
	else:
		_go_perch(b, from if from.is_finite() else b.pos)
	b.wait = _rng.randf_range(10.0, 22.0)


func _nearest_hero(at: Vector3) -> Vector3:
	var best := Vector3.INF
	for hero: Node3D in get_tree().get_nodes_in_group("players"):
		if not best.is_finite() or hero.global_position.distance_to(at) < best.distance_to(at):
			best = hero.global_position
	return best


# --- Lugares ------------------------------------------------------------------------------

func _felled(colony: Colony, i: int) -> bool:
	var tree: Variant = colony.trees[i]
	return tree != null and (bool(tree["depleted"]) or bool(tree["cleared"]))


## Um poleiro vazio, de preferência perto do pássaro e longe de `away`.
func _free_perch(b: Bird, away: Vector3) -> int:
	var c := b.colony
	var best := -1
	var best_cost := INF
	for tries in 10:
		var i := _rng.randi() % c.perches.size()
		if c.taken[i] == 1 or _felled(c, i):
			continue
		var cost := c.perches[i].distance_to(b.pos) * 0.5 + _rng.randf() * 14.0
		if away.is_finite():
			cost -= minf(c.perches[i].distance_to(away), 14.0) * 2.5
		if cost < best_cost:
			best_cost = cost
			best = i
	return best


func _sit(b: Bird, i: int) -> void:
	if i < 0:
		i = _rng.randi() % b.colony.perches.size()
	b.perch = i
	b.colony.taken[i] = 1
	b.pos = b.colony.perches[i]
	b.state = PERCH


## Chão livre dentro da área de comida, longe do herói.
func _ground_spot(colony: Colony, hero: Vector3) -> Vector3:
	for tries in 8:
		var f: Array = colony.feed[_rng.randi() % colony.feed.size()]
		var a := _rng.randf() * TAU
		var at: Vector3 = f[0] + Vector3(cos(a), 0, sin(a)) * sqrt(_rng.randf()) * float(f[1])
		if hero.is_finite() and Vector2(at.x - hero.x, at.z - hero.z).length() < 4.5:
			continue
		var seat := _floor_at(at)
		if seat.is_finite():
			return seat
	return Vector3.INF


## Altura exata do piso ali; INF se houver água, móvel, parede ou gente em cima.
func _floor_at(at: Vector3) -> Vector3:
	var ground := WorldTerrain.height_at(at.x, at.z)
	if ground < WorldTerrain.WATER_SURFACE_Y + 0.04:
		return Vector3.INF
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, ground + 2.4, at.z), Vector3(at.x, ground - 0.6, at.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit["collider"] is CharacterBody3D:
		return Vector3.INF
	var y: float = (hit["position"] as Vector3).y
	if absf(y - ground) > 0.22 or (hit["normal"] as Vector3).y < 0.86:
		return Vector3.INF
	return Vector3(at.x, y, at.z)


func _clear(a: Vector3, b: Vector3) -> bool:
	var up := Vector3(0, 0.22, 0)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a + up, b + up + (b - a).normalized() * 0.3, 1)).is_empty()


# --- Voo ------------------------------------------------------------------------------------

func _go_perch(b: Bird, away: Vector3) -> void:
	var i := _free_perch(b, away)
	if i < 0:
		return
	_leave(b)
	b.perch = i
	b.colony.taken[i] = 1
	_go(b, b.colony.perches[i], PERCH)


func _leave(b: Bird) -> void:
	if b.perch >= 0:
		b.colony.taken[b.perch] = 0
		b.perch = -1


func _begin_soar(b: Bird, seconds: float) -> void:
	b.soar_left = seconds
	b.ring = _rng.randf_range(6.5, 11.0) * (1.25 if b.kind == "gull" else 0.8)
	# O bando roda para o mesmo lado, com os pássaros espalhados no círculo.
	b.turn = 1.0 if b.kind != "gull" or _rng.randf() < 0.7 else -1.0
	b.angle = _rng.randf() * TAU


func _go_soar(b: Bird, seconds: float) -> void:
	_begin_soar(b, seconds)
	var out := b.pos - b.colony.center
	b.angle = atan2(out.z, out.x) + b.turn * _rng.randf_range(0.5, 1.5)
	_go(b, _ring_point(b, b.angle), SOAR)


func _ring_point(b: Bird, angle: float) -> Vector3:
	var c := b.colony.center
	var lift := b.colony.high * (0.86 + 0.28 * fposmod(b.size * 37.0, 1.0)) + sin(angle * 2.0 + b.size * 50.0) * 0.6
	return Vector3(c.x + cos(angle) * b.ring, c.y + lift, c.z + sin(angle) * b.ring * 0.82)


## Curva de voo: sai subindo (ou no rumo em que já vinha) e chega por cima.
func _go(b: Bird, to: Vector3, then: int) -> void:
	if then != PERCH:
		_leave(b)
	var from := b.pos
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var far := flat.length()
	var dir := flat / far if far > 0.05 else Vector3(-sin(b.yaw), 0, -cos(b.yaw))
	var clear := maxf(from.y, to.y) + 1.2 + minf(far * 0.10, 2.4)
	var airborne := b.state == SOAR or b.state == FLY
	var a := from + b.heading * maxf(far * 0.35, 3.0) if airborne else Vector3(from.x, clear, from.z) + dir * far * 0.16
	var z: Vector3
	if then == SOAR:
		var ahead := _ring_point(b, b.angle + b.turn * 0.05) - to
		z = to - ahead.normalized() * maxf(far * 0.35, 3.0)
	else:
		z = Vector3(to.x, maxf(to.y + 1.3 + far * 0.10, lerpf(clear, to.y, 0.35)), to.z) - dir * minf(far * 0.30, 5.0)
	b.path = PackedVector3Array([from, a, z, to])
	b.length = 0.0
	var last := from
	for i in range(1, 11):
		var p := from.bezier_interpolate(a, z, to, i / 10.0)
		b.length += p.distance_to(last)
		last = p
	b.length = maxf(b.length, 0.8)
	b.along = 0.0
	b.state = FLY
	b.next_state = then as int
	b.asleep = 0.0
	b.peck = 0.0
	b.head = 0.0


func _glide_path(b: Bird, delta: float) -> void:
	var kind: Dictionary = KINDS[b.kind]
	var landing := b.next_state != SOAR
	var u := b.along
	var pace := lerpf(0.45, 1.0, smoothstep(0.0, 0.22, u))
	if landing:
		pace *= lerpf(1.0, 0.36, smoothstep(0.70, 1.0, u))
	# Anda pela curva com velocidade constante em metros, não em t.
	var slope := b.path[0].bezier_derivative(b.path[1], b.path[2], b.path[3], u)
	b.along += float(kind["speed"]) * pace * delta / maxf(slope.length(), b.length * 0.35)
	if b.along >= 1.0:
		b.pos = b.path[3]
		b.state = b.next_state
		b.next_state = PERCH
		if b.state != SOAR:
			b.act = LOOK
			b.act_left = _rng.randf_range(0.4, 1.0)
			b.head_goal = _rng.randf_range(-0.8, 0.8)
			b.wait = maxf(b.wait, _rng.randf_range(6.0, 16.0))
		return
	b.pos = b.path[0].bezier_interpolate(b.path[1], b.path[2], b.path[3], b.along)
	_steer(b, slope, delta)
	var climb := clampf(b.heading.y * 1.6 + 0.35, 0.0, 1.0)
	var flare := smoothstep(0.80, 0.97, b.along) if landing else 0.0
	b.power = lerpf(b.power, maxf(maxf(climb, flare), 1.0 - smoothstep(0.1, 0.4, b.along)), minf(1.0, delta * 7.0))
	b.pitch = lerpf(b.pitch, 0.75 * flare, minf(1.0, delta * 9.0)) if flare > 0.0 else b.pitch


func _circle(b: Bird, period: String, delta: float) -> void:
	b.soar_left -= delta
	b.angle += b.turn * float(KINDS[b.kind]["speed"]) * 0.78 / b.ring * delta
	var to := _ring_point(b, b.angle)
	_steer(b, to - b.pos, delta)
	b.pos = to
	# Ora bate, ora plana; quem plana mais (gaivota) quase não bate.
	var gust := sin(b.angle * 1.7 + b.size * 90.0)
	b.power = lerpf(b.power, 0.65 if gust > float(KINDS[b.kind]["glide"]) * 2.0 - 1.0 else 0.0, minf(1.0, delta * 3.0))
	if b.soar_left <= 0.0:
		_next_move(b, period)
		if b.state == SOAR:
			b.soar_left = 4.0


func _steer(b: Bird, way: Vector3, delta: float) -> void:
	if way.length_squared() < 0.000001:
		return
	b.heading = way.normalized()
	var flat := Vector2(b.heading.x, b.heading.z).length()
	if flat > 0.12:
		var goal := atan2(-b.heading.x, -b.heading.z)
		var swing := angle_difference(b.yaw, goal)
		b.yaw += swing * minf(1.0, delta * 9.0)
		b.bank = lerpf(b.bank, clampf(swing * 2.2, -0.75, 0.75), minf(1.0, delta * 5.0))
	b.pitch = lerpf(b.pitch, clampf(atan2(b.heading.y, maxf(flat, 0.3)) * 0.7, -0.5, 0.7), minf(1.0, delta * 6.0))


# --- Desenho ----------------------------------------------------------------------------------

func _show(b: Bird, delta: float) -> void:
	if b.state == FLY or b.state == SOAR:
		var kind: Dictionary = KINDS[b.kind]
		b.beat += delta * TAU * float(kind["beat"]) * lerpf(0.75, 1.35, b.power)
		var legs := smoothstep(0.80, 0.95, b.along) if b.state == FLY and b.next_state != SOAR else 0.0
		if b.state == FLY and b.path.size() == 4:
			legs = maxf(legs, 1.0 - smoothstep(0.0, 0.10, b.along))
		_put(b.kind + "_fly", b.pos + Vector3(0, 0.12 * legs, 0), b.yaw, b.pitch, b.bank, b.size, _wings(b.beat, b.power * float(kind["swing"]), legs))
		return
	var hop := 0.0
	var stride := 0.0
	var head := b.head
	var nod := b.peck
	if b.act == WALK:
		if bool(KINDS[b.kind]["hop"]):
			hop = absf(sin(b.step * 0.5)) * 0.09
		else:
			stride = sin(b.step) * 0.5
			nod += (0.5 + 0.5 * sin(b.step * 2.0)) * 0.13      # pombo anda marcando com a cabeça
	var breath := sin(Time.get_ticks_msec() * 0.0021 + b.size * 40.0) * 0.012 * b.asleep
	_put(b.kind + "_rest", b.pos + Vector3(0, hop, 0), b.yaw, b.pitch, 0.0, b.size * (1.0 + breath), Color(head, stride, nod, b.asleep))


## A asa desce aberta e rápida, sobe recolhida, e a ponta chega atrasada.
func _wings(beat: float, swing: float, legs: float) -> Color:
	var s := sin(beat + 0.35 * sin(beat))
	var up := maxf(0.0, cos(beat))
	return Color(GLIDE + s * swing, -0.06 + sin(beat - 1.1) * swing * 0.55, up * swing * 0.75 + 0.05, legs)


func _put(key: String, at: Vector3, yaw: float, pitch: float, bank: float, size: float, pose: Color) -> void:
	var mm: MultiMesh = _draw[key]
	var i: int = _used[key]
	if i >= mm.instance_count:
		return
	_used[key] = i + 1
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, bank)
	mm.set_instance_transform(i, Transform3D(basis.scaled_local(Vector3.ONE * size), at))
	mm.set_instance_custom_data(i, pose)


# --- Bandos de passagem -------------------------------------------------------------------------

## De vez em quando um bando atravessa o céu, em V, da espécie do lugar. À noite, nenhum.
func _fly_over(focus: Vector3, delta: float, period: String) -> void:
	_sky["t"] += delta
	if _sky["t"] > _sky["length"]:
		_sky["t"] = -_rng.randf_range(9.0, 24.0)
		var angle := _rng.randf() * TAU
		var dir := Vector3(cos(angle), 0, sin(angle))
		_sky["dir"] = dir
		_sky["from"] = focus - dir * 55.0 + Vector3(-dir.z, 0, dir.x) * _rng.randf_range(-12.0, 12.0) + Vector3(0, _rng.randf_range(10.0, 14.0), 0)
		_sky["length"] = 110.0 / 8.0
		_sky["kind"] = "gull" if focus.z > 270.0 else ("pigeon" if focus.x < -150.0 else "jay")
		_sky["count"] = 0 if period == "night" else _rng.randi_range(4, SKY_ROOM)
	var t: float = _sky["t"]
	if t < 0.0:
		return
	var dir: Vector3 = _sky["dir"]
	var side := Vector3(-dir.z, 0, dir.x)
	var lead: Vector3 = _sky["from"] + dir * t * 8.0
	var kind: Dictionary = KINDS[_sky["kind"]] if _sky["kind"] != "" else {}
	for i: int in _sky["count"]:
		var row := (i + 1) / 2
		var wing := 1.0 if i % 2 else -1.0
		var at := lead - dir * (row * 1.7 + 0.4 * sin(i * 5.3)) + side * wing * (row * 1.35 + 0.3 * sin(i * 3.1)) + Vector3(0, sin(t * 1.3 + i) * 0.35, 0)
		var push := clampf(0.55 + sin(t * 1.4 + i * 1.9) * (0.4 + float(kind["glide"])), 0.0, 1.0)
		_put(_sky["kind"] + "_fly", at, atan2(-dir.x, -dir.z), 0.0, sin(t * 0.8 + i) * 0.08, 0.96 + 0.03 * (i % 4), _wings(t * TAU * float(kind["beat"]) + i * 1.3, push * float(kind["swing"]), 0.0))
