extends RefCounted
## Malhas próprias do Brejo: árvores de raiz alargada com barba-de-velho, tabuas, capim de
## charco e folhas de vitória-régia. Quem planta é wilds.gd (_scatter_swamp).

const Stylized = preload("res://scripts/world/stylized_nature.gd")
const MOSS = preload("res://shaders/swamp_moss.gdshader")

static var _bark: StandardMaterial3D
static var _moss: ShaderMaterial


## Árvore do pacote + raízes que se abrem no lodo + barba pendurada na copa, numa malha só:
## derrubar a árvore leva tudo junto.
static func tree(file: String, height: float, tint: Color, seed_: int, roots: int, beards: int) -> ArrayMesh:
	var source := Stylized.mesh(file, height, true, tint)
	if source == null:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var importer := ImporterMesh.new()
	var high := PackedVector3Array()
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			if v.y > height * 0.48 and Vector2(v.x, v.z).length() > height * 0.10:
				high.append(v)
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, source.surface_get_material(s))
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, _roots(rng, height, roots), [], {}, _bark_material())
	importer.generate_lods(60.0, 0.0, [])
	var out := importer.get_mesh()
	if beards > 0 and not high.is_empty():
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _beards(rng, height, beards, high))
		out.surface_set_material(out.get_surface_count() - 1, _moss_material())
	return out


static func _bark_material() -> StandardMaterial3D:
	if _bark == null:
		_bark = StandardMaterial3D.new()
		_bark.vertex_color_use_as_albedo = true
		_bark.vertex_color_is_srgb = true
		_bark.roughness = 0.92
	return _bark


static func _moss_material() -> ShaderMaterial:
	if _moss == null:
		_moss = ShaderMaterial.new()
		_moss.shader = MOSS
	return _moss


static func _roots(rng: RandomNumberGenerator, height: float, count: int) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color("#6a5d4a")
	var moss := Color("#66743a")
	const SIDES := 6
	const STEPS := 8
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.28, 0.28)
		var out := Vector3(sin(a), 0, cos(a))
		var side := Vector3(cos(a), 0, -sin(a))
		var reach := height * rng.randf_range(0.13, 0.27)
		var up := height * rng.randf_range(0.12, 0.20)
		var bend := rng.randf_range(-0.3, 0.3)
		var thick := height * rng.randf_range(0.015, 0.024)
		var rings: Array = []
		for k in STEPS + 1:
			var t := float(k) / STEPS
			# sai do tronco, arqueia para fora e mergulha no lodo
			var c := out * (height * 0.018 + reach * t) + side * (bend * t * t + sin(t * 6.0 + float(i) * 1.7) * 0.13 * t) * reach
			c.y = up * pow(1.0 - t, 1.6) + sin(t * PI) * height * 0.018 - t * t * height * 0.075
			var r := thick * lerpf(1.7, 0.45, t)
			var ring: Array = []
			for s in SIDES:
				var b := TAU * s / SIDES
				ring.append(c + side * cos(b) * r + (Vector3.UP * lerpf(0.55, 1.0, t) + out * 0.5 * (1.0 - t)) * sin(b) * r)
			rings.append([ring, c])
		for k in STEPS:
			for s in SIDES:
				var n := (s + 1) % SIDES
				for pair: Array in [[k, s], [k, n], [k + 1, s], [k, n], [k + 1, n], [k + 1, s]]:
					var v: Vector3 = rings[pair[0]][0][pair[1]]
					var normal := (v - (rings[pair[0]][1] as Vector3)).normalized()
					st.set_normal(normal)
					st.set_color(wood.lerp(moss, clampf(normal.y * 1.1, 0.0, 0.85)).darkened(0.35 if v.y < 0.05 else 0.0))
					st.add_vertex(v)
	st.index()
	return st.commit_to_arrays()


static func _beards(rng: RandomNumberGenerator, height: float, count: int, high: PackedVector3Array) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var top := high[rng.randi() % high.size()] * Vector3(0.94, 1.0, 0.94)
		var long := minf(height * rng.randf_range(0.12, 0.36), top.y - height * 0.16)
		var tone := Color("#828a63").lerp(Color("#59653c"), rng.randf())
		for cross in 2:
			var a := rng.randf() * PI + cross * PI * 0.5
			var side := Vector3(cos(a), 0, sin(a)) * height * rng.randf_range(0.009, 0.019)
			var normal := (Vector3(-side.z, 0, side.x).normalized() + Vector3.UP).normalized()
			for k in 3:
				var t0 := k / 3.0
				var t1 := (k + 1) / 3.0
				var w0 := side * (1.0 - t0 * 0.75)
				var w1 := side * (1.0 - t1 * 0.75)
				var p0 := top - Vector3(0, long * t0, 0)
				var p1 := top - Vector3(0, long * t1, 0)
				for v: Array in [[p0 - w0, 0.0, t0], [p0 + w0, 1.0, t0], [p1 + w1, 1.0, t1], [p0 - w0, 0.0, t0], [p1 + w1, 1.0, t1], [p1 - w1, 0.0, t1]]:
					st.set_normal(normal)
					st.set_color(tone)
					st.set_uv(Vector2(v[1], v[2]))
					st.add_vertex(v[0])
	return st.commit_to_arrays()


## Tabua: folhas altas em espada e três hastes com o charuto marrom.
static func cattail() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5521
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := Color("#39461f")
	var tip := Color("#9aa04c")
	for i in 11:
		var a := rng.randf() * TAU
		var out := Vector3(sin(a), 0, cos(a))
		var root := out * rng.randf_range(0.03, 0.22)
		var side := Vector3(cos(a), 0, -sin(a)) * rng.randf_range(0.020, 0.032)
		var h := rng.randf_range(0.95, 1.75)
		var lean := h * rng.randf_range(0.10, 0.42)
		for k in 3:
			var t0 := k / 3.0
			var t1 := (k + 1) / 3.0
			var p0 := root + Vector3(0, h * t0, 0) + out * lean * t0 * t0
			var p1 := root + Vector3(0, h * t1, 0) + out * lean * t1 * t1
			var w0 := side * (1.0 - t0 * t0)
			var w1 := side * (1.0 - t1 * t1)
			for v: Array in [[p0 - w0, t0], [p0 + w0, t0], [p1 + w1, t1], [p0 - w0, t0], [p1 + w1, t1], [p1 - w1, t1]]:
				_leaf(st, root, low.lerp(tip, v[1]), v[0])
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		var root := Vector3(sin(a), 0, cos(a)) * 0.09
		var top := root * 1.9 + Vector3(0, 1.45 + 0.22 * i, 0)
		_stick(st, root, root, top, 0.010, 0.008, Color("#6d7436"), 3)
		_stick(st, root, top - Vector3(0, 0.30, 0), top - Vector3(0, 0.02, 0), 0.040, 0.036, Color("#6a3f20"), 6)
		_stick(st, root, top - Vector3(0, 0.02, 0), top + Vector3(0, 0.13, 0), 0.008, 0.002, Color("#b59a5c"), 3)
	return st.commit()


static func _leaf(st: SurfaceTool, root: Vector3, col: Color, at: Vector3) -> void:
	st.set_normal(Vector3.UP)
	st.set_color(col)
	st.set_uv2(Vector2(root.x, root.z))
	st.add_vertex(at)


static func _stick(st: SurfaceTool, root: Vector3, a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides: int, flip := false) -> void:
	for i in sides:
		var u := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var v := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		var shade := col.lightened(0.16) if i % 2 == 0 else col
		if flip:      # material comum: a face da frente precisa olhar para fora
			var swap := u
			u = v
			v = swap
		for p: Vector3 in [a + u * ra, b + u * rb, b + v * rb, a + u * ra, b + v * rb, a + v * ra]:
			_leaf(st, root, shade, p)
		for p: Vector3 in [b + u * rb, b + Vector3(0, rb * 0.6, 0), b + v * rb]:
			_leaf(st, root, shade, p)


## Tronco apodrecido: casca escura, musgo por cima, pontas quebradas e um toco de galho.
static func log_() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8841
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 9
	const STEPS := 7
	var bark := Color("#51463a")
	var moss := Color("#5f6f33")
	var rings: Array = []
	for k in STEPS + 1:
		var x := lerpf(-1.4, 1.4, float(k) / STEPS)
		var ring: Array = []
		var r := lerpf(0.27, 0.19, float(k) / STEPS)
		for s in SIDES:
			var a := TAU * s / SIDES
			var ragged := rng.randf_range(-0.16, 0.10) if k in [0, STEPS] else 0.0
			ring.append(Vector3(x + ragged, 0.17 + sin(a) * r * rng.randf_range(0.90, 1.08), sin(x * 1.3) * 0.07 + cos(a) * r))
		rings.append(ring)
	var paint := func(v: Vector3, n: Vector3, col: Color) -> void:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(v)
	for k in STEPS:
		for s in SIDES:
			var n := (s + 1) % SIDES
			for pair: Array in [[k, s], [k + 1, n], [k + 1, s], [k, s], [k, n], [k + 1, n]]:
				var a := TAU * float(pair[1]) / SIDES
				paint.call(rings[pair[0]][pair[1]], Vector3(0, sin(a), cos(a)), bark.lerp(moss, clampf(sin(a) * 1.5 - 0.35 + sin(k * 2.1) * 0.3, 0.0, 0.95)))
	for end: int in [0, STEPS]:
		var way := Vector3(-1 if end == 0 else 1, 0, 0)
		var mid := Vector3(-1.22 if end == 0 else 1.26, 0.17, sin((-1.4 if end == 0 else 1.4) * 1.3) * 0.07)
		for s in SIDES:
			var a: Vector3 = rings[end][s]
			var b: Vector3 = rings[end][(s + 1) % SIDES]
			for v: Vector3 in ([mid, b, a] if end == 0 else [mid, a, b]):
				paint.call(v, way, Color("#3a2f24") if v == mid else Color("#7a6547"))
	_stick(st, Vector3.ZERO, Vector3(0.35, 0.25, 0.1), Vector3(0.62, 0.72, 0.30), 0.06, 0.035, bark, 6, true)
	return st.commit()


## Folha grande boiando, com o corte e a beirada virada para cima.
static func pad() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid := Color("#7d9440")
	var edge := Color("#4d6a2a")
	var rim := Color("#8a6a3a")
	const SIDES := 16
	for i in range(1, SIDES):
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var u := Vector3(sin(a), 0, cos(a)) * 0.40
		var v := Vector3(sin(b), 0, cos(b)) * 0.40
		var lift := Vector3(0, 0.035, 0)
		var tone := mid if i % 2 == 0 else mid.darkened(0.12)
		for p: Array in [[Vector3.ZERO, tone], [v, edge], [u, edge], [u, edge], [v, edge], [v * 1.05 + lift, rim], [u, edge], [v * 1.05 + lift, rim], [u * 1.05 + lift, rim]]:
			st.set_normal(Vector3.UP)
			st.set_color(p[1])
			st.add_vertex(p[0])
	return st.commit()
