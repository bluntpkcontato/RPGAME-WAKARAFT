extends "res://scripts/world/far_place.gd"
## Moinho dos Ventos: aldeia de enxaimel em volta do chafariz, com o moinho de velas
## de lona girando ao fundo, bandeirinhas entre os telhados e um cais na lagoa.

const Y := 0.5
var _sails: Node3D


func _build() -> void:
	_floor()
	await WorldBuild.breathe()
	_pond()
	await WorldBuild.breathe()
	_homes()
	await WorldBuild.breathe()
	_windmill(Vector3(-200.0, Y, 190.5))
	await WorldBuild.breathe()
	_square_life()
	await WorldBuild.breathe()
	_folk()
	await WorldBuild.breathe()
	_title(Vector3(-168.5, 3.2, 203.6), "Moinho dos Ventos / Windmill Hamlet")
	await WorldBuild.breathe()


func _floor() -> void:
	var at := func(x: float, z: float) -> Vector3: return Vector3(x, 0, z)
	Paving.build(self, [
		[PackedVector3Array([at.call(-188, 206), at.call(-179, 207), at.call(-170, 207)]), 1.5],
		[PackedVector3Array([at.call(-188, 206), at.call(-190, 198), at.call(-196, 194.5)]), 1.3],
		[PackedVector3Array([at.call(-188, 206), at.call(-184, 199), at.call(-184, 195)]), 1.2],
		[PackedVector3Array([at.call(-188, 206), at.call(-198, 208)]), 1.2],
		[PackedVector3Array([at.call(-188, 206), at.call(-196, 216), at.call(-198, 217)]), 1.1],
		[PackedVector3Array([at.call(-184, 208), at.call(-177, 212.5)]), 1.2],
	], [[Vector3(-188, 0, 206), 6.6]], Vector3(-188, 0, 206), 6.6, func(x: float, z: float) -> float: return WorldTerrain.height_at(x, z) + 0.05)


func _pond() -> void:
	var c := FarMap.MILL_POND
	var mesh := PlaneMesh.new()
	mesh.size = FarMap.MILL_POND_R * 2.0
	mesh.subdivide_width = 24
	mesh.subdivide_depth = 20
	var m := ShaderMaterial.new()
	m.shader = Water
	m.set_shader_parameter("water_center", c)
	m.set_shader_parameter("water_radii", FarMap.MILL_POND_R)
	m.set_shader_parameter("current", 0.3)
	m.set_shader_parameter("wave_height", 0.025)
	var mi := MeshInstance3D.new()
	mi.name = "MillPond"
	mi.mesh = mesh
	mi.material_override = m
	mi.position = Vector3(c.x, 0.046, c.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var root := _part("Dock")
	_deck(root, Vector3(c.x, 0.0, 217.6), 2.8, 10.6, false)
	for side: float in [-1.0, 1.0]:
		var tops: Array[Vector3] = []
		for z: float in [214.6, 217.4, 220.2, 222.8]:
			_pile(root, Craft.mat("wood", "#6b4c33"), Vector3(c.x + side * 1.45, 0, z), 1.35)
			tops.append(Vector3(c.x + side * 1.45, 1.22, z))
		_rope_rail(root, tops)
	Craft.lamp_post(root, Vector3(c.x + 1.2, DECK_Y, 222.3), Vector3(c.x, 0, 222.3))
	for i in 20:   # seixos na margem
		var a := TAU * i / 20.0
		var p := Vector2(cos(a), sin(a)) * FarMap.MILL_POND_R * 1.06 + c
		if absf(p.x - c.x) > 2.4 or p.y > c.y:
			_rock(root, Vector3(p.x, -0.12, p.y), _rng.randf_range(0.22, 0.5))
	Craft.bake(root)
	_boat(Vector3(-180.2, 0.05, 222.6), 0.7, 3.6, "#8a6a46", "#4a78a8", "row")


func _homes() -> void:
	if not available():
		return
	_house(Vector3(-189.0, Y, 191.5), 4, 3, 0.0, "plaster", 2, "Estalagem")
	_house(Vector3(-180.0, Y, 191.5), 3, 3, 0.0, "plaster", 1, "Padaria")
	_house(Vector3(-171.5, Y, 197.5), 3, 2, -PI * 0.5, "brick", 1, "Moageiro")
	_house(Vector3(-205.0, Y, 203.0), 3, 3, PI * 0.5, "plaster", 2, "Tecelã")
	_house(Vector3(-204.5, Y, 212.5), 3, 2, PI * 0.5, "brick", 1, "Pastor")
	_house(Vector3(-198.5, Y, 222.5), 3, 3, PI, "plaster", 1, "Celeiro")
	_tint_roof("Padaria", Color("#5a7fae"))
	_tint_roof("Tecelã", Color("#5a7fae"))


## Torre de pedra caiada com galeria de madeira e oito velas triangulares.
func _windmill(at: Vector3) -> void:
	var n := _part("Windmill")
	n.position = at
	var lime := Craft.mat("stone", "#c6b896")
	var dark := Craft.mat("wood", "#5a3e28")
	var plank := Craft.mat("wood", "#94693f")
	Craft.lathe(n, Craft.mat("stone", "#857c6b"), [Vector2(0.0, -0.4), Vector2(3.5, -0.4), Vector2(3.4, 0.9), Vector2(3.1, 1.1), Vector2(0.0, 1.1)], Vector3.ZERO, 16)
	Craft.lathe(n, lime, [Vector2(2.95, 1.0), Vector2(2.6, 3.4), Vector2(2.2, 6.4), Vector2(2.05, 8.8)], Vector3.ZERO, 20)
	for i in 10:   # montantes do enxaimel
		var a := TAU * i / 10.0
		var d := Vector3(cos(a), 0, sin(a))
		Craft.tube(n, dark, [d * 2.98 + Vector3(0, 1.0, 0), d * 2.24 + Vector3(0, 6.4, 0), d * 2.1 + Vector3(0, 8.8, 0)], 0.10, 5)
	for ring: Vector2 in [Vector2(2.68, 3.2), Vector2(2.27, 6.3)]:
		Craft.tube(n, dark, Craft.circle_points(Vector3(0, ring.y, 0), ring.x, 0.0, TAU, 20), 0.11, 5)
	# Galeria: assoalho, mãos-francesas e guarda-corpo.
	for i in 24:
		var a := TAU * i / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		Craft.block(n, plank, Vector3(1.5, 0.1, 0.86), d * 3.0 + Vector3(0, 6.5, 0), Vector3(0, -rad_to_deg(a), 0), 0.02)
		if i % 2 == 0:
			Craft.tube(n, dark, [d * 2.3 + Vector3(0, 5.2, 0), d * 3.6 + Vector3(0, 6.42, 0)], 0.075, 5)
			Craft.tube(n, dark, [d * 3.66 + Vector3(0, 6.5, 0), d * 3.72 + Vector3(0, 7.45, 0)], 0.055, 5)
	for y: float in [6.98, 7.45]:
		Craft.tube(n, plank, Craft.circle_points(Vector3(0, y, 0), 3.7, 0.0, TAU, 24), 0.045, 5)
	# Capuz de madeira com telhas azuladas.
	Craft.lathe(n, plank, [Vector2(2.05, 8.8), Vector2(2.35, 8.85), Vector2(2.3, 10.2)], Vector3.ZERO, 12)
	for k in 5:
		var r := 2.75 - k * 0.55
		Craft.lathe(n, Craft.mat("stone", ["#4c6479", "#5b7489"][k % 2]), [Vector2(r, 10.1 + k * 0.52), Vector2(r - 0.1, 10.2 + k * 0.52), Vector2(maxf(r - 0.75, 0.0), 10.78 + k * 0.52)], Vector3.ZERO, 14)
	# Porta e janelas para o lado da câmera.
	for w: Array in [[0.785, 1.95, 1.15, 1.95, 2.95, "wood", "#54361f"], [0.785, 4.7, 0.7, 0.9, 2.5, "glow", "#ffd48a"], [1.75, 3.9, 0.6, 0.8, 2.62, "glow", "#ffd48a"], [-0.2, 4.2, 0.6, 0.8, 2.58, "glow", "#ffd48a"]]:
		var d := Vector3(cos(w[0]), 0, sin(w[0]))
		var yaw := 90.0 - rad_to_deg(w[0])
		Craft.block(n, dark, Vector3(float(w[2]) + 0.28, float(w[3]) + 0.28, 0.24), d * (float(w[4]) - 0.04) + Vector3(0, w[1], 0), Vector3(0, yaw, 0), 0.04)
		Craft.block(n, Craft.mat(w[5], w[6], 0.7) if w[5] == "glow" else Craft.mat(w[5], w[6]), Vector3(w[2], w[3], 0.3), d * float(w[4]) + Vector3(0, w[1], 0), Vector3(0, yaw, 0), 0.03)
	Craft.solid(n, Vector3(0, 3, 0), Vector3(5.0, 7, 5.0))
	_ivy(n, [[Vector3(-0.4, 3.0, 2.85), Vector3(-0.1, 0, 1), 0.9, 1.9], [Vector3(2.9, 2.2, -0.4), Vector3(1, 0, 0), 0.9, 1.2]], 34.0)
	# Rotor: eixo a 45 graus, de frente para a câmera.
	var facing := Vector3(1, 0, 1).normalized()
	Craft.tube(n, dark, [Vector3(0, 9.6, 0), facing * 3.7 + Vector3(0, 9.9, 0)], 0.24, 8)
	_sails = Craft.node(n, facing * 3.55 + Vector3(0, 9.9, 0), PI * 0.25)
	_sails.name = "Sails"
	_sails.set_meta("live", true)
	Craft.ball(_sails, dark, Vector3.ZERO, 0.46, Vector3(1, 1, 0.8))
	var lona := Craft.mat("cloth", "#e6d8b6")
	var tips: Array = []
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), sin(a), 0)
		var side := Vector3(-sin(a), cos(a), 0)
		tips.append(d * 5.9)
		Craft.tube(_sails, plank, [Vector3.ZERO, d * 6.1], [0.1, 0.055], 6)
		var rows: Array = []
		for j in 9:
			var t := j / 8.0
			var line: Array = []
			for k in 7:
				var u := k / 6.0
				line.append(d * lerpf(1.1, 5.7, t) + side * u * (0.35 + 2.05 * t) + Vector3(0, 0, 0.12 + sin(u * PI) * sin(t * PI * 0.9) * 0.42 - u * 0.35))
			rows.append(line)
		Craft.cloth(_sails, lona, rows)
		Craft.tube(_sails, Craft.mat("cloth", "#a89066"), [d * 5.7 + Vector3(0, 0, 0.1), d * 5.7 + side * 2.4 - Vector3(0, 0, 0.2)], 0.035, 4)
	for i in 8:
		Craft.tube(_sails, Craft.mat("cloth", "#a89066"), [tips[i], tips[(i + 1) % 8]], 0.022, 4)
		Craft.tube(_sails, Craft.mat("cloth", "#a89066"), [tips[i], Vector3(0, 0, 1.0)], 0.018, 4)
	Craft.bake(_sails)
	Craft.bake(n)


func _square_life() -> void:
	Craft.bake(Craft.fountain(self, Vector3(-188, Y + 0.03, 206)))
	var root := _part("SquareProps")
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		var at := Vector3(-188 + cos(a) * 6.0, Y + 0.04, 206 + sin(a) * 6.0)
		Craft.lamp_post(root, at, Vector3(-188, 0, 206))
	for spot: Vector3 in [Vector3(-193.6, Y, 195.6), Vector3(-194.4, Y, 196.0), Vector3(-200.8, Y, 200.2), Vector3(-176.4, Y, 195.4), Vector3(-200.4, Y, 215.2)]:
		Craft.barrel(root, spot)
		Craft.solid(root, spot + Vector3(0, 0.46, 0), Vector3(0.75, 0.92, 0.75))
	for spot: Vector3 in [Vector3(-196.2, Y, 193.6), Vector3(-196.9, Y, 194.4), Vector3(-195.6, Y, 194.7), Vector3(-184.4, Y, 195.2), Vector3(-196.4, Y, 219.0), Vector3(-196.0, Y, 219.9)]:
		Craft.sack(root, spot, 1.15)
	for spot: Array in [[Vector3(-174.9, Y, 201.6), 0.3, 0.95], [Vector3(-174.7, Y, 202.7), 0.9, 0.8], [Vector3(-199.8, Y, 201.4), 0.2, 0.8]]:
		_crate(root, spot[0], spot[1], spot[2])
	_cart(root, Vector3(-181.6, Y, 199.6), 0.7)
	var blue := ["#4f86c6", "#e8eef2"]
	_pennants(root, Vector3(-185.2, 5.2, 194.7), Vector3(-174.0, 3.6, 198.0), blue, 0.6)
	_pennants(root, Vector3(-192.8, 5.2, 194.7), Vector3(-201.8, 5.0, 202.0), blue, 0.6)
	_pennants(root, Vector3(-201.8, 5.0, 205.0), Vector3(-196.6, 3.4, 219.2), blue, 0.7)
	Craft.bake(root)
	for spot: Array in [[Vector3(-190.6, 5.7, 194.72), Vector3(1, 0, 0)], [Vector3(-187.2, 5.7, 194.72), Vector3(1, 0, 0)], [Vector3(-201.75, 5.5, 203.0), Vector3(0, 0, 1)]]:
		var top: Vector3 = spot[0]
		_ribbon([top, top - Vector3(0, 0.8, 0), top - Vector3(0, 1.6, 0), top - Vector3(0, 2.4, 0)], spot[1], 0.95, "#3f74c8", "#e8f0f6", 0.04)
	Craft.bake(Craft.stall(self, Vector3(-193.8, Y, 213.4), 0.5, "#b8452f", "food"))
	_canopy(self, Vector3(-181.6, Y, 212.0), -0.35, "#c2542f")


## Carroça de mão com feno.
func _cart(root: Node3D, at: Vector3, yaw: float) -> void:
	var n := Craft.node(root, at, yaw)
	var wood := Craft.mat("wood", "#8a5e38")
	Craft.block(n, wood, Vector3(1.3, 0.12, 2.0), Vector3(0, 0.72, 0))
	for x: float in [-0.65, 0.65]:
		Craft.block(n, wood, Vector3(0.08, 0.42, 2.0), Vector3(x, 0.95, 0), Vector3(0, 0, -signf(x) * 9.0))
		Craft.tube(n, wood, [Vector3(x * 0.8, 0.72, 0.9), Vector3(x * 0.8, 0.45, 2.3)], 0.045, 6)
		var wheel := Craft.node(n, Vector3(x * 1.25, 0.52, -0.1), PI * 0.5)
		Craft.tube(wheel, Craft.mat("wood", "#54361f"), Craft.circle_points(Vector3.ZERO, 0.5, 0.0, TAU, 18).map(func(p: Vector3) -> Vector3: return Vector3(p.x, p.z, 0)), 0.055, 6)
		for i in 4:
			var a := PI * i / 4.0
			Craft.tube(wheel, wood, [Vector3(cos(a), sin(a), 0) * 0.48, Vector3(cos(a), sin(a), 0) * -0.48], 0.03, 5)
	for i in 9:
		Craft.ball(n, Craft.mat("", ["#d8b84e", "#c4a33e"][i % 2]), Vector3(_rng.randf_range(-0.4, 0.4), 1.0 + _rng.randf() * 0.25, _rng.randf_range(-0.8, 0.8)), 0.34, Vector3(1.1, 0.7, 1.1))
	Craft.solid(n, Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 2.2))


func _folk() -> void:
	for spec: Array in [
		["Nina, padeira / Baker", [Vector3(-184.4, 0, 198.6), Vector3(-185.4, 0, 211.6), Vector3(-178.6, 0, 206.8)], "merchant", Color("#c9803f"), {"skin": "clara", "body_type": "feminino", "hair_color": "loiro", "feet": "sapatos"},
			"O Bento perdeu o trigo, a Alba perdeu o sono e o Zeca achou uma garrafa. Semana cheia para quem passa a vida abrindo massa. / Bento lost his wheat, Alba lost her sleep and Zeca found a bottle. Busy week for someone who rolls dough."],
	]:
		var who := Resident.new()
		who.name = "Mill" + str(spec[0]).get_slice(",", 0)
		who.display_name = spec[0]
		who.stops.append_array(spec[1])
		who.uniform = [spec[2], spec[3]]
		who.appearance = spec[4]
		who.story = spec[5]
		add_child(who)


func _process(delta: float) -> void:
	super(delta)
	if _sails != null:
		_sails.rotate_object_local(Vector3.BACK, -delta * (0.42 + 0.1 * sin(_far_clock * 0.3)))
