extends "res://scripts/world/far_place.gd"
## Bosque das Brumas: pinheiros gigantes, lajes sextavadas, tochas e duas pontes
## musgosas sobre a ravina. A segunda leva à ilhota do altar.

const MIST_SHADER = preload("res://shaders/far_mist.gdshader")
const TOP := 4.4
var _fog: Array[ShaderMaterial] = []


func _build() -> void:
	add_to_group("night_lights")
	_surface()
	await WorldBuild.breathe()
	_bridges()
	await WorldBuild.breathe()
	_gorge()
	await WorldBuild.breathe()
	_slabs()
	await WorldBuild.breathe()
	_altar()
	await WorldBuild.breathe()
	_fires()
	await WorldBuild.breathe()
	_roots()
	await WorldBuild.breathe()
	for sheet: Array in [[Vector3(-165, 1.5, -178), Vector2(30, 78), 0.55], [Vector3(-165, 2.9, -184), Vector2(34, 74), 0.40], [Vector3(-190, 5.2, -190), Vector2(34, 54), 0.26], [Vector3(-140, 5.2, -192), Vector2(30, 50), 0.24]]:
		_mist(sheet[0], sheet[1], sheet[2])
	_title(_g(-150, -156, 2.6), "Bosque das Brumas / Mistwood")
	await WorldBuild.breathe()


func set_night(amount: float) -> void:
	for m in _fog:
		m.set_shader_parameter("night", amount)


func _surface() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = FarMap.MIST_WATER * 2.0
	mesh.subdivide_width = 16
	mesh.subdivide_depth = 40
	var m := ShaderMaterial.new()
	m.shader = Water
	m.set_shader_parameter("water_center", FarMap.MIST)
	m.set_shader_parameter("water_radii", FarMap.MIST_WATER)
	m.set_shader_parameter("current", 0.9)
	m.set_shader_parameter("wave_height", 0.02)
	m.set_shader_parameter("shallow_color", Color("#1d5a50"))
	m.set_shader_parameter("deep_color", Color("#0d3b3e"))
	m.set_shader_parameter("sky_reflect_color", Color("#5f8f88"))
	m.set_shader_parameter("murk", 0.8)
	var mi := MeshInstance3D.new()
	mi.name = "MistStream"
	mi.mesh = mesh
	mi.material_override = m
	mi.position = Vector3(FarMap.MIST.x, 0.046, FarMap.MIST.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _mist(at: Vector3, size: Vector2, strength: float) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var m := ShaderMaterial.new()
	m.shader = MIST_SHADER
	m.set_shader_parameter("strength", strength)
	_fog.append(m)
	var mi := MeshInstance3D.new()
	mi.name = "Mist"
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _bridges() -> void:
	var root := _part("Bridges")
	_bridge(root, Vector3(-154.2, TOP, -169.5), Vector3(-175.8, TOP, -172.5), 3.4)
	_bridge(root, Vector3(-178.6, TOP, -195.0), Vector3(-167.6, TOP, -197.0), 2.9)
	Craft.bake(root)


## Ponte de tábuas gastas com tufos de musgo e escoras em mão-francesa.
func _bridge(root: Node3D, a: Vector3, b: Vector3, width: float) -> void:
	var run := b - a
	var length := run.length()
	var n := Craft.node(root, (a + b) * 0.5, atan2(run.x, run.z))
	var planks := [Craft.mat("wood", "#7a5a3c"), Craft.mat("wood", "#6b4d34"), Craft.mat("wood", "#86684a")]
	var beam := Craft.mat("wood", "#46331f")
	var moss := [Craft.mat("", "#7d9a33"), Craft.mat("", "#5f8330"), Craft.mat("", "#93aa3e")]
	var arch := func(z: float) -> float:
		return 0.10 + 0.34 * (1.0 - pow(z / (length * 0.5), 2.0))
	# Uma rampa em cada cabeceira, do chão até o alto do arco.
	for way: float in [-1.0, 1.0]:
		var span := length * 0.29
		var ramp := Craft.node(n, Vector3(0, 0.16, way * (length * 0.22 + span * 0.5)))
		ramp.rotation.x = way * atan2(0.42, span)
		Craft.solid(ramp, Vector3(0, -0.18, 0), Vector3(width, 0.36, span + 0.5))
	Craft.solid(n, Vector3(0, 0.18, 0), Vector3(width, 0.36, length * 0.46))
	var z := -length * 0.5
	while z < length * 0.5 - 0.1:
		var w := _rng.randf_range(0.42, 0.62)
		var at := Vector3(_rng.randf_range(-0.12, 0.12), float(arch.call(z + w * 0.5)), z + w * 0.5)
		var turn := Vector3(0, _rng.randf_range(-2.5, 2.5), _rng.randf_range(-1.2, 1.2))
		Craft.block(n, planks[_rng.randi() % 3], Vector3(width + snappedf(_rng.randf_range(-0.15, 0.45), 0.1), 0.13, snappedf(w - 0.05, 0.05)), at, turn, 0.03)
		for k in _rng.randi_range(0, 3):
			Craft.ball(n, moss[_rng.randi() % 3], at + Vector3(_rng.randf_range(-width, width) * 0.48, 0.06, 0), 0.24, Vector3(_rng.randf_range(0.7, 2.0), 0.22, _rng.randf_range(0.6, 1.0)))
		z += w
	for side: float in [-1.0, 1.0]:
		var x := side * width * 0.42
		var rail: Array = []
		for i in 11:
			var rz := lerpf(-length * 0.5, length * 0.5, i / 10.0)
			rail.append(Vector3(x, float(arch.call(rz)) - 0.24, rz))
		Craft.tube(n, beam, rail, 0.15, 6)
		for t: float in [-0.24, 0.24]:
			var foot := Vector3(x, -TOP - 0.2, length * t)
			var head := Vector3(x, float(arch.call(length * t)) - 0.25, length * t)
			Craft.tube(n, beam, [foot, head], 0.17, 7)
			for way: float in [-1.0, 1.0]:
				Craft.tube(n, beam, [head - Vector3(0, 1.7, 0), head + Vector3(0, 0.05, way * 1.8)], 0.11, 6)
	for t: float in [-0.24, 0.24]:
		Craft.block(n, beam, Vector3(width + 0.2, 0.24, 0.26), Vector3(0, -1.8, length * t), Vector3.ZERO, 0.04)


## Lajes sextavadas, algumas com moldura de madeira.
func _slabs() -> void:
	var root := _part("Slabs")
	var sand := ["#b5a781", "#a59872", "#c0b48e"]
	for spot: Vector3 in FarMap.MIST_SLABS:
		var at := _g(spot.x, spot.y, 0.02)
		var hex := Craft.lathe(root, _stone(sand), [Vector2(0.0, -0.4), Vector2(1.72, -0.4), Vector2(1.72, 0.05), Vector2(1.62, 0.12), Vector2(0.0, 0.13)], at, 6)
		hex.rotation.y = PI / 6.0
		_mound(at, 2.1, 1.6, 0.12)
		for k in 5:   # manchas de musgo sobre a pedra
			var off := Vector3(_rng.randf_range(-1.1, 1.1), 0.12, _rng.randf_range(-1.1, 1.1))
			Craft.ball(root, Craft.mat("", ["#7d9a33", "#5f8330"][k % 2]), at + off, 0.3, Vector3(_rng.randf_range(0.7, 1.7), 0.1, _rng.randf_range(0.5, 1.2)))
		if spot.z > 0.5:
			for i in 6:
				var a := TAU * i / 6.0 + PI / 6.0
				Craft.block(root, Craft.mat("wood", "#7a5232"), Vector3(1.95, 0.24, 0.24), at + Vector3(sin(a) * 1.62, 0.1, cos(a) * 1.62), Vector3(0, rad_to_deg(a), 0), 0.04)
	Craft.bake(root)


## Pedras com musgo descendo pelos dois paredões e no leito.
func _gorge() -> void:
	var kinds: Array = [[], [], []]
	for i in 150:
		var z := _rng.randf_range(-212.0, -150.0)
		var side := -1.0 if i % 2 else 1.0
		var down := _rng.randf()
		var x := FarMap.ravine_x(z) + side * (FarMap.ravine_half(z) + lerpf(3.3, -0.6, down))
		if Vector2(x, z).distance_to(FarMap.ISLET) < 6.0 or absf(z + 171.0 + (x + 165.0) * -0.14) < 2.6 and down < 0.35 or absf(z + 196.0) < 2.4 and side < 0.0 and down < 0.35:
			continue
		var size := _rng.randf_range(0.7, 1.7)
		var frame := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * _rng.randf_range(0.8, 1.3), size))
		kinds[i % 3].append(Transform3D(frame, _g(x, z, -0.45 * size)))
	for k in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Stylized.rock(k, Vector3(1.9, 1.5, 1.6), false, [Color("#6c7a63"), Color("#7f8d5c"), Color("#6a7272")][k])
		mm.instance_count = kinds[k].size()
		for i in kinds[k].size():
			mm.set_instance_transform(i, kinds[k][i])
		var inst := MultiMeshInstance3D.new()
		inst.name = "GorgeRocks%d" % k
		inst.multimesh = mm
		add_child(inst)


func _altar() -> void:
	var root := _part("Altar")
	var c := FarMap.ISLET
	for i in 14:   # paredão de blocos em volta da ilhota
		var a := TAU * i / 14.0
		for row in 4:
			Craft.block(root, _stone(["#6f6e5f", "#5f5f54", "#7d7b6a"]), Vector3(1.75, 1.15, 0.9), Vector3(c.x + sin(a) * 4.0, 3.75 - row * 1.12, c.y + cos(a) * 4.0), Vector3(0, rad_to_deg(a) + _rng.randf_range(-5, 5), _rng.randf_range(-3, 3)), 0.13)
	var hex := Craft.lathe(root, Craft.mat("stone", "#a99c78"), [Vector2(0.0, 0.0), Vector2(2.5, 0.0), Vector2(2.5, 0.14), Vector2(2.35, 0.2), Vector2(0.0, 0.2)], Vector3(c.x, TOP, c.y), 6)
	hex.rotation.y = PI / 6.0
	_mound(Vector3(c.x, TOP, c.y), 2.9, 2.3, 0.19)
	for a: float in [4.0, 4.8, 5.6]:   # menires rúnicos ao fundo
		var at := Vector3(c.x + cos(a) * 3.0, TOP, c.y + sin(a) * 3.0)
		Craft.block(root, Craft.mat("stone", "#6b6d62"), Vector3(0.85, 2.3, 0.55), at + Vector3(0, 1.0, 0), Vector3(_rng.randf_range(-4, 4), 90.0 - rad_to_deg(a), _rng.randf_range(-5, 5)), 0.14)
		Craft.block(root, Craft.mat("glow", "#8ff0c8", 1.3), Vector3(0.1, 0.9, 0.62), at + Vector3(0, 1.2, 0), Vector3(0, 90.0 - rad_to_deg(a), 0), 0.02)
		Craft.solid(root, at + Vector3(0, 1.0, 0), Vector3(0.8, 2.0, 0.8))
	Craft.bake(root)
	_glow(Vector3(c.x, TOP + 1.8, c.y + 0.5), "#9df5cf", 1.5, 6.0)
	_chest("MistwoodCache", Vector3(c.x - 0.4, TOP + 0.2, c.y - 0.6), 0.6, 14, "Abrir o baú do altar · 14 essências / Open the altar chest · 14 essence")


func _fires() -> void:
	var root := _part("Torches")
	for at: Vector2 in [Vector2(-155.2, -161.0), Vector2(-153.6, -175.6), Vector2(-177.6, -168.2), Vector2(-178.2, -198.6), Vector2(-184.6, -186.4)]:
		_torch(root, _g(at.x, at.y), 1.4)
	for at: Vector2 in [Vector2(-148, -161.5), Vector2(-155, -167.0), Vector2(-146.8, -176), Vector2(-176.4, -175.4), Vector2(-185.6, -181.5), Vector2(-178.6, -183.8), Vector2(-184.4, -198.0), Vector2(-163.2, -194.4), Vector2(-162.4, -198.8)]:
		_candles(root, _g(at.x, at.y), 5)
	Craft.bake(root)


## Raízes que descem pela beira da ravina e cogumelos vermelhos grandes.
func _roots() -> void:
	var root := _part("Roots")
	var bark := Craft.mat("wood", "#5a3f2a")
	for spot: Array in [[-157.6, -180.0, -1.0], [-158.4, -188.0, -1.0], [-172.6, -166.0, 1.0], [-172.4, -183.0, 1.0], [-157.4, -162.5, -1.0]]:
		for i in 4:
			var z := float(spot[1]) + (i - 1.5) * 0.9
			var path: Array = []
			for k in 9:
				var t := k / 8.0
				var x := float(spot[0]) + float(spot[2]) * (-1.6 + t * 5.0)
				path.append(_g(x, z + sin(t * 5.0 + i) * 0.5, 0.12 - t * 0.1))
			Craft.tube(root, bark, path, [0.26, 0.25, 0.23, 0.2, 0.18, 0.15, 0.12, 0.09, 0.04], 7)
	for at: Vector2 in [Vector2(-156.4, -165.0), Vector2(-146.2, -164.2), Vector2(-185.4, -174.6), Vector2(-178.4, -188.8)]:
		var p := _g(at.x, at.y)
		Craft.lathe(root, Craft.mat("", "#e6dac0"), [Vector2(0.0, 0.0), Vector2(0.13, 0.0), Vector2(0.1, 0.4), Vector2(0.0, 0.4)], p, 9)
		Craft.lathe(root, Craft.mat("", "#bf3426"), [Vector2(0.0, 0.34), Vector2(0.4, 0.34), Vector2(0.36, 0.5), Vector2(0.2, 0.62), Vector2(0.0, 0.67)], p, 12)
		for i in 5:
			Craft.ball(root, Craft.mat("", "#f3ead6"), p + Vector3(cos(i * 1.3) * 0.25, 0.56, sin(i * 1.3) * 0.25), 0.045)
	Craft.bake(root)
