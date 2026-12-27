extends "res://scripts/world/far_place.gd"
## Torre dos Cristais: ruína redonda aberta para a escadaria, com o tesouro dentro,
## arcada caída no caminho, muro de pedregulhos e cristais azuis acesos no mato.


func _build() -> void:
	var c := FarMap.TOWER
	var brown := ["#857c69", "#776f5f", "#938975", "#6c6557"]
	var way := _part("Stairs")
	_stairs(way, c.x, 3.0, c.y + 17.0, c.y + 23.0, 3.2, 1.6, brown)
	await WorldBuild.breathe()
	_stairs(way, c.x, 2.4, c.y + 7.0, c.y + 13.0, 5.2, 3.2, brown)
	await WorldBuild.breathe()
	for i in 22:   # lajes soltas pelo caminho
		_flag(way, c.x + _rng.randf_range(-1.9, 1.9), c.y + [15.0, 24.0, 26.0, 28.0, 30.0][i % 5] + _rng.randf_range(-0.6, 0.8), _rng.randf_range(0.5, 0.85), brown)
	for side: float in [-1.0, 1.0]:
		_torch(way, _g(c.x + side * 4.6, c.y + 23.6), 1.9)
		_torch(way, _g(c.x + side * 3.9, c.y + 14.6), 1.5, side > 0.0)
	Craft.bake(way)
	await WorldBuild.breathe()
	_keep(c, brown)
	await WorldBuild.breathe()
	_arcade(c, brown)
	await WorldBuild.breathe()
	var rocks := _part("Boulders")
	var spots: Array = []
	for i in 30:   # arrimo de pedregulhos no degrau de baixo
		var a := lerpf(0.42, PI - 0.42, i / 29.0) + (0.0 if i < 15 else 0.0)
		if absf(cos(a) * 19.6) > 4.8:
			spots.append([c.x + cos(a) * 19.6, c.y + sin(a) * 19.6, _rng.randf_range(0.95, 1.45)])
	for i in 9:
		var a := PI + 0.3 + i * 0.32
		spots.append([c.x + cos(a) * 20.5, c.y + sin(a) * 20.5, _rng.randf_range(0.8, 1.3)])
	_boulders(rocks, spots)
	await WorldBuild.breathe()
	var gems := _part("Crystals")
	for g: Array in [[-13.0, 13.0, 1.5], [14.5, 8.0, 1.3], [-9.5, 23.5, 1.7], [9.0, 27.0, 1.2], [-17.0, -2.0, 1.2], [21.5, 17.5, 1.5], [-21.0, 14.5, 1.1], [15.0, -10.0, 1.4]]:
		_crystals(gems, _g(c.x + g[0], c.y + g[1]), g[2])
	Craft.bake(gems)
	await WorldBuild.breathe()
	_title(_g(c.x - 7.0, c.y + 27.0, 2.6), "Torre dos Cristais / Crystal Tower")
	await WorldBuild.breathe()


## Meia torre: alta ao fundo, caindo em degraus até a boca voltada para a escada.
func _keep(c: Vector2, tones: Array) -> void:
	var root := _part("Keep")
	var floor_y := 5.2
	var r := 6.4
	Craft.lathe(root, Craft.mat("stone", "#6f685a"), [Vector2(0.0, 0.0), Vector2(5.95, 0.0), Vector2(5.95, 0.10), Vector2(0.0, 0.12)], Vector3(c.x, floor_y, c.y), 26)
	for ring: Array in [[1.1, 6], [2.5, 13], [3.9, 20], [5.2, 27]]:   # piso em anéis
		for i in int(ring[1]):
			var a: float = TAU * i / float(ring[1])
			Craft.block(root, _stone(tones), Vector3(TAU * float(ring[0]) / float(ring[1]) - 0.06, 0.14, 1.28), Vector3(c.x + sin(a) * float(ring[0]), floor_y + 0.12, c.y + cos(a) * float(ring[0])), Vector3(0, rad_to_deg(a), 0), 0.04)
	var arch_at: Array[float] = [PI - 0.95, PI + 0.95]   # duas janelas ao fundo
	var around := 32
	for row in 14:
		for i in around:
			var a := TAU * (i + (0.5 if row % 2 else 0.0)) / around
			var back := (1.0 - cos(a)) * 0.5   # 0 na boca, 1 no fundo
			if back < 0.22:
				continue
			var tall := lerpf(0.9, 7.6, smoothstep(0.22, 0.95, back)) + sin(i * 2.7) * 0.5
			var y := row * 0.55 + 0.28
			if y > tall:
				continue
			var hole := false
			for w in arch_at:
				var off := absf(angle_difference(a, w)) * r
				if y > 2.4 and (off < 0.95 and y < 4.2 or Vector2(off, y - 4.2).length() < 0.95):
					hole = true
			if not hole:
				Craft.block(root, _stone(tones), Vector3(1.22, 0.52, 0.95), Vector3(c.x + sin(a) * r, floor_y + y, c.y + cos(a) * r), Vector3(0, rad_to_deg(a) + _rng.randf_range(-2, 2), 0), 0.07)
	for i in 20:
		var a := TAU * i / 20.0
		if (1.0 - cos(a)) * 0.5 >= 0.22:
			var body := Craft.node(root, Vector3(c.x + sin(a) * r, floor_y, c.y + cos(a) * r), a)
			Craft.solid(body, Vector3(0, 1.5, 0), Vector3(2.1, 3.0, 0.9))
	_mound(Vector3(c.x, floor_y, c.y), 6.3, 5.8, 0.18)
	_mound(Vector3(c.x, floor_y, c.y - 2.8), 3.5, 1.9, 0.77)
	# Estrado do tesouro com três degraus em meia-lua.
	for k in 3:
		Craft.lathe(root, _stone(["#8d8470", "#7d7564"]), [Vector2(0.0, 0.0), Vector2(3.1 - k * 0.55, 0.0), Vector2(3.1 - k * 0.55, 0.2), Vector2(0.0, 0.21)], Vector3(c.x, floor_y + 0.16 + k * 0.2, c.y - 2.8), 20)
	_ivy(root, [[Vector3(c.x - 3.2, floor_y + 5.3, c.y - 4.7), Vector3(0.5, 0, 0.85), 2.2, 1.7], [Vector3(c.x + 3.4, floor_y + 4.9, c.y - 4.5), Vector3(-0.5, 0, 0.85), 1.7, 1.3], [Vector3(c.x, floor_y + 6.6, c.y - 5.8), Vector3(0, 0.1, 1), 2.4, 1.0],
			[Vector3(c.x + 5.8, floor_y + 2.2, c.y + 1.8), Vector3(1, 0, 0.3), 1.3, 1.3], [Vector3(c.x - 5.0, floor_y + 1.6, c.y - 1.6), Vector3(1, 0, 0.3), 1.2, 1.3]], 30.0, "#e3a6d8")
	Craft.bake(root)
	for i in 5:   # entulho no pé do muro
		var a := 1.25 + i * 0.75
		_rock(self, _g(c.x + sin(a) * 8.4, c.y + cos(a) * 8.4, -0.15), _rng.randf_range(0.35, 0.6))
	_chest("CrystalTowerCache", Vector3(c.x, floor_y + 0.78, c.y - 3.0), 0.0, 18, "Abrir o tesouro da torre · 18 essências / Open the tower treasure · 18 essence")
	_glow(Vector3(c.x, floor_y + 2.4, c.y - 1.8), "#ffd48a", 1.3, 6.0)


## Arcada quebrada dos dois lados da entrada, sem fechar o caminho.
func _arcade(c: Vector2, tones: Array) -> void:
	var root := _part("Arcade")
	for side: float in [-1.0, 1.0]:
		var x := c.x + side * 7.4
		var mid := c.y + 32.5
		var broken := func(u: float) -> float:
			return 3.7 + sin(u * 1.9 + side) * 0.35 if side * u < 2.6 else 1.0 + sin(u * 3.0) * 0.3
		_wall(root, _g(x, mid, -0.15), PI * 0.5, 11.0, broken, [[-2.9, 1.35, 1.75], [1.0, 1.35, 1.75]], tones, 0.8, 0.45)
		_ivy(root, [[_g(x + 0.45, mid + side * 1.5, 3.1), Vector3(1, 0, 0), 1.6, 0.7], [_g(x + 0.45, mid - 3.6, 1.4), Vector3(1, 0, 0), 0.6, 1.2]], 30.0)
	Craft.bake(root)
