extends "res://scripts/world/far_place.gd"
## O Brejo: lâmina d'água turva, névoa rasteira, passarela de tábuas até a trilha da Toca,
## estiva de troncos na lama, bote afundado, estacas de um cais velho e fogos-fátuos à noite.
## Relevo e charcos em far_places.gd, plantas em wilds.gd (_scatter_swamp).

const WATER_SHADER = preload("res://shaders/swamp_water.gdshader")
const MIST_SHADER = preload("res://shaders/far_mist.gdshader")
const WISP_SHADER = preload("res://shaders/swamp_wisp.gdshader")
const WOODS := ["#5b4c39", "#4c4031", "#685843"]
const DECK := 0.20

var _night_mats: Array[ShaderMaterial] = []
var _wisp_lights: Array[OmniLight3D] = []
var _wisp_mesh: MultiMeshInstance3D
var _night := -1.0
var _croak := 3.0


func _build() -> void:
	add_to_group("night_lights")
	_surface()
	await WorldBuild.breathe()
	_boardwalk()
	await WorldBuild.breathe()
	_corduroy()
	await WorldBuild.breathe()
	_relics()
	await WorldBuild.breathe()
	var c := FarMap.SWAMP
	for sheet: Array in [[Vector3(c.x - 6, 0.55, c.y - 8), Vector2(46, 34), 0.24], [Vector3(c.x + 4, 0.75, c.y + 11), Vector2(50, 32), 0.22]]:
		_mist(sheet[0], sheet[1], sheet[2])
	_wisps()


func set_night(amount: float) -> void:
	if absf(amount - _night) < 0.004:
		return
	_night = amount
	for m in _night_mats:
		m.set_shader_parameter("night", amount)
	if _wisp_mesh != null:
		_wisp_mesh.visible = amount > 0.02
	for light in _wisp_lights:
		light.visible = amount > 0.05
		light.light_energy = 1.1 * amount


func _surface() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(66, 66)
	var m := ShaderMaterial.new()
	m.shader = WATER_SHADER
	m.render_priority = -50      # avisos de golpe no fundo do charco aparecem por cima da água
	var mi := MeshInstance3D.new()
	mi.name = "SwampWater"
	mi.mesh = mesh
	mi.material_override = m
	mi.position = Vector3(FarMap.SWAMP.x, WorldTerrain.WATER_SURFACE_Y, FarMap.SWAMP.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _mist(at: Vector3, size: Vector2, strength: float) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = size
	var m := ShaderMaterial.new()
	m.shader = MIST_SHADER
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("tone", Color("#a9b88f"))
	m.render_priority = -40
	_night_mats.append(m)
	var mi := MeshInstance3D.new()
	mi.name = "Mist"
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _wood() -> Material:
	return Craft.mat("wood", WOODS[_rng.randi() % WOODS.size()])


## Tábuas tortas sobre estacas; o tampo encontra o chão seco nas duas pontas, sem degrau.
func _boardwalk() -> void:
	var a: Vector2 = FarMap.SWAMP_WALK[0]
	var b: Vector2 = FarMap.SWAMP_WALK[1]
	var run := b - a
	var length := run.length()
	var root := _part("Boardwalk")
	var n := Craft.node(root, Vector3((a.x + b.x) * 0.5, 0, (a.y + b.y) * 0.5), atan2(run.x, run.y))
	Craft.solid(n, Vector3(0, DECK - 0.15, 0), Vector3(2.1, 0.30, length))
	var z := -length * 0.5
	while z < length * 0.5 - 0.1:
		var w := _rng.randf_range(0.26, 0.40)
		if _rng.randf() > 0.05:
			Craft.block(n, _wood(), Vector3(snappedf(_rng.randf_range(1.95, 2.45), 0.1), 0.09, snappedf(w, 0.05)), Vector3(_rng.randf_range(-0.12, 0.12), DECK - 0.045, z + w * 0.5), Vector3(0, _rng.randf_range(-5, 5), _rng.randf_range(-1.5, 1.5)), 0.02)
		z += w + 0.05
	for side: float in [-0.85, 0.85]:
		Craft.block(n, Craft.mat("wood", "#3d3327"), Vector3(0.16, 0.16, length - 0.6), Vector3(side, DECK - 0.17, 0), Vector3.ZERO, 0.03)
	var post := Craft.mat("wood", "#443929")
	var moss := [Craft.mat("", "#6d7d33"), Craft.mat("", "#566a2b")]
	for i in 5:
		var pz := lerpf(-length * 0.5 + 0.7, length * 0.5 - 0.7, i / 4.0)
		for side: float in [-1.15, 1.15]:
			var tall := _rng.randf_range(0.45, 0.95)
			if side > 0.0 and i in [0, 4]:
				tall = 2.05      # poste do lampião
			var lean := Vector3(_rng.randf_range(-0.07, 0.07), 0, _rng.randf_range(-0.07, 0.07))
			Craft.tube(n, post, [Vector3(side, -0.7, pz), Vector3(side, 0, pz) + lean * 0.4 + Vector3(0, tall * 0.5, 0), Vector3(side, tall, pz) + lean], [0.11, 0.10, 0.085], 7)
			Craft.ball(n, moss[i % 2], Vector3(side, tall, pz) + lean, 0.10, Vector3(1.0, 0.45, 1.0))
			if tall > 2.0:
				var tip := Vector3(side, tall - 0.12, pz) + lean
				Craft.tube(n, post, [tip, tip + Vector3(-0.28, 0.10, 0), tip + Vector3(-0.52, 0.06, 0)], 0.035, 5)
				Craft._lantern(n, tip + Vector3(-0.50, -0.16, 0), 8.0)
	Craft.bake(root)


## Troncos atravessados na trilha, meio enterrados na lama: a estiva de quem passa de carroça.
func _corduroy() -> void:
	var root := _part("Corduroy")
	for span: Array in [[Vector2(-93, 210.9), Vector2(-99, 212.6)], [Vector2(-111, 214.9), Vector2(-118, 215.9)], [Vector2(-103.3, 222), Vector2(-102.7, 230)], [Vector2(-112, 198), Vector2(-117, 195.5)]]:
		var a: Vector2 = span[0]
		var b: Vector2 = span[1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var walked := 0.0
		while walked < a.distance_to(b):
			var p := a + dir * walked
			var half := _rng.randf_range(0.95, 1.35)
			var skew := dir * _rng.randf_range(-0.12, 0.12)
			var l := p + side * half + skew
			var r := p - side * half - skew
			var thick := _rng.randf_range(0.085, 0.125)
			Craft.tube(root, _wood(), [_g(l.x, l.y, 0.005), _g(p.x, p.y, 0.02), _g(r.x, r.y, 0.005)], thick, 6)
			walked += _rng.randf_range(0.26, 0.55)
	Craft.bake(root)


## Bote que afundou de popa, estacas de um cais que já não existe, tocos e um aviso de caveira.
func _relics() -> void:
	var root := _part("Relics")
	var hull := Craft.node(root, Vector3(FarMap.SWAMP_BOAT.x, -0.12, FarMap.SWAMP_BOAT.y), 0.9)
	hull.rotation += Vector3(-0.13, 0, 0.20)
	var rows: Array = []
	for i in 9:
		var t := i / 8.0
		var z := lerpf(-1.55, 1.55, t)
		var half := 0.62 * pow(sin(PI * clampf(t * 0.86 + 0.13, 0.0, 1.0)), 0.6)
		var rise := 0.16 * pow(absf(t - 0.45) * 2.0, 2.0)
		rows.append([Vector3(-half, 0.46 + rise, z), Vector3(-half * 0.86, 0.18 + rise, z), Vector3(-half * 0.45, 0.02 + rise * 0.8, z), Vector3(0, -0.03 + rise * 0.7, z), Vector3(half * 0.45, 0.02 + rise * 0.8, z), Vector3(half * 0.86, 0.18 + rise, z), Vector3(half, 0.46 + rise, z)])
	Craft.cloth(hull, Craft.mat("solid", "#4f4334"), rows)
	for side: int in [0, 6]:
		Craft.tube(hull, Craft.mat("wood", "#6b5a43"), rows.map(func(r: Array) -> Vector3: return r[side]), 0.045, 5)
	for z: float in [-0.6, 0.45]:
		Craft.block(hull, Craft.mat("wood", "#5d4e3a"), Vector3(1.05, 0.05, 0.24), Vector3(0, 0.34, z), Vector3(0, 4, 0), 0.02)
	Craft.tube(hull, Craft.mat("wood", "#75634a"), [Vector3(0.3, 0.42, -0.9), Vector3(0.75, 0.62, 0.5), Vector3(1.0, 0.72, 1.4)], 0.028, 5)
	for i in 5:
		Craft.ball(hull, Craft.mat("", ["#6d7d33", "#566a2b"][i % 2]), Vector3([-0.55, 0.55, -0.45, 0.5, 0.1][i], 0.48, -1.0 + i * 0.5), 0.13, Vector3(1.0, 0.35, 1.7))
	Craft.solid(root, Vector3(FarMap.SWAMP_BOAT.x, 0.1, FarMap.SWAMP_BOAT.y), Vector3(1.5, 0.7, 1.5))
	var post := Craft.mat("wood", "#443929")
	for row: Array in [[Vector2(-93.5, 203.5), Vector2(-0.5, -1.5), 5], [Vector2(-125.5, 224.5), Vector2(-1.3, 0.9), 5]]:
		for i in int(row[2]):
			for w: float in [-0.7, 0.7]:
				var step: Vector2 = row[1]
				var p: Vector2 = row[0] + step * i + Vector2(-step.y, step.x).normalized() * w
				if _rng.randf() < 0.2:
					continue
				var tall := _rng.randf_range(0.25, 1.0)
				var foot := _g(p.x, p.y, -0.3)
				Craft.tube(root, post, [foot, Vector3(p.x + _rng.randf_range(-0.12, 0.12), tall, p.y + _rng.randf_range(-0.12, 0.12))], [0.11, 0.08], 6)
	for p: Vector2 in [Vector2(-99.5, 205.5), Vector2(-127.5, 211.5), Vector2(-109.5, 233.5), Vector2(-97.5, 232), Vector2(-104.5, 193.5)]:
		var r := _rng.randf_range(0.34, 0.5)
		var tall := _rng.randf_range(0.45, 0.8)
		var at := _g(p.x, p.y, -0.15)
		Craft.lathe(root, Craft.mat("wood", "#4a3e2e"), [Vector2(0.0, 0.0), Vector2(r * 1.5, 0.0), Vector2(r * 1.08, tall * 0.35), Vector2(r, tall), Vector2(0.0, tall)], at, 9)
		Craft.lathe(root, Craft.mat("wood", "#8a7350"), [Vector2(0.0, tall + 0.01), Vector2(r * 0.8, tall + 0.01), Vector2(0.0, tall + 0.02)], at, 9)
		Craft.ball(root, Craft.mat("", "#667832"), at + Vector3(r * 0.5, tall, 0), r * 0.7, Vector3(1.0, 0.3, 1.2))
		for i in 3:      # orelhas-de-pau
			var a := i * 0.9 + p.x
			Craft.ball(root, Craft.mat("", "#b98a4a"), at + Vector3(cos(a) * r, tall * (0.35 + i * 0.2), sin(a) * r), 0.13, Vector3(1.0, 0.32, 1.0))
		Craft.solid(root, at + Vector3(0, tall * 0.5, 0), Vector3(r * 1.7, tall, r * 1.7))
	var sign := Craft.node(root, _g(-88.6, 207.0), 0.75)
	Craft.tube(sign, post, [Vector3(0, -0.3, 0), Vector3(0.04, 0.9, 0), Vector3(-0.03, 1.75, 0)], [0.09, 0.08, 0.06], 7)
	Craft.tube(sign, post, [Vector3(-0.48, 1.28, 0.02), Vector3(0.0, 1.34, 0.05), Vector3(0.46, 1.25, 0.02)], 0.045, 6)
	var bone := Craft.mat("", "#cfc6a6")
	var dark := Craft.mat("", "#1f1a14")
	Craft.ball(sign, bone, Vector3(-0.02, 1.90, 0.03), 0.19, Vector3(0.92, 0.95, 1.05))
	Craft.block(sign, bone, Vector3(0.20, 0.13, 0.17), Vector3(-0.02, 1.73, 0.09), Vector3.ZERO, 0.03)
	for x: float in [-0.095, 0.055]:
		Craft.ball(sign, dark, Vector3(x, 1.88, 0.19), 0.052, Vector3(1.0, 1.0, 0.6))
	for x: float in [-0.38, 0.36]:
		Craft.tube(sign, Craft.mat("cloth", "#8c8058"), [Vector3(x, 1.27, 0.03), Vector3(x + 0.02, 0.98, 0.05)], 0.012, 4)
		Craft.ball(sign, bone, Vector3(x + 0.02, 0.93, 0.05), 0.055, Vector3(0.7, 1.5, 0.7))
	Craft.bake(root)


func _wisps() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 1.5)
	var m := ShaderMaterial.new()
	m.shader = WISP_SHADER
	_night_mats.append(m)
	var spots := [Vector2(-121, 209), Vector2(-127, 204), Vector2(-109, 206), Vector2(-96, 201), Vector2(-90, 221), Vector2(-117, 226), Vector2(-125, 231), Vector2(-111, 190), Vector2(-135, 224)]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = spots.size()
	for i in spots.size():
		var at := Vector3(spots[i].x, 0.65, spots[i].y)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		if i % 3 == 0:
			var light := _glow(at + Vector3(0, 0.5, 0), "#5fe8b0", 0.0, 6.5)
			light.visible = false
			_wisp_lights.append(light)
	mm.custom_aabb = AABB(Vector3(-140, -1, 180), Vector3(60, 5, 60))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Wisps"
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	_wisp_mesh = mi
	add_child(mi)


## Sapinhos coaxando de um charco qualquer, mais à noite.
func _process(delta: float) -> void:
	super(delta)
	_croak -= delta
	if _croak > 0.0:
		return
	_croak = _rng.randf_range(2.2, 6.5) * lerpf(1.6, 0.8, maxf(_night, 0.0))
	var camera := get_viewport().get_camera_3d()
	var sound := get_node_or_null("/root/SoundManager")
	if camera == null or sound == null or Vector2(camera.global_position.x, camera.global_position.z).distance_to(FarMap.SWAMP) > 60.0:
		return
	var pool: Vector4 = FarMap.SWAMP_POOLS[_rng.randi() % FarMap.SWAMP_POOLS.size()]
	sound.call("play_3d", "mob_toad_idle", Vector3(pool.x, 0.1, pool.y), 26.0, -11.0, 0.10, _rng.randf_range(1.35, 1.9))
