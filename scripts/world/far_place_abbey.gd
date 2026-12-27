extends "res://scripts/world/far_place.gd"
## Abadia das Fitas: fachada em ruína com rosácea, arcos, colunas, fitas azuis de
## pano, hera e passarinhos dourados. O pódio é relevo (far_places.gd).

const PALE := ["#a9aaa6", "#9b9c9a", "#b8b7b0", "#939592"]
const TOP := 3.4


func _build() -> void:
	var c := FarMap.ABBEY
	var root := _part("Nave")
	_podium(root, c)
	await WorldBuild.breathe()
	# Fachada: três vãos, frontão redondo com a rosácea no meio.
	var face := Vector3(c.x, TOP, 98.0)
	var skyline := func(u: float) -> float:
		if absf(u) < 4.3:
			return 6.9 + sqrt(maxf(0.0, 18.5 - u * u)) * 1.05
		return 6.2 - maxf(0.0, u - 6.0) * 0.9 if u > 0.0 else 6.6 - maxf(0.0, -u - 8.0) * 0.8
	_wall(root, face, 0.0, 22.0, skyline, [[-7.2, 1.75, 2.9], [0.0, 2.1, 3.3], [7.2, 1.75, 2.9]], PALE, 1.15)
	await WorldBuild.breathe()
	_rose(root, face + Vector3(0, 8.2, 0.62))
	await WorldBuild.breathe()
	for x: float in [-9.9, -4.2, 4.2, 9.9]:
		_column(root, face + Vector3(x, 0, 1.15), 6.4 if absf(x) < 5.0 else 5.4)
	# Asa leste, mais caída, e arco solto na relva.
	_wall(root, Vector3(-180.0, TOP, 102.5), PI * 0.5, 7.0, func(u: float) -> float: return 3.4 + u * 0.55, [[0.6, 1.3, 1.8]], PALE)
	await WorldBuild.breathe()
	_wall(root, _g(-171.0, 117.0, -0.2), 0.35, 8.0, func(u: float) -> float: return 5.4 - absf(u) * 0.75, [[0.0, 1.8, 2.6]], PALE)
	await WorldBuild.breathe()
	for spot: Array in [[-201.0, 108.6, 4.8], [-196.2, 109.2, 3.6], [-184.0, 109.2, 6.0], [-179.0, 108.6, 2.2]]:
		_column(root, Vector3(spot[0], TOP, spot[1]), spot[2])
	for spot: Array in [[-199.0, 121.0, 5.2], [-181.0, 121.4, 3.0], [-203.0, 127.0, 1.6], [-176.5, 126.0, 4.4]]:
		_column(root, _g(spot[0], spot[1], -0.1), spot[2])
	_ivy(root, [[face + Vector3(-2.6, 9.9, 0.65), Vector3(-0.1, 0.3, 1), 1.7, 1.0], [face + Vector3(2.4, 10.3, 0.65), Vector3(0.1, 0.4, 1), 1.9, 0.9], [face + Vector3(-9.6, 4.6, 0.65), Vector3(0, 0, 1), 1.2, 2.4], [face + Vector3(-4.0, 5.4, 1.5), Vector3(0, 0, 1), 0.7, 2.2],
			[face + Vector3(4.6, 6.0, 0.65), Vector3(0, 0, 1), 1.5, 0.8], [face + Vector3(9.6, 3.6, 0.65), Vector3(0, 0, 1), 1.0, 1.7], [Vector3(-179.45, 6.4, 100.6), Vector3(1, 0, 0), 1.5, 1.4], [_g(-170.6, 117.6, 4.4), Vector3(0.35, 0.2, 1), 2.3, 0.8], [_g(-198.6, 121.6, 4.0), Vector3(0.3, 0, 1), 0.5, 1.2]], 42.0)
	_debris(root)
	await WorldBuild.breathe()
	for b: Array in [[Vector3(-196.2, 7.1, 109.2), 0.6], [Vector3(-179.0, 5.7, 108.6), 2.4], [_g(-181.0, 121.4, 3.0), 1.0], [_g(-203.0, 127.0, 1.6), 0.2], [_g(-171.0, 117.0, 5.4), 1.4], [_g(-187.4, 121.8, 0.1), 2.0], [_g(-193.6, 124.4, 0.1), 5.2], [_g(-192.0, 125.6, 0.1), 0.8], [Vector3(-184.0, 9.5, 109.2), 3.0]]:
		_bird(root, b[0], b[1])
	Craft.bake(root)
	await WorldBuild.breathe()
	_cloths(face)
	await WorldBuild.breathe()
	_chest("RibbonAbbeyCache", Vector3(c.x, TOP + 0.1, 100.4), 0.0, 14, "Abrir o relicário da abadia · 14 essências / Open the abbey reliquary · 14 essence")
	await WorldBuild.breathe()
	_title(_g(-196.5, 127.5, 2.6), "Abadia das Fitas / Ribbon Abbey")
	await WorldBuild.breathe()


func _podium(root: Node3D, c: Vector2) -> void:
	var r := FarMap.PODIUM
	_stairs(root, c.x, 4.0, r.end.y, r.end.y + 6.0, TOP, 1.4, PALE)
	# Muro de arrimo encostado na beirada e capa de lajes por cima.
	for side: float in [-1.0, 1.0]:
		var half := (r.size.x * 0.5 + 1.9 - 4.6) * 0.5
		var x := c.x + side * (4.6 + half)
		_wall(root, Vector3(x, 1.2, r.end.y + 1.7), 0.0, half * 2.0, func(_u: float) -> float: return 2.2, [], PALE, 0.8, 0.55)
		Craft.block(root, Craft.mat("stone", "#b8b7b0"), Vector3(half * 2.0 + 0.3, 0.2, 2.5), Vector3(x, TOP + 0.02, r.end.y + 1.0), Vector3.ZERO, 0.05)
		Craft.solid(root, Vector3(x, TOP - 1.0, r.end.y + 1.0), Vector3(half * 2.0 + 0.3, 2.2, 2.3))
		var edge := c.x + side * (r.size.x * 0.5 + 1.5)
		_wall(root, Vector3(edge, 1.2, r.get_center().y + 0.2), PI * 0.5, r.size.y + 3.4, func(_u: float) -> float: return 2.2, [], PALE, 0.8, 0.55)
		Craft.block(root, Craft.mat("stone", "#a9aaa6"), Vector3(2.4, 0.2, r.size.y + 3.4), Vector3(c.x + side * (r.size.x * 0.5 + 0.8), TOP + 0.01, r.get_center().y + 0.2), Vector3.ZERO, 0.05)
		Craft.solid(root, Vector3(c.x + side * (r.size.x * 0.5 + 0.8), TOP - 1.0, r.get_center().y + 0.2), Vector3(2.2, 2.2, r.size.y + 3.2))
		# Balaustrada de arquinhos no alto do arrimo.
		for i in 6:
			var at := Vector3(c.x + side * (5.6 + i * 1.45), TOP + 0.1, r.end.y + 1.7)
			Craft.lathe(root, Craft.mat("stone", "#a9aaa6"), [Vector2(0.17, 0.0), Vector2(0.1, 0.12), Vector2(0.15, 0.34), Vector2(0.09, 0.6), Vector2(0.17, 0.7)], at, 9)
		Craft.block(root, Craft.mat("stone", "#b8b7b0"), Vector3(8.6, 0.18, 0.46), Vector3(c.x + side * 9.2, TOP + 0.88, r.end.y + 1.7), Vector3.ZERO, 0.05)
		Craft.solid(root, Vector3(c.x + side * 9.2, TOP + 0.5, r.end.y + 1.7), Vector3(8.6, 1.0, 0.46))
	var z := r.position.y + 1.4
	while z < r.end.y - 0.2:   # piso do pódio
		var x := r.position.x - 0.4
		while x < r.end.x + 0.4:
			var w := snappedf(_rng.randf_range(1.2, 2.2), 0.2)
			if _rng.randf() > 0.07:
				Craft.block(root, _stone(PALE), Vector3(w - 0.05, 0.2, 1.24), Vector3(x + w * 0.5, TOP - 0.06 + _rng.randf_range(-0.02, 0.02), z + 0.64), Vector3(0, _rng.randf_range(-0.8, 0.8), 0), 0.04)
			x += w
		z += 1.28


## Rosácea vazada: dois aros, oito raios e pétalas.
func _rose(root: Node3D, at: Vector3) -> void:
	var trim := Craft.mat("stone", "#c3c2ba")
	var n := Craft.node(root, at)
	var ring := func(r: float, thick: float) -> void:
		Craft.tube(n, trim, Craft.circle_points(Vector3.ZERO, r, 0.0, TAU, 28).map(func(p: Vector3) -> Vector3: return Vector3(p.x, p.z, 0)), thick, 7)
	Craft.slab(n, Craft.mat("solid", "#3d5674"), PackedVector2Array(Craft.circle_points(Vector3.ZERO, 1.95, 0.0, TAU - 0.2, 27).map(func(p: Vector3) -> Vector2: return Vector2(p.x, p.z))), 0.06, Vector3(0, 0, 0.0))
	ring.call(2.05, 0.2)
	ring.call(1.72, 0.09)
	ring.call(0.5, 0.1)
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector3(cos(a), sin(a), 0)
		Craft.tube(n, trim, [d * 0.5, d * 1.75], 0.075, 6)
		var b := TAU * (i + 0.5) / 8.0
		var e := Vector3(cos(b), sin(b), 0)
		Craft.tube(n, trim, Craft.arc_points(d * 1.0, e * 1.85, Vector3(cos(a + TAU / 8.0), sin(a + TAU / 8.0), 0) * 1.0, 8), 0.05, 5)
	for i in 18:
		var a := TAU * i / 18.0
		Craft.block(n, _stone(PALE), Vector3(0.62, 0.82, 0.3), Vector3(cos(a), sin(a), 0) * 2.55 + Vector3(0, 0, -0.02), Vector3(0, 0, rad_to_deg(a)), 0.07)


func _column(root: Node3D, at: Vector3, tall: float) -> void:
	var m := Craft.mat("stone", "#aeaea8")
	Craft.block(root, Craft.mat("stone", "#9b9c9a"), Vector3(1.25, 0.4, 1.25), at + Vector3(0, 0.18, 0), Vector3.ZERO, 0.08)
	Craft.lathe(root, m, [Vector2(0.56, 0.36), Vector2(0.6, 0.46), Vector2(0.5, 0.58), Vector2(0.44, 0.7), Vector2(0.41, tall - 0.55), Vector2(0.5, tall - 0.5), Vector2(0.5, tall - 0.38), Vector2(0.43, tall - 0.3), Vector2(0.56, tall - 0.08), Vector2(0.56, tall), Vector2(0.0, tall + 0.01)], at, 16)
	Craft.solid(root, at + Vector3(0, tall * 0.5, 0), Vector3(0.95, tall, 0.95))


## Lajes do pátio que a grama vai engolindo, e blocos tombados.
func _debris(root: Node3D) -> void:
	for i in 74:
		var x := -190.0 + _rng.randf_range(-13.0, 15.0)
		var z := 116.6 + absf(_rng.randfn(0.0, 5.2))
		var w := snappedf(_rng.randf_range(0.8, 1.7), 0.1)
		Craft.block(root, _stone(PALE), Vector3(w, 0.24, snappedf(w * 0.68, 0.1)), _g(x, z, 0.0), Vector3(0, _rng.randf_range(-9, 9), _rng.randf_range(-1.5, 1.5)), 0.05)
	for i in 13:
		var x := -190.0 + (1.0 if i % 2 else -1.0) * _rng.randf_range(5.6, 14.0)
		var size := _rng.randf_range(0.5, 0.95)
		var at := _g(x, _rng.randf_range(113.6, 118.5), size * 0.3)
		Craft.block(root, _stone(PALE), Vector3(1.4, 0.8, 0.95) * snappedf(size, 0.1), at, Vector3(_rng.randf_range(-14, 14), _rng.randf() * 180.0, _rng.randf_range(-12, 12)), 0.08)
		Craft.solid(root, at, Vector3.ONE * size)


func _cloths(face: Vector3) -> void:
	var blue := "#3f74c8"
	# Das colunas da fachada, escorrendo pela escadaria.
	for spec: Array in [
		[[face + Vector3(-4.2, 6.3, 1.72), face + Vector3(-4.2, 3.0, 1.95), face + Vector3(-4.1, 0.75, 4.2), Vector3(-193.6, TOP + 0.28, 106.0), Vector3(-193.0, TOP + 0.34, 109.6), Vector3(-192.8, TOP + 0.34, 110.4), Vector3(-192.4, 2.94, 112.5), Vector3(-192.0, 1.86, 115.8), Vector3(-191.6, 1.72, 118.4)], Vector3(1, 0, 0.1), 1.0],
		[[face + Vector3(4.2, 6.3, 1.72), face + Vector3(4.2, 3.2, 1.9), face + Vector3(4.6, 1.0, 3.6), Vector3(-184.6, TOP + 0.3, 105.4), Vector3(-184.0, TOP + 0.24, 108.0)], Vector3(1, 0, 0), 0.95],
	]:
		_ribbon(_curve(spec[0]), spec[1], spec[2], blue, "#e8f0f6", 0.035)
	# De coluna a coluna, frouxa no ar.
	_ribbon(Craft.arc_points(Vector3(-184.0, 8.6, 109.75), Vector3(-181.0, 3.6, 116.0), _g(-181.0, 121.4, 2.6), 18), Vector3(0, 1, 0), 0.75, blue, "#e8f0f6", 0.16)
	_ribbon(Craft.arc_points(_g(-199.0, 121.0, 4.7), Vector3(-200.5, 3.4, 114.0), Vector3(-201.0, 7.6, 108.6), 18), Vector3(0, 1, 0), 0.7, blue, "#e8f0f6", 0.16)
	for spot: Array in [[-181.0, 121.4, 2.0], [-181.0, 121.4, 1.35], [-199.0, 121.0, 3.9]]:
		var c := _g(spot[0], spot[1], spot[2])
		_ribbon(Craft.circle_points(Vector3.ZERO, 0.47, 0.0, TAU, 20).map(func(p: Vector3) -> Vector3: return c + p + Vector3(0, p.x * 0.3, 0)), Vector3.UP, 0.42, blue, "#e8f0f6", 0.0)


static func _curve(points: Array) -> Array:
	var curve := Curve3D.new()
	for i in points.size():
		var tangent: Vector3 = ((points[mini(i + 1, points.size() - 1)] as Vector3) - (points[maxi(i - 1, 0)] as Vector3)) * 0.16
		curve.add_point(points[i], -tangent, tangent)
	return Array(curve.tessellate_even_length(5, 0.35))
