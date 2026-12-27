extends "res://scripts/world/far_place.gd"
## Ilha dos Náufragos: a nado do porto, com pedra de descanso no meio. Barcos puxados
## para a areia, tablado sobre a água, escadas de pau, cestos e o que o mar trouxe.


func _build() -> void:
	var c := FarMap.ISLAND
	_cliffs(c)
	await WorldBuild.breathe()
	_landing(c)
	await WorldBuild.breathe()
	_wrecks(c)
	await WorldBuild.breathe()
	_green(c)
	await WorldBuild.breathe()
	_chest("CastawayCache", _g(c.x + 7.4, c.y - 8.0, 0.02), -0.5, 16, "Abrir o baú dos náufragos · 16 essências / Open the castaway chest · 16 essence")
	await WorldBuild.breathe()
	_title(_g(c.x - 13.0, c.y + 1.0, 3.0), "Ilha dos Náufragos / Castaway Isle")
	await WorldBuild.breathe()


## Onde a borda cai para o mar numa direção (a mesma conta do relevo).
func _edge(a: float) -> float:
	return 16.5 + sin(a * 3.0 + 0.7) * 2.2 + sin(a * 5.0 - 1.1) * 1.1


func _cliffs(c: Vector2) -> void:
	var root := _part("Cliffs")
	for i in 40:
		var a := TAU * i / 40.0
		if cos(a - PI) > 0.45:
			continue   # oeste é praia
		for layer in 2:
			var r := _edge(a) + 0.6 + layer * 1.3 + _rng.randf_range(-0.3, 0.4)
			var size := Vector3(3.6, 2.9 - layer * 1.1, 3.0) * _rng.randf_range(0.85, 1.15)
			var mi := MeshInstance3D.new()
			mi.mesh = Stylized.rock(i % 3, size.snapped(Vector3.ONE * 0.3), false, Color("#d9c7a2") if layer == 0 else Color("#a9a79c"))
			mi.position = Vector3(c.x + cos(a) * r, -1.45 - layer * 0.35, c.y + sin(a) * r)
			mi.rotation.y = _rng.randf() * TAU
			root.add_child(mi)
			if not (absf(mi.position.x - c.x + 3.6) < 4.2 and mi.position.z > c.y):   # degraus livres
				Craft.solid(mi, Vector3(0, size.y * 0.42, 0), Vector3(size.x * 0.72, size.y * 0.8, size.z * 0.72))
	for spot: Array in [[56.0, 398.0, 1.5], [59.0, 384.0, 1.1], [81.0, 416.5, 1.9], [92.0, 414.0, 1.3], [100.5, 396.0, 1.4], [72.0, 371.0, 1.6], [55.6, 375.6, 0.8], [105.0, 378.0, 1.3], [54.0, 413.0, 1.2], [66.0, 417.0, 1.5]]:
		var at := Vector3(spot[0], -0.75, spot[1])
		_rock(self, at, float(spot[2]) * 0.8)
		Craft.solid(self, at + Vector3(0, 0.4, 0), Vector3(1.5, 1.6, 1.3) * float(spot[2]))


## Tablado de tábuas na ponta sul, com degraus para a água e guarda-corpo.
func _landing(c: Vector2) -> void:
	var root := _part("Landing")
	var y := 1.7
	var at := Vector3(c.x - 3.0, y, c.y + 14.6)
	var tones := [Craft.mat("wood", "#c98f4e"), Craft.mat("wood", "#b67d42"), Craft.mat("wood", "#d79f5e")]
	var dark := Craft.mat("wood", "#8a5a30")
	for i in 10:
		Craft.block(root, tones[i % 3], Vector3(5.6 + (i % 3) * 0.3, 0.16, 0.56), at + Vector3(_rng.randf_range(-0.15, 0.15), 0.1, -2.6 + i * 0.6), Vector3(0, _rng.randf_range(-2, 2), _rng.randf_range(-0.6, 0.6)), 0.05)
	Craft.solid(root, at + Vector3(0, 0.02, 0.1), Vector3(5.6, 0.3, 6.0))
	var lip := Craft.node(root, at + Vector3(0, 0.08, -3.3))
	lip.rotation.x = -atan2(0.2, 1.0)
	Craft.solid(lip, Vector3(0, -0.1, 0), Vector3(5.6, 0.2, 1.1))
	var count := 10   # os últimos ficam debaixo d'água, para quem chega a nado
	for i in count:
		Craft.block(root, tones[i % 3], Vector3(3.4, 0.16, 0.5), at + Vector3(-0.6, -0.16 - i * 0.36, 3.45 + i * 0.52), Vector3(0, _rng.randf_range(-3, 3), 0), 0.05)
	var ramp := Craft.node(root, at + Vector3(-0.6, -1.72, 5.85))
	ramp.rotation.x = atan2(0.36, 0.52)
	Craft.solid(ramp, Vector3(0, 0, 0), Vector3(3.4, 0.22, 6.6))
	for x: float in [-2.6, 2.6]:
		for z: float in [-0.4, 2.7]:
			Craft.tube(root, dark, [at + Vector3(x, -4.5, z), at + Vector3(x, 0.9, z)], [0.2, 0.16], 8)
	for z: float in [-0.4, 2.7]:
		Craft.lathe(root, Craft.mat("cloth", "#e0c48c"), [Vector2(0.17, 0.5), Vector2(0.24, 0.55), Vector2(0.24, 0.72), Vector2(0.17, 0.77)], at + Vector3(2.6, 0, z), 10)
	Craft.tube(root, dark, [at + Vector3(2.6, 0.72, -0.6), at + Vector3(2.6, 0.72, 2.9)], 0.1, 7)
	Craft.solid(root, at + Vector3(2.6, 0.5, 1.1), Vector3(0.3, 1.0, 3.6))
	_basket_of(root, at + Vector3(1.5, 0.18, -1.2), 0.42, ["#d8573f", "#e5a13c"])
	_basket_of(root, at + Vector3(-1.9, 0.18, 0.2), 0.36, ["#6f7fd0", "#4fb0a0"])
	for ladder: Array in [[c.x + 16.4, c.y + 5.0, PI * 0.5], [c.x + 9.8, c.y - 15.4, PI * 0.9]]:
		_ladder(root, Vector3(ladder[0], -1.0, ladder[1]), ladder[2])
	Craft.bake(root)


func _ladder(root: Node3D, at: Vector3, yaw: float) -> void:
	var n := Craft.node(root, at, yaw)
	n.rotation.x = -0.2
	var wood := Craft.mat("wood", "#c08548")
	for x: float in [-0.45, 0.45]:
		Craft.tube(n, wood, [Vector3(x, -1.0, 0), Vector3(x * 0.85, 4.2, 0)], 0.09, 7)
	for i in 7:
		Craft.tube(n, wood, [Vector3(-0.58, -0.2 + i * 0.6, 0), Vector3(0.58, -0.2 + i * 0.6, 0)], 0.065, 6)


func _wrecks(c: Vector2) -> void:
	# Barco grande puxado para o meio da ilha e a bacia redonda do outro lado.
	var beached := _boat(_g(c.x - 7.6, c.y - 4.6, 0.5), 0.95, 7.6, "#c4854a", "#d9a463", "row")
	beached.rotation.z = 0.12
	_boats.erase(beached)
	var root := _part("Castaway")
	for x: float in [-1.0, 1.0]:   # escoras do casco
		Craft.tube(root, Craft.mat("wood", "#8a5a30"), [_g(c.x - 7.6 + x * 2.0, c.y - 4.6 + x * 1.2, -0.1), _g(c.x - 7.6 + x * 0.9, c.y - 4.6 + x * 0.6, 0.8)], 0.1, 6)
	var tub := _g(c.x + 8.6, c.y + 1.4)
	Craft.lathe(root, Craft.mat("wood", "#b3763f"), [Vector2(0.0, 0.0), Vector2(1.3, 0.0), Vector2(1.75, 0.55), Vector2(2.15, 1.25), Vector2(2.25, 1.3), Vector2(2.25, 1.45), Vector2(1.95, 1.45), Vector2(1.75, 1.0), Vector2(0.0, 0.95)], tub, 8)
	for ring: Vector2 in [Vector2(1.62, 0.38), Vector2(1.98, 0.92)]:
		Craft.tube(root, Craft.mat("wood", "#7f4f2a"), Craft.circle_points(tub + Vector3(0, ring.y, 0), ring.x, PI / 8.0, TAU + PI / 8.0, 8), 0.09, 6)
	for i in 9:
		Craft.ball(root, Craft.mat("", ["#f0c23c", "#4fb0a0", "#e8dcc0", "#d8573f"][i % 4]), tub + Vector3(cos(i * 2.2) * (0.3 + i * 0.12), 1.08, sin(i * 2.2) * (0.3 + i * 0.12)), 0.2, Vector3(1.2, 0.7, 1.0))
	Craft.solid(root, tub + Vector3(0, 0.7, 0), Vector3(3.6, 1.4, 3.6))
	# Tábuas soltas na trilha de areia.
	for spot: Array in [[-2.6, 3.6, 0.6], [1.6, 6.4, 0.75], [3.8, -5.0, 0.4]]:
		for i in 4:
			Craft.block(root, Craft.mat("wood", ["#d09a58", "#bf8748", "#dba965"][i % 3]), Vector3(0.52, 0.12, 3.2 + (i % 2) * 0.6), _g(c.x + float(spot[0]) + i * 0.62, c.y + float(spot[1]) + i * 0.3, 0.08), Vector3(0, rad_to_deg(spot[2]) + _rng.randf_range(-5, 5), _rng.randf_range(-1, 1)), 0.05)
	# Vara de pesca armada na pedra, cestos, caixote e barris.
	var rod := _g(c.x + 1.5, c.y - 14.2)
	Craft.tube(root, Craft.mat("wood", "#b3763f"), [rod, rod + Vector3(-0.7, 2.6, -1.0), rod + Vector3(-2.2, 4.4, -3.0)], [0.12, 0.09, 0.04], 7)
	Craft.tube(root, Craft.mat("wood", "#b3763f"), [rod + Vector3(0.9, 0, 0.2), rod + Vector3(-0.7, 2.6, -1.0)], 0.08, 6)
	Craft.tube(root, Craft.mat("cloth", "#efe6cc"), [rod + Vector3(-2.2, 4.4, -3.0), rod + Vector3(-2.2, 0.4, -3.1)], 0.018, 4)
	for b: Array in [[-2.0, -11.0, 0.45], [4.4, -11.6, 0.5], [9.2, 6.8, 0.48], [7.8, 7.6, 0.36], [-9.6, 3.6, 0.42], [-3.4, -8.6, 0.38]]:
		_basket_of(root, _g(c.x + float(b[0]), c.y + float(b[1])), b[2], [["#d8573f", "#e5a13c"], ["#e8c93f", "#4fb0a0"], ["#6f7fd0", "#e59ab3"]][_rng.randi() % 3])
	_crate(root, _g(c.x - 4.6, c.y - 10.2), 0.4, 0.9)
	_crate(root, _g(c.x - 5.7, c.y - 9.8), 1.0, 0.7)
	Craft.barrel(root, _g(c.x + 11.2, c.y - 3.4))
	_net_rack(root, _g(c.x + 3.0, c.y + 9.6), 0.5)
	Craft.bake(root)
	# Balsinha partida e bote com carga, balançando na água.
	var raft := Craft.node(self, Vector3(c.x + 27.0, 0.1, c.y + 3.0), 0.5)
	raft.name = "Raft"
	for i in 5:
		Craft.tube(raft, Craft.mat("wood", "#c98f4e"), [Vector3(-0.9 + i * 0.44, 0, -1.6 - (i % 2) * 0.3), Vector3(-0.9 + i * 0.44, 0, 1.5 + (i % 3) * 0.2)], 0.2, 7)
	Craft.block(raft, Craft.mat("wood", "#8a5a30"), Vector3(2.3, 0.14, 0.24), Vector3(0, 0.2, -0.7))
	Craft.block(raft, Craft.mat("", "#3f9a72"), Vector3(1.7, 0.1, 1.2), Vector3(0, 0.24, 0.7), Vector3(4, 0, 3), 0.04)
	Craft.solid(raft, Vector3(0, 0, 0), Vector3(2.3, 0.4, 3.4))
	Craft.bake(raft)
	raft.set_meta("rest_y", 0.1)
	_boats.append(raft)
	_boat(Vector3(c.x + 21.2, 0.02, c.y + 11.4), 0.25, 4.2, "#9a6238", "#c98f4e", "row")


func _basket_of(root: Node3D, at: Vector3, r: float, colors: Array) -> void:
	Craft.lathe(root, Craft.mat("wood", "#c08a4a"), [Vector2(0.0, 0.0), Vector2(r * 0.75, 0.0), Vector2(r, r * 1.1), Vector2(r * 1.12, r * 1.15), Vector2(r * 1.12, r * 1.35), Vector2(r * 0.9, r * 1.35), Vector2(r * 0.85, r), Vector2(0.0, r)], at, 14)
	Craft.tube(root, Craft.mat("wood", "#8a5a30"), Craft.circle_points(at + Vector3(0, r * 0.65, 0), r * 0.94, 0.0, TAU, 14), r * 0.08, 5)
	for i in 7:
		var a := TAU * i / 6.0
		var d := Vector3.ZERO if i == 6 else Vector3(cos(a), 0, sin(a)) * r * 0.5
		Craft.ball(root, Craft.mat("", colors[i % colors.size()]), at + d + Vector3(0, r * (1.45 if i == 6 else 1.22), 0), r * 0.34)


## Copas, moitas e capim da ilha (fora do sorteio do mundo).
func _green(c: Vector2) -> void:
	var root := Craft.node(self)
	root.name = "IsleGreen"
	for t: Array in [["CommonTree_1", -9.0, -11.0, 7.4], ["CommonTree_3", -12.2, -7.8, 6.2], ["CommonTree_2", 11.4, -8.4, 7.0], ["CommonTree_3", 13.6, -5.0, 5.8]]:
		var mi := MeshInstance3D.new()
		mi.mesh = Stylized.mesh(t[0], t[3], true, Color("#d2f07a"))
		mi.position = _g(c.x + float(t[1]), c.y + float(t[2]), -0.1)
		mi.rotation.y = _rng.randf() * TAU
		root.add_child(mi)
		Craft.solid(mi, Vector3(0, 1.2, 0), Vector3(0.8, 2.4, 0.8))
	for palm: Array in [[-14.5, 4.0, 2.6, 5.8], [-11.5, 9.0, 3.6, 5.0], [12.0, 9.5, 0.6, 5.6]]:
		_palm(root, _g(c.x + float(palm[0]), c.y + float(palm[1]), -0.05), palm[2], palm[3])
	Craft.bake(root)
	var kinds := {"Bush_Common": 0.95, "Bush_Common_Flowers": 0.85, "Plant_1": 1.0, "Clover_1": 0.2, "Fern_1": 0.55}
	var frames := {}
	for i in 170:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * (_edge(a) - 2.0)
		var p := Vector2(c.x + cos(a) * r, c.y + sin(a) * r)
		var path := absf(p.x - c.x - sin((p.y - 394.0) * 0.16) * 4.0)
		if path < 4.6 or WorldTerrain.height_at(p.x, p.y) < 1.2 or p.distance_to(Vector2(c.x - 7.6, c.y - 4.6)) < 3.8 or p.distance_to(Vector2(c.x + 8.6, c.y + 1.4)) < 3.0 or p.distance_to(Vector2(c.x + 7.4, c.y - 8.0)) < 2.4 or Rect2(c.x - 6.6, c.y + 11.2, 7.2, 8.0).has_point(p) or p.distance_to(Vector2(c.x + 4.6, c.y - 4.6)) < 2.9 or p.distance_to(Vector2(c.x + 2.4, c.y + 6.8)) < 2.9 or p.distance_to(Vector2(c.x - 1.7, c.y + 4.0)) < 2.9:
			continue
		var kind: String = kinds.keys()[mini(i % 9, 4)]
		if not frames.has(kind):
			frames[kind] = []
		(frames[kind] as Array).append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.4)), _g(p.x, p.y)))
	for kind: String in frames:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Stylized.mesh(kind, kinds[kind], false, Color("#cdea78"))
		mm.instance_count = frames[kind].size()
		for i in frames[kind].size():
			mm.set_instance_transform(i, frames[kind][i])
			mm.set_instance_color(i, Color.WHITE * _rng.randf_range(0.88, 1.08))
		var inst := MultiMeshInstance3D.new()
		inst.name = "Isle_" + kind
		inst.multimesh = mm
		add_child(inst)
