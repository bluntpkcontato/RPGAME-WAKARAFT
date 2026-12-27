extends RefCounted
## Small hand-shaped places scattered over the wilds, so walking the map
## turns up something to look at: an abandoned camp, a stone circle, an old
## well, a broken cart, a roadside shrine, a fairy ring, beehives, a ruined
## hut and a woodcutter's clearing. Purely decorative (no loot, no network);
## the solid parts get colliders so players walk around them.

const LowPoly = preload("res://scripts/core/low_poly.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const KIT := "res://assets/third_party/kenney/"
const QuestSearchSpot = preload("res://scripts/world/quest_search_spot.gd")

## Name, wanted position, clear radius. Wilds moves each one to the nearest
## free ground and keeps vegetation out of the radius.
const PLACES := [
	["abandoned_camp", Vector3(-82, 0, -58), 6.0],
	["stone_circle", Vector3(70, 0, 8), 7.5],
	["old_well", Vector3(-70, 0, 62), 4.0],
	["broken_cart", Vector3(58, 0, 80), 4.5],
	["shrine", Vector3(-20, 0, -70), 4.0],
	["fairy_ring", Vector3(-118, 0, -100), 4.0],
	["beehives", Vector3(-118, 0, 44), 5.0],
	["ruined_hut", Vector3(128, 0, 0), 6.5],
	["woodcutter", Vector3(-20, 0, 118), 6.0],
	["stone_circle", Vector3(-128, 0, 112), 7.5],
	["abandoned_camp", Vector3(80, 0, 128), 6.0],
	["shrine", Vector3(124, 0, 62), 4.0],
	["fairy_ring", Vector3(40, 0, -120), 4.0],
	["old_well", Vector3(130, 0, -48), 4.0],
]

## Micro-cenários extras espalhados pelos espaços vazios do bioma da Terra
## (processados após _flush com semente própria e clear_area, preservando o mapa antigo).
const EXTRA_PLACES := [
	# Norte-Oeste (entre Bosque das Brumas, Castelo e Cachoeira)
	["fallen_watchtower", Vector3(-95, 0, -163), 7.5],
	["hunter_camp", Vector3(-124, 0, -132), 6.5],
	["mossy_arch", Vector3(-76, 0, -118), 6.5],
	["stone_cairn", Vector3(-114, 0, -82), 5.5],
	# Norte-Central / Leste (entre Cachoeira, Passagem Gélida, Pedreira e Torre)
	["stone_cairn", Vector3(-14, 0, -142), 5.5],
	["lumber_camp", Vector3(-14, 0, -108), 6.5],
	["hunter_camp", Vector3(54, 0, -148), 6.5],
	["mossy_arch", Vector3(74, 0, -112), 6.5],
	# Centro-Oeste (entre Vila, Abadia, Brejo e Rio)
	["herb_garden", Vector3(-164, 0, 56), 6.5],
	["sunken_courtyard", Vector3(-112, 0, 150), 8.0],
	["lumber_camp", Vector3(-74, 0, 148), 6.5],
	["shrine", Vector3(-142, 0, 138), 4.5],
	# Leste (entre Mirante, Lagoa das Junças, Ruínas e Colinas do Bule)
	["fallen_watchtower", Vector3(106, 0, -18), 7.5],
	["herb_garden", Vector3(122, 0, 108), 6.5],
	["traveler_rest", Vector3(120, 0, 152), 7.0],
	# Sul e transição para a Costa das Marés
	["mossy_arch", Vector3(-12, 0, 166), 6.5],
	["traveler_rest", Vector3(-146, 0, 256), 7.0],
	["hunter_camp", Vector3(-78, 0, 258), 6.5],
	["herb_garden", Vector3(96, 0, 266), 6.5],
]

var _root: Node3D
var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()
var _stone := LowPoly.stone_material("#62666b")
var _moss := LowPoly.material("#5f7c3a")
var _wood := LowPoly.wood_material("#6b4a33")
var _old_wood := LowPoly.wood_material("#7d6a55")
var _cloth := LowPoly.material("#a65a3f")


func _init(root: Node3D, seed_value: int) -> void:
	_root = root
	_rng.seed = seed_value
	_body = StaticBody3D.new()
	_body.name = "PlaceColliders"
	_body.collision_mask = 0
	root.add_child(_body)


func build(kind: String, at: Vector3) -> Node3D:
	var place := Node3D.new()
	place.name = "Place_%s_%d_%d" % [kind, int(at.x), int(at.z)]
	place.position = at
	place.rotation.y = _rng.randf() * TAU
	_root.add_child(place)
	call("_" + kind, place)
	for g: Node in place.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.visibility_range_end <= 0.0:
			gi.visibility_range_end = 115.0
	return place


# --- Places -----------------------------------------------------------------------

func _abandoned_camp(p: Node3D) -> void:
	var tent := _glb(p, "survival-kit/tent.glb", Vector3(-1.8, 0, -0.8), 1.0, 0.3)
	tent.rotation_degrees.z = 5.0  # sagging, half collapsed
	var canvas := _glb(p, "survival-kit/tent-canvas.glb", Vector3(-1.8, 0, -0.8), 1.0, 0.3)
	canvas.rotation_degrees.z = 5.0
	_solid(p, Vector3(-1.6, 0, -0.6), 1.1)
	_glb(p, "survival-kit/campfire-pit.glb", Vector3(0.9, 0, 0.6), 1.2, 0.0)
	_glb(p, "survival-kit/bedroll.glb", Vector3(1.0, 0.01, -1.4), 1.2, 1.2)
	_glb(p, "survival-kit/tree-log.glb", Vector3(2.4, 0, 1.4), 0.7, 1.9)
	_glb(p, "survival-kit/resource-wood.glb", Vector3(-0.4, 0, 2.0), 1.0, 0.6)
	# A rusty pot lying on its side and a torn banner on a pole.
	LowPoly.limb(p, LowPoly.material("#4a4038", 0.3), Vector3(0.2, 0.14, 1.4), Vector3(0.5, 0.18, 1.2), 0.15, 0.13, 7)
	Craft.block(p, _wood, Vector3(0.08, 2.0, 0.08), Vector3(-3.0, 1.0, 1.0), Vector3(0, 0, 4))
	Craft.block(p, _cloth, Vector3(0.6, 0.45, 0.03), Vector3(-2.7, 1.65, 1.0), Vector3(0, 0, -6))
	# A barraca a oeste do rio guarda a pista da primeira caça ao tesouro.
	# A outra barraca continua sendo apenas decoração até receber sua própria quest.
	if p.position.x < 0.0:
		var search := QuestSearchSpot.new()
		search.name = "SigridLostKey"
		search.quest_id = "ridge_scout"
		search.position = Vector3(0.78, 0.04, 0.72)
		p.add_child(search)


func _stone_circle(p: Node3D) -> void:
	var craft := Craft.node(p)
	var rune := Craft.mat("glow", "#7fe0d0", 1.3)
	var count := 9
	for i in count:
		var angle := float(i) / count * TAU
		var at := Vector3(cos(angle) * 4.6, 0, sin(angle) * 4.6)
		if i == 3:
			# Uma pedra caiu e o musgo tomou conta.
			var down := _menhir(craft, at + Vector3(0, 0.26, 0), 1.9, rad_to_deg(-angle), Vector3(0, 0, 86))
			Craft.ball(down, _moss, Vector3(0.24, 1.0, 0), 0.3, Vector3(0.35, 1.7, 0.9))
			continue
		var h := _rng.randf_range(1.5, 2.4)
		var lean := Vector3(_rng.randf_range(-5, 5), 0, _rng.randf_range(-6, 6))
		var stone := _menhir(craft, at, h, rad_to_deg(-angle) + 90.0, lean)
		if i % 2 == 0:   # runa gasta na face de dentro
			for k in 3:
				Craft.block(stone, rune, Vector3(0.05, 0.17, 0.03), Vector3(-0.07 + 0.07 * k, h * 0.58 + 0.07 * (k % 2), -0.29), Vector3(0, 0, -35 + 35 * k), 0.01)
		_solid(p, at, 0.45)
	# Altar: laje grossa sobre dois calços, com a runa acesa e degrau em volta.
	Craft.lathe(craft, _stone, [Vector2(0.0, 0.0), Vector2(1.35, 0.0), Vector2(1.28, 0.1), Vector2(0.0, 0.12)], Vector3.ZERO, 9)
	for x: float in [-0.42, 0.42]:
		Craft.block(craft, _stone, Vector3(0.34, 0.4, 0.66), Vector3(x, 0.28, 0), Vector3(0, x * 14.0, 0), 0.07)
	Craft.block(craft, _stone, Vector3(1.55, 0.2, 0.95), Vector3(0, 0.56, 0), Vector3(0, 3, 0), 0.07)
	Craft.tube(craft, rune, Craft.circle_points(Vector3(0, 0.665, 0), 0.24, 0.0, TAU, 20), 0.018, 5)
	Craft.block(craft, rune, Vector3(0.24, 0.02, 0.24), Vector3(0, 0.665, 0), Vector3(0, 45, 0), 0.005)
	Craft.bake(craft)
	_solid(p, Vector3.ZERO, 0.7)


## Pedra em pé: lasca de seis faces que afina para um topo quebrado, com musgo no alto e no pé.
func _menhir(root: Node3D, at: Vector3, h: float, yaw: float, lean: Vector3) -> Node3D:
	var n := Craft.node(root, at)
	n.rotation_degrees = Vector3(lean.x, yaw, lean.z)
	var body := Craft.lathe(n, _stone, [Vector2(0.0, -0.25), Vector2(0.46, -0.25), Vector2(0.49, h * 0.22), Vector2(0.42, h * 0.62), Vector2(0.34, h * 0.9), Vector2(0.14, h), Vector2(0.0, h + 0.03)], Vector3.ZERO, 6)
	body.scale = Vector3(1.0, 1.0, 0.64)
	Craft.ball(n, _moss, Vector3(0.05, h * 0.96, 0), 0.27, Vector3(1.0, 0.32, 0.72))
	Craft.ball(n, _moss, Vector3(-0.2, 0.03, 0.2), 0.32, Vector3(1.2, 0.35, 0.8))
	return n


func _old_well(p: Node3D) -> void:
	if p.position.x < 0:
		_clue(p, 2, Vector3(1.65, 0, 0))
	# O mesmo poço da vila, abandonado: musgo na boca e pedras soltas em volta.
	var craft := Craft.node(p)
	Craft.well(craft, Vector3.ZERO)
	for i in 7:
		var a := i * 0.93
		Craft.ball(craft, _moss, Vector3(cos(a) * 1.0, 0.86 if i % 2 else 0.04, sin(a) * 1.0), 0.2, Vector3(1.2, 0.35, 0.9))
	for i in 4:
		var a := 0.7 + i * 1.7
		Craft.block(craft, _stone, Vector3(0.38, 0.22, 0.28), Vector3(cos(a) * 1.5, 0.08, sin(a) * 1.5), Vector3(8, i * 61.0, -9), 0.06)
	Craft.bake(craft)


func _clue(p: Node3D, step: int, offset: Vector3) -> void:
	var spot := QuestSearchSpot.new()
	spot.name = "CourierClue%d" % step
	spot.clue_step = step
	spot.quest_id = "echo"
	spot.position = offset
	p.add_child(spot)
	spot.global_position = WorldTerrain.snap(spot.global_position, 0.035)


func _broken_cart(p: Node3D) -> void:
	_clue(p, 0, Vector3(1.2, 0, 1.6))
	var cargo := QuestSearchSpot.new()
	cargo.name = "LostCaravanCargo"
	cargo.quest_id = "caravan_goods"
	cargo.position = Vector3(-2.2, 0.05, -1.6)
	p.add_child(cargo)
	# Carroça tombada: o leito de tábuas pende para o lado da roda perdida.
	var craft := Craft.node(p)
	var bed := Craft.node(craft, Vector3(0, 0.55, 0))
	bed.rotation_degrees.z = -14.0
	var iron := Craft.mat("iron", "#4b4540")
	for i in 7:
		if i != 4:   # falta uma tábua
			Craft.block(bed, _old_wood if i % 2 else _wood, Vector3(2.4 - 0.12 * (i % 3), 0.07, 0.165), Vector3(0.03 * (i % 3), 0, -0.54 + i * 0.18), Vector3.ZERO, 0.015)
	for x: float in [-0.95, 0.0, 0.95]:
		Craft.block(bed, _wood, Vector3(0.12, 0.1, 1.36), Vector3(x, -0.08, 0), Vector3.ZERO, 0.02)
	for side: float in [-1.0, 1.0]:
		for x: float in [-1.1, -0.35, 0.4, 1.1]:
			Craft.block(bed, _wood, Vector3(0.08, 0.5, 0.07), Vector3(x, 0.22, side * 0.64), Vector3(side * 7.0, 0, 0), 0.015)
		for k in 2:
			if not (side > 0.0 and k == 1):   # a ripa de cima quebrou deste lado
				Craft.block(bed, _old_wood, Vector3(2.4, 0.15, 0.045), Vector3(0, 0.14 + k * 0.23, side * (0.69 + k * 0.03)), Vector3(side * 7.0, 0, 0), 0.015)
	Craft.block(bed, _old_wood, Vector3(1.0, 0.14, 0.045), Vector3(-0.6, 0.36, 0.72), Vector3(7, 0, 9), 0.015)
	Craft.tube(bed, iron, [Vector3(0.7, -0.16, -0.82), Vector3(0.7, -0.16, 0.82)], 0.045, 7)
	for side: float in [-1.0, 1.0]:   # varais de puxar, um deles partido
		Craft.tube(craft, _wood, [Vector3(1.1, 0.3, side * 0.45), Vector3(1.9, 0.2, side * 0.47), Vector3(2.9 if side > 0.0 else 2.2, 0.07, side * 0.42)], [0.055, 0.048, 0.035], 7)
	_wheel(craft, Vector3(0.7, 0.42, 0.86), 0.0)
	_wheel(craft, Vector3(0.7, 0.42, -0.86), 0.0)
	_wheel(craft, Vector3(-1.9, 0.08, -1.2), 90.0)  # a roda perdida, deitada no chão
	Craft.sack(craft, Vector3(-1.25, 0.0, 0.75))
	Craft.bake(craft)
	_glb(p, "survival-kit/resource-planks.glb", Vector3(-0.8, 0, 1.4), 0.9, 1.1)
	_solid(p, Vector3.ZERO, 1.3)


## Roda de carroça: aro de madeira com cinta de ferro, oito raios torneados e cubo.
func _wheel(p: Node3D, at: Vector3, lie: float) -> void:
	var holder := Craft.node(p, at)
	holder.rotation_degrees.x = 90.0 + lie
	Craft.lathe(holder, _wood, [Vector2(0.41, -0.05), Vector2(0.5, -0.05), Vector2(0.5, 0.05), Vector2(0.41, 0.05), Vector2(0.41, -0.05)], Vector3.ZERO, 22)
	Craft.lathe(holder, Craft.mat("iron", "#4b4540"), [Vector2(0.5, -0.04), Vector2(0.52, -0.04), Vector2(0.52, 0.04), Vector2(0.5, 0.04)], Vector3.ZERO, 22)
	Craft.lathe(holder, _wood, [Vector2(0.0, -0.12), Vector2(0.07, -0.12), Vector2(0.105, -0.04), Vector2(0.105, 0.04), Vector2(0.07, 0.12), Vector2(0.0, 0.12)], Vector3.ZERO, 10)
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		Craft.tube(holder, _old_wood, [d * 0.09, d * 0.26, d * 0.43], [0.028, 0.034, 0.024], 6)


func _shrine(p: Node3D) -> void:
	if p.position.z < 0:
		_clue(p, 1, Vector3(-0.95, 0, 0.65))
	var craft := Craft.node(p)
	# Dois degraus, coluna com nicho aceso e telhadinho de duas águas.
	Craft.block(craft, _stone, Vector3(1.3, 0.18, 1.1), Vector3(0, 0.09, 0), Vector3.ZERO, 0.05)
	Craft.block(craft, _stone, Vector3(0.98, 0.16, 0.82), Vector3(0, 0.25, -0.02), Vector3.ZERO, 0.05)
	Craft.block(craft, _stone, Vector3(0.56, 0.5, 0.44), Vector3(0, 0.57, -0.06), Vector3.ZERO, 0.05)
	Craft.block(craft, _stone, Vector3(0.7, 0.1, 0.56), Vector3(0, 0.86, -0.04), Vector3.ZERO, 0.03)
	Craft.block(craft, _stone, Vector3(0.62, 0.52, 0.12), Vector3(0, 1.16, -0.24), Vector3.ZERO, 0.03)
	for side: float in [-1.0, 1.0]:
		Craft.block(craft, _stone, Vector3(0.13, 0.52, 0.42), Vector3(side * 0.25, 1.16, -0.05), Vector3.ZERO, 0.03)
		for k in 3:   # telhas de pedra em escama
			Craft.block(craft, LowPoly.stone_material("#54606a"), Vector3(0.24, 0.05, 0.7), Vector3(side * (0.41 - k * 0.15), 1.47 + k * 0.1, -0.04), Vector3(0, 0, -side * 28.0), 0.02)
	Craft.tube(craft, _stone, [Vector3(0, 1.73, -0.42), Vector3(0, 1.73, 0.34)], 0.055, 7)
	Craft.lathe(craft, Craft.mat("glow", "#ffcf7a", 1.4), [Vector2(0.0, 0.0), Vector2(0.09, 0.06), Vector2(0.1, 0.16), Vector2(0.05, 0.26), Vector2(0.0, 0.3)], Vector3(0, 0.95, 0.0), 8)
	Craft.ball(craft, _moss, Vector3(-0.5, 0.2, 0.38), 0.2, Vector3(1.2, 0.35, 0.8))
	Craft.ball(craft, _moss, Vector3(0.2, 1.68, -0.1), 0.16, Vector3(1.1, 0.4, 1.4))
	# Oferendas: velas derretidas, flores e uma tigela de frutinhas.
	for i in 3:
		var tall := 0.12 + 0.05 * i
		var at := Vector3(-0.38 + 0.16 * i, 0.33, 0.3)
		Craft.lathe(craft, Craft.mat("plain", "#efe6cf"), [Vector2(0.0, 0.0), Vector2(0.055, 0.0), Vector2(0.036, 0.03), Vector2(0.032, tall), Vector2(0.0, tall)], at, 8)
		Craft.lathe(craft, Craft.mat("glow", "#ffb257", 2.0), [Vector2(0.0, 0.0), Vector2(0.018, 0.03), Vector2(0.0, 0.08)], at + Vector3(0, tall, 0), 6)
	Craft.lathe(craft, _wood, [Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.14, 0.09), Vector2(0.12, 0.09), Vector2(0.06, 0.03), Vector2(0.0, 0.03)], Vector3(0.3, 0.33, 0.28), 10)
	for i in 6:
		Craft.ball(craft, Craft.mat("plain", "#c4334a"), Vector3(0.3 + 0.045 * cos(i * 1.05), 0.41, 0.28 + 0.045 * sin(i * 1.05)), 0.03)
	Craft.bake(craft)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 1.0, 0.5)
	light.light_color = Color("#ffc27a")
	light.light_energy = 0.7
	light.omni_range = 3.5
	p.add_child(light)
	_solid(p, Vector3.ZERO, 0.6)


func _fairy_ring(p: Node3D) -> void:
	var stem := LowPoly.material("#eadfcb")
	var caps := [LowPoly.material("#c9443a"), LowPoly.material("#b8743f"), LowPoly.material("#d9c7a5")]
	var glow := LowPoly.material("#bff2ff", 0.0, 1.4)
	for i in 26:
		var angle := float(i) / 26.0 * TAU + _rng.randf_range(-0.06, 0.06)
		var r := 2.4 + _rng.randf_range(-0.2, 0.2)
		var at := Vector3(cos(angle) * r, 0, sin(angle) * r)
		var h := _rng.randf_range(0.2, 0.42)
		var w := _rng.randf_range(0.17, 0.26)
		LowPoly.limb(p, stem, at, at + Vector3(0, h, 0), 0.05, 0.04, 6)
		LowPoly.limb(p, glow if i % 5 == 0 else caps[i % 3], at + Vector3(0, h - 0.03, 0), at + Vector3(0, h + 0.1, 0), w, 0.04, 7)
		if i % 3 == 0:
			var small := at + Vector3(_rng.randf_range(-0.25, 0.25), 0, _rng.randf_range(-0.25, 0.25))
			LowPoly.limb(p, stem, small, small + Vector3(0, 0.12, 0), 0.03, 0.025, 5)
			LowPoly.limb(p, caps[(i + 1) % 3], small + Vector3(0, 0.1, 0), small + Vector3(0, 0.16, 0), 0.09, 0.02, 6)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 0.4, 0)
	light.light_color = Color("#9fe8ff")
	light.light_energy = 0.5
	light.omni_range = 4.0
	p.add_child(light)


func _beehives(p: Node3D) -> void:
	var straw := LowPoly.material("#c89b4a")
	var straw_dark := LowPoly.material("#a87d38")
	for i in 3:
		var at := Vector3(-1.4 + 1.4 * i, 0, _rng.randf_range(-0.3, 0.3))
		var hive := Craft.node(p, at)
		# Mesinha de tábuas e colmeia de palha trançada em cordões.
		Craft.block(hive, _old_wood, Vector3(0.78, 0.07, 0.74), Vector3(0, 0.37, 0), Vector3.ZERO, 0.02)
		for x: float in [-0.29, 0.29]:
			for z: float in [-0.27, 0.27]:
				Craft.tube(hive, _wood, [Vector3(x * 1.15, -0.05, z * 1.15), Vector3(x, 0.36, z)], 0.035, 6)
		for k in 9:
			var t := k / 8.0
			Craft.tube(hive, straw if k % 2 == 0 else straw_dark, Craft.circle_points(Vector3(0, 0.44 + t * 0.5, 0), maxf(0.33 * sqrt(1.0 - t * t * 0.96), 0.03), 0.0, TAU, 16), 0.045, 6)
		Craft.lathe(hive, straw_dark, [Vector2(0.31, 0.4), Vector2(0.3, 0.62), Vector2(0.2, 0.84), Vector2(0.0, 0.95)], Vector3.ZERO, 14)
		Craft.ball(hive, LowPoly.material("#2c2016"), Vector3(0, 0.49, 0.34), 0.075, Vector3(1.1, 0.8, 0.5))
		Craft.bake(hive)
		_solid(p, at, 0.45)
	_solid_model(p, _glb(p, "survival-kit/fence.glb", Vector3(0, 0, -1.6), 1.3, 0.0))
	_solid_model(p, _glb(p, "survival-kit/fence.glb", Vector3(2.6, 0, -1.6), 1.3, 0.0))


func _ruined_hut(p: Node3D) -> void:
	var wall := _glb(p, "fantasy-town-kit/wall.glb", Vector3(0, 0, -1.6), 1.6, 0.0)
	wall.rotation_degrees.z = -3.0
	# Each standing piece blocks along its whole width, not just a post in
	# the middle (the wall ends used to let heroes and arrows through).
	_solid_model(p, wall)
	_solid_model(p, _glb(p, "fantasy-town-kit/wall-window-shutters.glb", Vector3(-1.6, 0, 0), 1.6, PI * 0.5))
	_solid_model(p, _glb(p, "fantasy-town-kit/chimney.glb", Vector3(1.4, 0, -1.4), 1.4, 0.0))
	# Rubble, a fallen beam and weeds where the floor was.
	for i in 7:
		var at := Vector3(_rng.randf_range(-0.8, 2.2), 0.1, _rng.randf_range(-0.6, 2.0))
		Craft.block(p, _stone, Vector3(0.3, 0.2, 0.25) * _rng.randf_range(0.7, 1.4), at, Vector3(0, _rng.randf() * 90.0, _rng.randf_range(-10, 10)))
	Craft.block(p, _old_wood, Vector3(3.2, 0.18, 0.18), Vector3(0.4, 0.35, 0.4), Vector3(0, 30, 12))


func _woodcutter(p: Node3D) -> void:
	for i in 5:
		var angle := float(i) / 5.0 * TAU + _rng.randf_range(-0.3, 0.3)
		_glb(p, "nature-kit/stump_round.glb", Vector3(cos(angle) * 3.2, 0, sin(angle) * 3.2), _rng.randf_range(3.2, 4.4), _rng.randf() * TAU)
	var block := _glb(p, "nature-kit/stump_round.glb", Vector3.ZERO, 4.2, 0.0)
	block.name = "ChoppingBlock"
	var axe := _glb(p, "survival-kit/tool-axe.glb", Vector3(0.05, 0.5, 0), 0.9, 0.4)
	axe.rotation_degrees.z = 35.0
	_glb(p, "survival-kit/resource-wood.glb", Vector3(1.4, 0, 0.6), 1.3, 0.2)
	_glb(p, "survival-kit/resource-wood.glb", Vector3(1.5, 0.3, 0.65), 1.2, 0.5)
	_glb(p, "survival-kit/tree-log.glb", Vector3(-1.6, 0, 1.0), 0.75, 1.1)
	_solid(p, Vector3(1.45, 0, 0.6), 0.6)


# --- Novos micro-cenários para espaços vazios do bioma da Terra -------------------

## Torre de vigia em ruínas: base de pedra quebrada, vigas caídas, estandarte e braseiro.
func _fallen_watchtower(p: Node3D) -> void:
	var stones := [Craft.mat("stone", "#7e7a72"), Craft.mat("stone", "#6d6a63"), Craft.mat("stone", "#918c80")]
	var moss := Craft.mat("", "#5e7a3b")
	var beam := Craft.mat("wood", "#5a3d28")
	var craft := Craft.node(p)
	# Lajes de piso no miolo da torre.
	for sx: float in [-1.0, 0.0, 1.0]:
		for sz: float in [-1.0, 0.0, 1.0]:
			Craft.block(craft, stones[(int(sx + sz) + 3) % 3], Vector3(1.12, 0.14, 1.12),
				Vector3(sx * 1.18, 0.06, sz * 1.18), Vector3(0, _rng.randf_range(-3, 3), 0), 0.04)
	# Muros em L quebrados (lados norte e oeste mais altos; sul/leste abertos para a câmera).
	for side: Array in [
		[Vector3(0, 0, -2.0), Vector3(4.2, 1.0, 0.7), 4],
		[Vector3(-2.0, 0, 0), Vector3(0.7, 1.0, 3.6), 3],
		[Vector3(2.0, 0, -0.7), Vector3(0.7, 1.0, 1.9), 2],
	]:
		var pos: Vector3 = side[0]
		var dims: Vector3 = side[1]
		var rows: int = side[2]
		for r in rows:
			var shrink := float(r) * 0.28
			Craft.block(craft, stones[(r + rows) % 3],
				Vector3(maxf(dims.x - shrink, 0.6), 0.72, maxf(dims.z - shrink, 0.6)),
				pos + Vector3(0, 0.36 + float(r) * 0.72, 0), Vector3(0, _rng.randf_range(-2, 2), 0), 0.08)
		_solid(p, pos, 1.15)
	# Musgo e vigas de madeira tombadas no canto.
	Craft.block(craft, moss, Vector3(1.8, 0.12, 0.72), Vector3(-0.6, 2.94, -2.0), Vector3.ZERO, 0.03)
	Craft.block(craft, beam, Vector3(3.6, 0.22, 0.22), Vector3(0.5, 1.1, -0.8), Vector3(10, 26, -28), 0.03)
	Craft.block(craft, beam, Vector3(2.8, 0.2, 0.2), Vector3(-0.6, 0.35, 1.1), Vector3(-4, -38, 10), 0.03)
	# Mastro torto com estandarte rasgado e braseiro aceso.
	Craft.tube(craft, beam, [Vector3(-1.8, 0.0, -1.8), Vector3(-2.0, 4.4, -1.7)], [0.1, 0.07], 7)
	Craft.block(craft, Craft.mat("cloth", "#a64034"), Vector3(0.85, 1.35, 0.05), Vector3(-1.52, 3.5, -1.72), Vector3(0, 0, -6), 0.02)
	Craft.lathe(craft, Craft.mat("stone", "#6d6a63"),
		[Vector2(0.0, 0.0), Vector2(0.55, 0.0), Vector2(0.45, 0.85), Vector2(0.58, 0.96), Vector2(0.0, 0.96)],
		Vector3(1.6, 0, 1.7), 10)
	Craft.ball(craft, Craft.mat("glow", "#ff9638", 2.2), Vector3(1.6, 1.15, 1.7), 0.28, Vector3(1.0, 1.35, 1.0))
	_solid(p, Vector3(1.6, 0, 1.7), 0.65)
	# Entulho caído ao redor.
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.4
		Craft.block(craft, stones[i % 3], Vector3(0.55, 0.36, 0.48),
			Vector3(cos(a) * 3.1, 0.16, sin(a) * 3.1), Vector3(8, float(i) * 43.0, -6), 0.07)
	Craft.bake(craft)
	var light := OmniLight3D.new()
	light.position = Vector3(1.6, 1.8, 1.7)
	light.light_color = Color("#ffaa52")
	light.light_energy = 1.4
	light.omni_range = 6.5
	light.distance_fade_enabled = true
	light.distance_fade_begin = 34.0
	light.distance_fade_length = 12.0
	p.add_child(light)


## Acampamento de caçador: curtidor de peles, alvo de arco e flecha, abrigo e fogueira.
func _hunter_camp(p: Node3D) -> void:
	var craft := Craft.node(p)
	var wood := Craft.mat("wood", "#6b4a33")
	var dark := Craft.mat("wood", "#4e3422")
	var hide := Craft.mat("cloth", "#b58452")
	var straw := Craft.mat("", "#d4b56a")

	# Abrigo inclinado de lona marrom.
	for x: float in [-1.3, 1.3]:
		Craft.tube(craft, wood, [Vector3(x - 1.5, 0, -2.0), Vector3(x - 1.5, 1.85, -2.0)], 0.07, 6)
		Craft.tube(craft, wood, [Vector3(x - 1.5, 0, -0.2), Vector3(x - 1.5, 0.5, -0.2)], 0.06, 6)
	Craft.cloth(craft, Craft.mat("cloth", "#7c5e3c"), [
		[Vector3(-2.9, 1.85, -2.1), Vector3(-1.5, 1.78, -2.1), Vector3(-0.1, 1.85, -2.1)],
		[Vector3(-2.9, 1.15, -1.1), Vector3(-1.5, 1.05, -1.1), Vector3(-0.1, 1.15, -1.1)],
		[Vector3(-2.9, 0.45, -0.1), Vector3(-1.5, 0.42, -0.1), Vector3(-0.1, 0.45, -0.1)],
	])
	_solid(p, Vector3(-1.5, 0, -1.1), 1.35)

	# Cavalete de secar pele.
	var rack := Craft.node(craft, Vector3(2.1, 0, -1.3), -0.4)
	for x: float in [-0.9, 0.9]:
		Craft.tube(rack, wood, [Vector3(x, 0, -0.2), Vector3(x, 1.9, 0.1)], 0.06, 6)
	Craft.tube(rack, dark, [Vector3(-1.05, 1.75, 0.08), Vector3(1.05, 1.75, 0.08)], 0.055, 6)
	Craft.tube(rack, dark, [Vector3(-1.0, 0.45, -0.12), Vector3(1.0, 0.45, -0.12)], 0.05, 6)
	Craft.block(rack, hide, Vector3(1.45, 1.1, 0.05), Vector3(0, 1.1, 0.0), Vector3(6, 0, 0), 0.02)
	_solid(p, Vector3(2.1, 0, -1.3), 0.75)

	# Alvo de palha em tripé com três flechas cravadas!
	var tgt := Craft.node(craft, Vector3(-2.2, 0, 1.9), 0.8)
	Craft.tube(tgt, wood, [Vector3(-0.45, 0, 0.2), Vector3(0, 1.65, 0)], 0.05, 6)
	Craft.tube(tgt, wood, [Vector3(0.45, 0, 0.2), Vector3(0, 1.65, 0)], 0.05, 6)
	Craft.tube(tgt, wood, [Vector3(0, 0, -0.65), Vector3(0, 1.65, 0)], 0.05, 6)
	var disc := Craft.lathe(tgt, straw, [Vector2(0.0, -0.12), Vector2(0.58, -0.12), Vector2(0.58, 0.12), Vector2(0.0, 0.12)], Vector3(0, 1.05, 0.12), 16)
	disc.rotation.x = PI * 0.5
	var ring := Craft.lathe(tgt, Craft.mat("", "#c24034"), [Vector2(0.0, 0.12), Vector2(0.24, 0.12), Vector2(0.24, 0.145), Vector2(0.0, 0.145)], Vector3(0, 1.05, 0.12), 14)
	ring.rotation.x = PI * 0.5
	for arr: Vector2 in [Vector2(0.05, 0.06), Vector2(-0.18, 0.14), Vector2(0.16, -0.18)]:
		Craft.tube(tgt, dark, [Vector3(arr.x, 1.05 + arr.y, 0.18), Vector3(arr.x + 0.05, 1.12 + arr.y, 0.65)], 0.015, 4)
	_solid(p, Vector3(-2.2, 0, 1.9), 0.55)

	# Fogueira acesa no centro com banco de tronco.
	for i in 8:
		var a := TAU * float(i) / 8.0
		Craft.ball(craft, Craft.mat("stone", "#78756e"), Vector3(0.4 + cos(a) * 0.65, 0.08, 0.8 + sin(a) * 0.65), 0.15)
	Craft.ball(craft, Craft.mat("glow", "#ff9638", 2.2), Vector3(0.4, 0.26, 0.8), 0.22, Vector3(1.0, 1.4, 1.0))
	Craft.tube(craft, wood, [Vector3(1.5, 0.2, 2.0), Vector3(2.8, 0.2, 0.7)], 0.2, 7)
	Craft.bake(craft)
	_glb(p, "survival-kit/resource-wood.glb", Vector3(0.4, 0, -1.9), 1.0, 0.3)
	var light := OmniLight3D.new()
	light.position = Vector3(0.4, 0.9, 0.8)
	light.light_color = Color("#ffae5a")
	light.light_energy = 1.2
	light.omni_range = 6.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 34.0
	light.distance_fade_length = 12.0
	p.add_child(light)


## Arco de pedra antiga coberto de musgo com pedestal rúnico no centro.
func _mossy_arch(p: Node3D) -> void:
	var craft := Craft.node(p)
	var stones := [Craft.mat("stone", "#7f827c"), Craft.mat("stone", "#6b6e6a"), Craft.mat("stone", "#91938b")]
	var moss := Craft.mat("", "#587d38")
	var glow := Craft.mat("glow", "#6fe6c8", 1.8)

	# Dois pilares grossos e aduelas formando um arco antigo.
	for side: float in [-1.0, 1.0]:
		for row in 4:
			Craft.block(craft, stones[(row + (0 if side < 0 else 1)) % 3], Vector3(1.05, 0.65, 1.05),
				Vector3(side * 1.95, 0.34 + float(row) * 0.64, 0), Vector3(0, _rng.randf_range(-3, 3), 0), 0.09)
		Craft.block(craft, moss, Vector3(1.08, 0.14, 1.08), Vector3(side * 1.95, 2.65, 0), Vector3.ZERO, 0.04)
		_solid(p, Vector3(side * 1.95, 0, 0), 0.65)
	for i in 7:
		var a := lerpf(0.15, PI - 0.15, float(i) / 6.0)
		Craft.block(craft, stones[i % 3], Vector3(0.68, 0.62, 0.96),
			Vector3(cos(a) * 1.85, 2.55 + sin(a) * 1.55, 0), Vector3(0, 0, rad_to_deg(a)), 0.07)

	# Pedestal central com pedra rúnica brilhante e lajes no chão.
	Craft.block(craft, stones[1], Vector3(1.1, 0.45, 1.1), Vector3(0, 0.22, 0.15), Vector3(0, 15, 0), 0.06)
	Craft.lathe(craft, glow, [Vector2(0.0, 0.42), Vector2(0.24, 0.55), Vector2(0.18, 1.15), Vector2(0.0, 1.45)], Vector3(0, 0, 0.15), 6)
	_solid(p, Vector3(0, 0, 0.15), 0.6)
	for i in 6:
		var a := TAU * float(i) / 6.0
		Craft.lathe(craft, stones[i % 3], [Vector2(0.0, -0.1), Vector2(0.62, -0.1), Vector2(0.58, 0.06), Vector2(0.0, 0.07)],
			Vector3(cos(a) * 2.7, 0.0, sin(a) * 2.2), 7)
	Craft.bake(craft)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 1.4, 0.3)
	light.light_color = Color("#7ff0d4")
	light.light_energy = 1.2
	light.omni_range = 6.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 34.0
	light.distance_fade_length = 12.0
	p.add_child(light)


## Pátio submerso em ruínas: piso em xadrez, colunas partidas e fonte de pedra com água.
func _sunken_courtyard(p: Node3D) -> void:
	var craft := Craft.node(p)
	var pale := Craft.mat("stone", "#9c998f")
	var dark := Craft.mat("stone", "#75746e")
	var moss := Craft.mat("", "#5c7d3c")

	# Lajes de piso em tabuleiro com algumas peças faltando.
	for ix in range(-2, 3):
		for iz in range(-2, 3):
			if (ix + iz * 3) % 7 == 0 and abs(ix) + abs(iz) > 1:
				continue
			Craft.block(craft, pale if (ix + iz) % 2 == 0 else dark, Vector3(1.38, 0.12, 1.38),
				Vector3(float(ix) * 1.48, 0.05, float(iz) * 1.48), Vector3(0, _rng.randf_range(-2, 2), 0), 0.03)

	# Fonte circular musgosa no centro do pátio.
	Craft.lathe(craft, dark,
		[Vector2(0.0, 0.0), Vector2(1.55, 0.0), Vector2(1.5, 0.65), Vector2(1.3, 0.68), Vector2(1.25, 0.35), Vector2(0.0, 0.35)],
		Vector3.ZERO, 16)
	Craft.lathe(craft, Craft.mat("", "#357882"), [Vector2(0.0, 0.52), Vector2(1.28, 0.52), Vector2(1.28, 0.48)], Vector3.ZERO, 16)
	Craft.lathe(craft, pale, [Vector2(0.0, 0.35), Vector2(0.32, 0.35), Vector2(0.24, 1.15), Vector2(0.45, 1.28), Vector2(0.0, 1.32)], Vector3.ZERO, 12)
	_solid(p, Vector3.ZERO, 1.55)

	# Quatro colunas quebradas nos cantos (alturas diferentes).
	var cols := [[-3.1, -3.1, 3.1], [3.1, -3.1, 2.2], [-3.1, 3.1, 1.8], [3.1, 3.1, 2.7]]
	for c_spec: Array in cols:
		var at := Vector3(c_spec[0], 0, c_spec[1])
		var h: float = c_spec[2]
		Craft.block(craft, dark, Vector3(1.1, 0.35, 1.1), at + Vector3(0, 0.17, 0), Vector3.ZERO, 0.06)
		Craft.lathe(craft, pale, [Vector2(0.42, 0.32), Vector2(0.36, 0.5), Vector2(0.34, h - 0.15), Vector2(0.4, h), Vector2(0.0, h + 0.04)], at, 12)
		Craft.block(craft, moss, Vector3(0.6, 0.12, 0.6), at + Vector3(0, h + 0.06, 0), Vector3(0, 22, 0), 0.04)
		_solid(p, at, 0.55)
	# Tambor de coluna tombado no chão.
	var fallen := Craft.lathe(craft, pale, [Vector2(0.0, -0.7), Vector2(0.34, -0.7), Vector2(0.34, 0.7), Vector2(0.0, 0.7)], Vector3(2.2, 0.34, 1.6), 12)
	fallen.rotation = Vector3(0.0, 0.6, PI * 0.5)
	Craft.bake(craft)


## Horta silvestre com pérgola de madeira, canteiros floridos e banco.
func _herb_garden(p: Node3D) -> void:
	var craft := Craft.node(p)
	var wood := Craft.mat("wood", "#7a5436")
	var dark := Craft.mat("wood", "#533722")
	var soil := Craft.mat("", "#4d3826")
	var leaf := Craft.mat("", "#4e8a3b")

	# Pérgola rústica de madeira no fundo do jardim.
	for x: float in [-2.2, 2.2]:
		for z: float in [-2.2, -0.6]:
			Craft.tube(craft, dark, [Vector3(x, 0, z), Vector3(x, 2.5, z)], 0.09, 7)
			_solid(p, Vector3(x, 0, z), 0.25)
	for z: float in [-2.2, -0.6]:
		Craft.block(craft, wood, Vector3(5.0, 0.14, 0.14), Vector3(0, 2.52, z), Vector3.ZERO, 0.02)
	for i in 6:
		Craft.block(craft, wood, Vector3(0.12, 0.12, 2.2), Vector3(-2.1 + float(i) * 0.84, 2.64, -1.4), Vector3.ZERO, 0.02)
	# Trepadeira e flores sobre a pérgola.
	for i in 8:
		var vx := -1.8 + float(i) * 0.52
		Craft.ball(craft, leaf, Vector3(vx, 2.75, -1.4 + sin(float(i) * 1.4) * 0.55), 0.32, Vector3(1.2, 0.45, 1.1))
		if i % 2 == 0:
			Craft.ball(craft, Craft.mat("", ["#e8c84a", "#c87ae0", "#f08a9c"][i % 3]), Vector3(vx, 2.88, -1.4), 0.14)

	# Quatro canteiros elevados de madeira com ervas e flores coloridas.
	var beds := [[-1.6, 1.3, "#b78be0"], [1.6, 1.3, "#f3d262"], [-1.6, 2.8, "#6fa8ec"], [1.6, 2.8, "#f07c62"]]
	for b: Array in beds:
		var at := Vector3(b[0], 0, b[1])
		Craft.block(craft, wood, Vector3(2.1, 0.36, 1.05), at + Vector3(0, 0.18, 0), Vector3.ZERO, 0.03)
		Craft.block(craft, soil, Vector3(1.9, 0.08, 0.86), at + Vector3(0, 0.35, 0), Vector3.ZERO, 0.01)
		for k in 5:
			var fx := at.x - 0.72 + float(k) * 0.36
			Craft.ball(craft, leaf, Vector3(fx, 0.48, at.z + sin(float(k) * 2.0) * 0.16), 0.18, Vector3(1.0, 0.8, 1.0))
			Craft.ball(craft, Craft.mat("", b[2]), Vector3(fx, 0.62, at.z + sin(float(k) * 2.0) * 0.16), 0.1)
		_solid(p, at, 0.7)

	# Banco de madeira sob a pérgola e barril de água ao lado.
	Craft.block(craft, wood, Vector3(2.0, 0.1, 0.52), Vector3(0, 0.48, -1.4), Vector3.ZERO, 0.02)
	for lx: float in [-0.75, 0.75]:
		Craft.block(craft, dark, Vector3(0.12, 0.48, 0.44), Vector3(lx, 0.24, -1.4))
	Craft.barrel(craft, Vector3(2.9, 0, -1.4), 0.9)
	_solid(p, Vector3(2.9, 0, -1.4), 0.45)
	Craft.bake(craft)


## Pouso de viajantes: pavilhão coberto de madeira com bancos, fogueira e mourão.
func _traveler_rest(p: Node3D) -> void:
	var craft := Craft.node(p)
	var wood := Craft.mat("wood", "#7c5538")
	var dark := Craft.mat("wood", "#4e3320")
	var roof := Craft.mat("wood", "#944835")
	var stone := Craft.mat("stone", "#86827a")

	# Quatro pilares e telhado de duas águas aberto nas laterais (não esconde o herói).
	for x: float in [-1.9, 1.9]:
		for z: float in [-1.4, 1.4]:
			Craft.block(craft, stone, Vector3(0.45, 0.34, 0.45), Vector3(x, 0.17, z), Vector3.ZERO, 0.04)
			Craft.tube(craft, dark, [Vector3(x, 0.3, z), Vector3(x, 2.75, z)], 0.11, 7)
			_solid(p, Vector3(x, 0, z), 0.3)
	Craft.block(craft, roof, Vector3(4.6, 0.14, 2.15), Vector3(0, 3.15, -0.82), Vector3(-24, 0, 0), 0.03)
	Craft.block(craft, roof, Vector3(4.6, 0.14, 2.15), Vector3(0, 3.15, 0.82), Vector3(24, 0, 0), 0.03)
	Craft.block(craft, dark, Vector3(4.7, 0.18, 0.2), Vector3(0, 3.6, 0), Vector3.ZERO, 0.02)
	# Mesa e dois bancos sob o telhado.
	Craft.block(craft, wood, Vector3(2.1, 0.1, 1.0), Vector3(0, 0.78, 0), Vector3.ZERO, 0.02)
	for lx: float in [-0.8, 0.8]:
		Craft.block(craft, dark, Vector3(0.14, 0.78, 0.8), Vector3(lx, 0.39, 0))
	for bz: float in [-0.92, 0.92]:
		Craft.block(craft, wood, Vector3(2.0, 0.08, 0.38), Vector3(0, 0.44, bz), Vector3.ZERO, 0.02)
	_solid(p, Vector3.ZERO, 1.15)
	# Barril de água e poste de amarrar cavalo.
	Craft.barrel(craft, Vector3(-2.8, 0, 1.4), 0.92)
	_solid(p, Vector3(-2.8, 0, 1.4), 0.48)
	for hx: float in [2.6, 4.1]:
		Craft.tube(craft, dark, [Vector3(hx, 0, 1.2), Vector3(hx, 1.15, 1.2)], 0.07, 6)
	Craft.tube(craft, wood, [Vector3(2.45, 1.05, 1.2), Vector3(4.25, 1.05, 1.2)], 0.055, 6)
	Craft.lamp_post(craft, Vector3(2.5, 0, -1.6), Vector3.ZERO)
	Craft.bake(craft)


## Carvoaria / acampamento lenhador: forno de barro em cúpula, cavalete de tábuas e toras.
func _lumber_camp(p: Node3D) -> void:
	var craft := Craft.node(p)
	var brick := Craft.mat("stone", "#8f5640")
	var dark := Craft.mat("stone", "#524c48")
	var wood := Craft.mat("wood", "#7a5436")
	var plank := Craft.mat("wood", "#b38452")

	# Forno de carvão em cúpula de tijolo com boca acesa.
	var kiln := Vector3(-1.8, 0, -1.2)
	Craft.lathe(craft, brick, [
		Vector2(0.0, 0.0), Vector2(1.45, 0.0), Vector2(1.42, 0.7), Vector2(1.15, 1.45),
		Vector2(0.62, 1.95), Vector2(0.32, 2.2), Vector2(0.32, 2.45), Vector2(0.0, 2.45),
	], kiln, 14)
	Craft.block(craft, dark, Vector3(0.75, 0.75, 0.45), kiln + Vector3(0, 0.38, 1.28), Vector3.ZERO, 0.04)
	Craft.ball(craft, Craft.mat("glow", "#ff7228", 2.0), kiln + Vector3(0, 0.34, 1.44), 0.22)
	_solid(p, kiln, 1.45)

	# Cavalete de serraria com tábuas frescas e pilhas de toras.
	var saw := Craft.node(craft, Vector3(1.8, 0, -0.5), 0.25)
	for sx: float in [-0.95, 0.95]:
		Craft.tube(saw, wood, [Vector3(sx, 0, -0.45), Vector3(sx, 0.85, 0.0)], 0.06, 6)
		Craft.tube(saw, wood, [Vector3(sx, 0, 0.45), Vector3(sx, 0.85, 0.0)], 0.06, 6)
	Craft.block(saw, plank, Vector3(2.6, 0.09, 0.38), Vector3(0, 0.88, 0), Vector3.ZERO, 0.015)
	Craft.block(saw, plank, Vector3(2.4, 0.09, 0.34), Vector3(0.08, 0.98, 0.06), Vector3(0, 4, 0), 0.015)
	_solid(p, Vector3(1.8, 0, -0.5), 0.95)

	# Pilha de toras ao lado.
	for row in 3:
		for col in (3 - row):
			var lx := 0.2 + (float(col) - float(2 - row) * 0.5) * 0.42
			var ly := 0.2 + float(row) * 0.36
			Craft.tube(craft, wood, [Vector3(lx, ly, 1.4), Vector3(lx, ly, 3.2)], 0.19, 7)
	_solid(p, Vector3(0.2, 0, 2.3), 0.95)
	Craft.lamp_post(craft, Vector3(-0.2, 0, -2.4), Vector3.ZERO)
	Craft.bake(craft)


## Marco de pedras empilhadas (cairn) de pastores com lanterna e banco de pedra.
func _stone_cairn(p: Node3D) -> void:
	var craft := Craft.node(p)
	var stones := [Craft.mat("stone", "#8e8b82"), Craft.mat("stone", "#78766f"), Craft.mat("stone", "#a39f93")]

	# Cairn principal central: 6 pedras achatadas empilhadas.
	var y := 0.0
	for i in 6:
		var r := lerpf(0.92, 0.26, float(i) / 5.0)
		var h := lerpf(0.38, 0.20, float(i) / 5.0)
		Craft.ball(craft, stones[i % 3], Vector3(sin(float(i) * 1.9) * 0.06, y + h * 0.5, cos(float(i) * 2.1) * 0.06), r, Vector3(1.0, h / r, 0.88))
		y += h * 0.82
	_solid(p, Vector3.ZERO, 0.9)

	# Dois cairns menores laterais e banco de pedra.
	for sp: Array in [[Vector3(-2.1, 0, 0.9), 0.65], [Vector3(2.2, 0, -0.8), 0.55]]:
		var at: Vector3 = sp[0]
		var sc: float = sp[1]
		var sy := 0.0
		for i in 4:
			var r := lerpf(0.6, 0.22, float(i) / 3.0) * sc
			var h := 0.24 * sc
			Craft.ball(craft, stones[(i + 1) % 3], at + Vector3(0, sy + h * 0.5, 0), r, Vector3(1.0, h / r, 0.92))
			sy += h * 0.82
		_solid(p, at, 0.5 * sc)
	Craft.block(craft, stones[0], Vector3(1.7, 0.42, 0.62), Vector3(0.6, 0.21, 2.2), Vector3(0, -18, 0), 0.08)
	_solid(p, Vector3(0.6, 0, 2.2), 0.7)
	Craft.lamp_post(craft, Vector3(-1.3, 0, -1.8), Vector3.ZERO)
	Craft.bake(craft)


# --- Helpers ----------------------------------------------------------------------

func _glb(p: Node3D, path: String, at: Vector3, size: float, yaw: float) -> Node3D:
	var scene := load(KIT + path) as PackedScene
	if scene == null:
		push_warning("Wild place model missing: " + path)
		var stand_in := Node3D.new()
		p.add_child(stand_in)
		return stand_in
	var model := scene.instantiate() as Node3D
	model.position = at
	# The Kenney kits are modelled at about a third of our scale.
	var kit_scale := 2.6 if path.begins_with("survival-kit") else (2.3 if path.begins_with("fantasy") else 1.0)
	model.scale = Vector3.ONE * size * kit_scale
	model.rotation.y = yaw
	p.add_child(model)
	return model


## A box collider fitted to everything a model draws, turned and scaled
## like the model (scale is baked into the box, never put on the shape).
func _solid_model(p: Node3D, model: Node3D) -> void:
	var bounds := _model_bounds(model, Transform3D.IDENTITY)
	if bounds.size == Vector3.ZERO:
		return
	var frame := p.transform * model.transform
	var shape := BoxShape3D.new()
	shape.size = (bounds.size * frame.basis.get_scale()).max(Vector3.ONE * 0.1)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = Transform3D(frame.basis.orthonormalized(), frame * bounds.get_center())
	_body.add_child(col)


static func _model_bounds(node: Node, frame: Transform3D) -> AABB:
	var bounds := AABB()
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		bounds = frame * (node as MeshInstance3D).mesh.get_aabb()
	for child in node.get_children():
		if child is Node3D:
			var sub := _model_bounds(child, frame * (child as Node3D).transform)
			if sub.size != Vector3.ZERO:
				bounds = sub if bounds.size == Vector3.ZERO else bounds.merge(sub)
	return bounds


func _solid(p: Node3D, local: Vector3, radius: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 1.8
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = p.transform * local + Vector3(0, 0.9, 0)
	_body.add_child(col)
