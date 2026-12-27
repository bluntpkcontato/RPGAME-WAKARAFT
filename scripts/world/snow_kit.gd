extends RefCounted
## Peças das Terras Nevadas em malha própria: pinheiro carregado de neve, árvore de geada,
## árvore seca, moita, capim gelado, rocha em colunas com capuz de neve e lasca de gelo.
## A cor vai no vértice (sRGB) e o acabamento é de snow_prop.gdshader.

const PROP = preload("res://shaders/snow_prop.gdshader")
const CRUST = preload("res://assets/third_party/ambientcg_snow010a/crust.png")
const PACK = preload("res://assets/third_party/quaternius_nature/snow_pack.glb")
static var _mats := {}
static var _pack := {}


## Peça do pack de inverno (Quaternius, CC0): dead0-4, birch0-2, boulder0-4, stump.
static func pack(piece: String) -> Mesh:
	if _pack.is_empty():
		var scene := PACK.instantiate()
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_pack[str(mi.name)] = mi.mesh
		scene.free()
	return _pack[piece]


static func mat(hex := "#ffffff", snow := 1.0, ice := 0.0, glow := 0.0, wind := 0.0) -> ShaderMaterial:
	var key := "%s|%.2f|%.2f|%.2f|%.2f" % [hex, snow, ice, glow, wind]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PROP
		m.set_shader_parameter("snow_crust", CRUST)
		m.set_shader_parameter("tint", Color(hex))
		m.set_shader_parameter("snow", snow)
		m.set_shader_parameter("ice", ice)
		m.set_shader_parameter("glow", glow)
		m.set_shader_parameter("wind", wind)
		m.set_meta("bakeable", true)
		_mats[key] = m
	return _mats[key]


static func start() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func done(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()


## Triângulo virado para `out`; normais por vértice opcionais.
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, out: Vector3, normals := []) -> void:
	var n := (c - a).cross(b - a)
	var flip := n.dot(out) < 0.0
	n = (-n if flip else n).normalized()
	var ns: Array = normals if not normals.is_empty() else [n, n, n]
	for k: int in ([0, 2, 1] if flip else [0, 1, 2]):
		st.set_color([ca, cb, cc][k])
		st.set_normal(ns[k])
		st.add_vertex([a, b, c][k])


## Saia de galhos: cone de borda recortada. Usada em pinheiros, copas e moitas.
static func skirt(st: SurfaceTool, at: Vector3, r: float, rise: float, drop: float, spikes: int, inner: Color, outer: Color, rng: RandomNumberGenerator, bite := 0.30) -> void:
	var rings: Array = [[], [], []]
	var spin := rng.randf() * TAU
	var n := spikes * 2
	for i in n:
		var a := spin + TAU * i / n
		var way := Vector3(cos(a), 0, sin(a))
		var tip := i % 2 == 0
		var reach := r * (rng.randf_range(0.93, 1.1) if tip else 1.0 - bite)
		rings[0].append(at + way * r * 0.10 + Vector3(0, rise, 0))
		rings[1].append(at + way * reach * 0.62 + Vector3(0, rise * 0.30, 0))
		rings[2].append(at + way * reach + Vector3(0, -drop * (rng.randf_range(0.85, 1.2) if tip else 0.45), 0))
	var mid := inner.lerp(outer, 0.35)
	for i in n:
		var j := (i + 1) % n
		var a := spin + TAU * i / n
		var b := spin + TAU * (i + 1) / n
		var na := Vector3(cos(a), 0.75, sin(a)).normalized()
		var nb := Vector3(cos(b), 0.75, sin(b)).normalized()
		var out := (na + nb) * 0.5
		for k in 2:
			var c0: Color = [inner, mid][k]
			var c1: Color = [mid, outer][k]
			tri(st, rings[k][i], rings[k][j], rings[k + 1][i], c0, c0, c1, out, [na, nb, na])
			tri(st, rings[k][j], rings[k + 1][j], rings[k + 1][i], c0, c1, c1, out, [nb, nb, na])


static func limb(st: SurfaceTool, path: Array, radii: Array, color: Color, sides := 6) -> void:
	for i in path.size() - 1:
		var dir := ((path[i + 1] as Vector3) - (path[i] as Vector3)).normalized()
		var u := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.UP).normalized()
		var v := u.cross(dir)
		for s in sides:
			var a := TAU * s / sides
			var b := TAU * (s + 1) / sides
			var na := u * cos(a) + v * sin(a)
			var nb := u * cos(b) + v * sin(b)
			var p0: Vector3 = path[i] + na * float(radii[i])
			var p1: Vector3 = path[i] + nb * float(radii[i])
			var p2: Vector3 = path[i + 1] + na * float(radii[i + 1])
			var p3: Vector3 = path[i + 1] + nb * float(radii[i + 1])
			tri(st, p0, p1, p2, color, color, color, na + nb, [na, nb, na])
			tri(st, p1, p3, p2, color, color, color, na + nb, [nb, nb, na])


## Um galho: folhagem em tenda, dentes de agulha na beirada e a neve pousada em cima,
## com espessura. `lift` sobe na saída do tronco, `droop` pesa a ponta.
static func bough(st: SurfaceTool, base: Vector3, way: Vector3, length: float, width: float, lift: float, droop: float, inner: Color, outer: Color, thick: float, rng: RandomNumberGenerator) -> void:
	var side := Vector3(-way.z, 0, way.x).normalized()
	var segs := 5
	var shape := [0.30, 0.82, 1.0, 0.84, 0.50, 0.10]
	var sway := rng.randf_range(-0.10, 0.10) * length
	var ridge: Array = []
	var wide: Array = []
	for i in segs + 1:
		var t := float(i) / segs
		ridge.append(base + way * length * t + side * sway * t * t + Vector3(0, length * (lift * t - droop * t * t), 0))
		wide.append(width * float(shape[i]) * rng.randf_range(0.88, 1.12))
	var up := (Vector3.UP + way * 0.45).normalized()
	for s: float in [-1.0, 1.0]:
		var lean := (up + side * s * 0.75).normalized()
		for i in segs:
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var c0 := inner.lerp(outer, t0 * 0.8)
			var c1 := inner.lerp(outer, t1 * 0.8)
			var e0: Vector3 = ridge[i] + side * s * wide[i] * 0.56 - Vector3(0, wide[i] * 0.30, 0)
			var e1: Vector3 = ridge[i + 1] + side * s * wide[i + 1] * 0.56 - Vector3(0, wide[i + 1] * 0.30, 0)
			var tooth: Vector3 = (e0 + e1) * 0.5 + side * s * maxf(wide[i], wide[i + 1]) * rng.randf_range(0.42, 0.62) + way * length * 0.13 - Vector3(0, width * rng.randf_range(0.24, 0.42), 0)
			tri(st, ridge[i], ridge[i + 1], e1, c0, c1, c1, lean, [up, up, lean])
			tri(st, ridge[i], e1, e0, c0, c1, c0, lean, [up, lean, lean])
			tri(st, e0, e1, tooth, c0, c1, outer, lean, [lean, lean, lean])
		tri(st, ridge[segs] - side * s * 0.01, ridge[segs] + side * s * wide[segs], ridge[segs] + way * length * 0.13 - Vector3(0, length * droop * 0.22, 0), outer, outer, outer, up, [up, lean, up])
	if thick <= 0.0:
		return
	# Neve: perfil arredondado, começa perto do tronco e acaba antes da ponta.
	var lit := Color("#f6fbff")
	var low := Color("#bcd9f0")
	var rows: Array = []
	var normals: Array = []
	for i in segs + 1:
		var t := float(i) / segs
		var w: float = float(wide[i]) * rng.randf_range(0.50, 0.70) * (0.55 if i == segs else 1.0)
		var h := thick * [0.75, 1.0, 1.1, 1.0, 0.8, 0.15][i] * rng.randf_range(0.8, 1.2) as float
		var at: Vector3 = ridge[i] - way * (length * 0.05 if i == segs else 0.0)
		rows.append([at - side * w - Vector3(0, w * 0.56 - 0.01, 0), at - side * w * 0.62 + Vector3(0, h * 0.62 - w * 0.22, 0), at + Vector3(0, h, 0), at + side * w * 0.62 + Vector3(0, h * 0.62 - w * 0.22, 0), at + side * w - Vector3(0, w * 0.56 - 0.01, 0)])
		var fall := Vector3.UP + way * (0.2 + t * 0.7)
		normals.append([(fall * 0.35 - side).normalized(), (fall - side * 0.7).normalized(), fall.normalized(), (fall + side * 0.7).normalized(), (fall * 0.35 + side).normalized()])
	var tones := [low, lit, lit, lit, low]
	for i in segs:
		for k in 4:
			var out: Vector3 = normals[i][k] + normals[i][k + 1]
			tri(st, rows[i][k], rows[i][k + 1], rows[i + 1][k], tones[k], tones[k + 1], tones[k], out, [normals[i][k], normals[i][k + 1], normals[i + 1][k]])
			tri(st, rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k], tones[k + 1], tones[k + 1], tones[k], out, [normals[i][k + 1], normals[i + 1][k + 1], normals[i + 1][k]])


## Montinho de neve no pé do tronco.
static func mound(st: SurfaceTool, r: float) -> void:
	limb(st, [Vector3(0, -0.25, 0), Vector3(0, 0.10, 0), Vector3(0, 0.30, 0), Vector3(0, 0.40, 0)], [r, r * 0.82, r * 0.45, r * 0.12], Color("#f1f8ff"), 10)


## Pinheiro galho a galho: andares desencontrados, ponta torta, neve pesando nos de baixo.
static func pine(seed_value: int, tall: float, wide: float, tiers := 8) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := start()
	var bend := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)) * tall * 0.09
	limb(st, [Vector3(0, -0.4, 0), Vector3(0, tall * 0.22, 0), Vector3(0, tall * 0.5, 0) + bend * 0.25], [tall * 0.034, tall * 0.023, tall * 0.013], Color("#54403a"), 7)
	limb(st, [Vector3(0, tall * 0.5, 0) + bend * 0.25, Vector3(0, tall * 0.7, 0) + bend * 0.49, Vector3(0, tall * 0.92, 0) + bend * 0.85], [tall * 0.013, tall * 0.010, tall * 0.006], Color("#2a5a58"), 6)
	mound(st, wide * 0.42)
	var spin := rng.randf() * TAU
	for i in tiers:
		var t := float(i) / (tiers - 1)
		var y := tall * lerpf(0.17, 0.90, pow(t, 0.90))
		var reach := wide * lerpf(1.0, 0.20, pow(t, 0.95))
		var count := roundi(lerpf(8.0, 4.0, t))
		spin += 2.4
		for k in count:
			var a := spin + TAU * (k + rng.randf_range(-0.16, 0.16)) / count
			var way := Vector3(cos(a), 0, sin(a))
			var length := reach * rng.randf_range(0.84, 1.14)
			var base := Vector3(0, y + rng.randf_range(-0.05, 0.05) * tall / tiers * 3.0, 0) + bend * pow(y / tall, 2.0) + way * tall * 0.012
			var green := Color("#1c5152").lerp(Color("#2f7a68"), rng.randf())
			bough(st, base, way, length, length * lerpf(0.40, 0.46, t), lerpf(0.10, 0.30, t), lerpf(0.62, 0.72, t), green.darkened(0.45), green, lerpf(0.17, 0.09, t) * wide / 2.2, rng)
	# Ponta com o último punhado de neve.
	var top := Vector3(0, tall * 0.90, 0) + bend * 0.85
	limb(st, [top, top + Vector3(0, tall * 0.05, 0) + bend * 0.08, top + Vector3(0, tall * 0.11, 0) + bend * 0.25], [wide * 0.06, wide * 0.05, 0.01], Color("#eff7ff"), 6)
	return done(st)


## Árvore de geada: tronco torto e cachos de ramos que choram, brancos em cima e azuis na ponta.
static func frost_tree(seed_value: int, tall: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := start()
	var bark := Color("#6a5c5a")
	var lean := Vector3(rng.randf_range(0.6, 1.3), 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
	var knee := Vector3(0, tall * 0.42, 0) + lean * 0.30
	var crown := Vector3(0, tall * 0.80, 0) + lean
	limb(st, [Vector3(0, -0.4, 0), Vector3(0, tall * 0.18, 0) - lean * 0.08, knee, crown], [tall * 0.055, tall * 0.040, tall * 0.030, tall * 0.014], bark, 8)
	mound(st, tall * 0.13)
	var heads: Array = [[crown, 1.0]]
	for i in 5:
		var a := TAU * i / 5.0 + rng.randf_range(-0.35, 0.35)
		var way := Vector3(cos(a), 0, sin(a))
		var from := knee.lerp(crown, rng.randf_range(0.15, 0.75))
		var at := from + way * tall * rng.randf_range(0.19, 0.27) + Vector3(0, tall * rng.randf_range(0.04, 0.14), 0)
		limb(st, [from, from.lerp(at, 0.5) + Vector3(0, tall * 0.035, 0), at], [tall * 0.020, tall * 0.014, tall * 0.007], bark, 6)
		heads.append([at, rng.randf_range(0.68, 0.86)])
	for head: Array in heads:
		var spin := rng.randf() * TAU
		var size := tall * 0.27 * float(head[1])
		for k in 8:
			var a := spin + TAU * (k + rng.randf_range(-0.2, 0.2)) / 8.0
			var inner := Color("#c5e4f5")
			var outer := Color("#6fb4da").lerp(Color("#8ccbe6"), rng.randf())
			bough(st, head[0], Vector3(cos(a), 0, sin(a)), size * rng.randf_range(0.85, 1.12), size * 0.42, rng.randf_range(0.35, 0.60), rng.randf_range(1.15, 1.55), inner, outer, 0.12 * size, rng)
		limb(st, [(head[0] as Vector3) - Vector3(0, 0.05, 0), (head[0] as Vector3) + Vector3(0, size * 0.10, 0), (head[0] as Vector3) + Vector3(0, size * 0.16, 0)], [size * 0.34, size * 0.25, 0.03], Color("#f4faff"), 9)
	return done(st)


## Árvore seca de galhos finos; a neve pousa pelo shader.
static func bare_tree(seed_value: int, tall: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := start()
	_branch(st, Vector3(0, -0.3, 0), Vector3(rng.randf_range(-0.2, 0.2), 1, rng.randf_range(-0.2, 0.2)).normalized(), tall * 0.38, tall * 0.045, 5, rng)
	mound(st, tall * 0.10)
	return done(st)


static func _branch(st: SurfaceTool, from: Vector3, dir: Vector3, length: float, r: float, left: int, rng: RandomNumberGenerator) -> void:
	var bend := (dir + Vector3(rng.randf_range(-0.3, 0.3), 0.12, rng.randf_range(-0.3, 0.3))).normalized()
	var mid := from + dir * length * 0.5
	var end := mid + bend * length * 0.5
	limb(st, [from, mid, end], [r, r * 0.8, r * 0.6], Color("#4f444c"), 6 if left > 2 else 4)
	# Fio de neve em cima dos galhos deitados.
	if absf(dir.y) < 0.86 and left > 1:
		var lift := Vector3(0, r * 0.55, 0)
		limb(st, [from + lift, mid + lift * 0.9, end + lift * 0.6], [r * 0.5, r * 0.75, r * 0.3], Color("#eef7ff"), 5)
	if left <= 1:
		return
	var spin := rng.randf() * TAU
	for i in (3 if left > 2 else 2):
		var a := spin + TAU * i / (3.0 if left > 2 else 2.0)
		var side := Vector3(cos(a), 0.35, sin(a))
		_branch(st, end - bend * 0.05, (bend * 0.75 + side * 0.75).normalized(), length * rng.randf_range(0.6, 0.78), r * 0.58, left - 1, rng)


static func bush(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := start()
	for i in 11:
		var a := i * 2.4
		var k := float(i) / 11.0
		var green := Color("#2f6f70").lerp(Color("#4a9490"), rng.randf())
		bough(st, Vector3(0, lerpf(0.20, 0.52, k), 0), Vector3(cos(a), 0, sin(a)), lerpf(0.85, 0.42, k) * rng.randf_range(0.85, 1.15), 0.32, 0.45, 0.75, green.darkened(0.4), green, 0.09, rng)
	return done(st)


## Tufo de lâminas geladas; `flower` põe hastes com flor lilás.
static func frost_grass(seed_value: int, flower := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := start()
	for i in 15:
		var a := rng.randf() * TAU
		var way := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-way.z, 0, way.x) * rng.randf_range(0.022, 0.04)
		var foot := way * rng.randf_range(0.02, 0.16)
		var h := rng.randf_range(0.26, 0.58)
		var mid := foot + way * h * 0.22 + Vector3(0, h * 0.62, 0)
		var tip := foot + way * h * 0.62 + Vector3(0, h, 0)
		var low := Color("#6fb2cc")
		var high := Color("#dff4ff")
		var out := (Vector3.UP * 0.8 + way * 0.4).normalized()
		tri(st, foot - side, foot + side, mid + side, low, low, Color("#a5d9ea"), out, [out, out, out])
		tri(st, foot - side, mid + side, mid - side, low, Color("#a5d9ea"), Color("#a5d9ea"), out, [out, out, out])
		tri(st, mid - side, mid + side, tip, Color("#a5d9ea"), Color("#a5d9ea"), high, out, [out, out, out])
	if flower:
		for i in 4:
			var at := Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.34, 0.5), rng.randf_range(-0.22, 0.22))
			limb(st, [Vector3(at.x * 0.5, 0, at.z * 0.5), at], [0.012, 0.01], Color("#4f8a8c"), 3)
			for k in 5:
				var b := TAU * k / 5.0
				var p := Vector3(cos(b), 0.35, sin(b)) * 0.085
				var s := Vector3(-sin(b), 0, cos(b)) * 0.04
				tri(st, at, at + p + s, at + p - s, Color("#5b62d8"), Color("#8f8cf2"), Color("#8f8cf2"), Vector3.UP, [Vector3.UP, Vector3.UP, Vector3.UP])
	return done(st)


## Face lapidada: moldura clara de geada e miolo fundo, um pouco para dentro. a-b embaixo, d-c em cima.
static func panel(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, rim_low: Color, rim_high: Color, low: Color, high: Color, edge: float, out: Vector3) -> void:
	var mid := (a + b + c + d) * 0.25
	var n := (c - a).cross(d - b).normalized()
	if n.dot(out) < 0.0:
		n = -n
	var q: Array = []
	for p: Vector3 in [a, b, c, d]:
		var way := mid - p
		q.append(p + way * clampf(edge * 1.5 / maxf(way.length(), 0.01), 0.04, 0.42) - n * edge * 0.35)
	var corners := [a, b, c, d]
	var rims := [rim_low, rim_low, rim_high, rim_high]
	var cores := [low, low, high, high]
	for i in 4:
		var j := (i + 1) % 4
		tri(st, corners[i], corners[j], q[i], rims[i], rims[j], rims[i], n)
		tri(st, corners[j], q[j], q[i], rims[j], rims[j], rims[i], n)
	tri(st, q[0], q[1], q[2], cores[0], cores[1], cores[2], n)
	tri(st, q[0], q[2], q[3], cores[0], cores[2], cores[3], n)


## Pingente: cone torto e gordo na raiz, de `at` para baixo.
static func icicle(st: SurfaceTool, at: Vector3, r: float, long: float, rng: RandomNumberGenerator, sides := 5) -> void:
	var sway := Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.08, 0.08)) * long
	var rs := [r * 1.25, r, r * 0.62, r * 0.34, 0.0]
	var ys := [0.10, -0.12, -0.42, -0.74, -1.0]
	var tones := [Color("#f4fbff"), Color("#c9ecfb"), Color("#8fd2ee"), Color("#b5e6f8"), Color("#f0fbff")]
	for k in 4:
		for s in sides:
			var a := TAU * s / sides
			var b := TAU * (s + 1) / sides
			var na := Vector3(cos(a), 0.15, sin(a))
			var nb := Vector3(cos(b), 0.15, sin(b))
			var top: Vector3 = at + sway * (float(k) / 4.0) + Vector3(0, long * float(ys[k]), 0)
			var low: Vector3 = at + sway * (float(k + 1) / 4.0) + Vector3(0, long * float(ys[k + 1]), 0)
			var p0 := top + Vector3(na.x, 0, na.z) * float(rs[k])
			var p1 := top + Vector3(nb.x, 0, nb.z) * float(rs[k])
			var p2 := low + Vector3(na.x, 0, na.z) * float(rs[k + 1])
			var p3 := low + Vector3(nb.x, 0, nb.z) * float(rs[k + 1])
			tri(st, p0, p1, p2, tones[k], tones[k], tones[k + 1], na + nb, [na, nb, na])
			if k < 3:
				tri(st, p1, p3, p2, tones[k], tones[k + 1], tones[k + 1], na + nb, [nb, nb, na])


## Coluna de rocha: faces quebradas em dois lances com degrau, fendas escuras, neve que
## transborda a beirada e pingentes nas altas. Também serve de placa de gelo.
static func prism(st: SurfaceTool, at: Vector3, r: float, h: float, rng: RandomNumberGenerator, low: Color, high: Color, cap := 0.3, sides := 6, taper := 0.82, lean := Vector3.ZERO) -> void:
	var spin := rng.randf() * TAU
	var stony := low.b < 0.62
	var dark := low.darkened(0.42) if stony else low
	var light := high.lightened(0.08)
	var ways: Array = []
	for i in sides:
		var a := spin + TAU * (i + rng.randf_range(-0.24, 0.24)) / sides
		ways.append(Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.84, 1.14))
	var cut := rng.randf_range(0.42, 0.66)
	var step := 0.90 if h > 0.9 else 0.98
	var rings: Array = []     # pé, cinta de baixo, cinta de cima (recuada), ombro, topo
	for lv: Array in [[1.06, -0.5, 0.0], [lerpf(1.0, taper, cut), h * cut, cut], [lerpf(1.0, taper, cut) * step, h * cut + minf(0.10, h * 0.1), cut], [taper, h * 0.93, 0.95], [taper * 0.90, h, 1.0]]:
		var ring: Array = []
		for i in sides:
			var wob := sin(i * 2.7 + spin) * 0.07 * h if lv[2] > 0.0 and lv[2] < 0.9 else 0.0
			ring.append(at + (ways[i] as Vector3) * r * float(lv[0]) + Vector3(0, float(lv[1]) + wob, 0) + lean * float(lv[2]))
		rings.append(ring)
	var top := at + Vector3(0, h, 0) + lean
	for i in sides:
		var j := (i + 1) % sides
		var out: Vector3 = ways[i] + ways[j]
		var tone := rng.randf_range(-0.16, 0.16)
		var m := low.lerp(high, 0.45)
		m = m.lightened(tone) if tone > 0.0 else m.darkened(-tone)
		var edge := minf(0.10 * r + 0.02, 0.16)
		panel(st, rings[0][i], rings[0][j], rings[1][j], rings[1][i], dark, light, dark.lerp(low, 0.5), m, edge, out)
		var ledge := Color("#e6f2fc") if stony else light
		tri(st, rings[1][i], rings[1][j], rings[2][i], ledge, ledge, ledge, out + Vector3(0, 2, 0))
		tri(st, rings[1][j], rings[2][j], rings[2][i], ledge, ledge, ledge, out + Vector3(0, 2, 0))
		panel(st, rings[2][i], rings[2][j], rings[3][j], rings[3][i], m.darkened(0.25), light, low.lerp(m, 0.4), high.lerp(m, 0.4), edge, out)
		tri(st, rings[3][i], rings[3][j], rings[4][i], light, light, light, out + Vector3(0, 1, 0))
		tri(st, rings[3][j], rings[4][j], rings[4][i], light, light, light, out + Vector3(0, 1, 0))
		tri(st, rings[4][i], rings[4][j], top, high, high, high, Vector3.UP)
	if cap <= 0.0:
		return
	# Neve: almofada torta que escorre pela beirada, com gomos entre as quinas.
	var white := Color("#f4faff")
	var shade := Color("#a9c9e8")
	var n := sides * 2
	var rows: Array = [[], [], [], []]
	var peak := top + Vector3(rng.randf_range(-0.2, 0.2) * r, cap * 1.05, rng.randf_range(-0.2, 0.2) * r)
	for i in n:
		var w: Vector3 = ways[i / 2] if i % 2 == 0 else ((ways[i / 2] as Vector3) + (ways[(i / 2 + 1) % sides] as Vector3)) * 0.52
		var sag := rng.randf_range(0.25, 1.0) * cap * 0.75
		var fat := rng.randf_range(1.02, 1.15)
		rows[0].append(top + w * r * taper * 0.95 - Vector3(0, sag, 0))
		rows[1].append(top + w * r * taper * fat + Vector3(0, cap * 0.10 - sag * 0.55, 0))
		rows[2].append(top + w * r * taper * fat * 0.93 + Vector3(0, cap * 0.55, 0))
		rows[3].append(top + w * r * taper * 0.52 + Vector3(0, cap * rng.randf_range(0.86, 1.0), 0))
	for i in n:
		var j := (i + 1) % n
		var wa := ((rows[1][i] as Vector3) - top) * Vector3(1, 0, 1)
		var wb := ((rows[1][j] as Vector3) - top) * Vector3(1, 0, 1)
		wa = wa.normalized()
		wb = wb.normalized()
		var lift := [-0.7, 0.15, 0.9, 3.0]
		var cols := [shade, Color("#dcebf9"), white, white]
		for k in 3:
			var n0 := (wa + Vector3(0, lift[k], 0)).normalized()
			var n1 := (wb + Vector3(0, lift[k], 0)).normalized()
			var n2 := (wa + Vector3(0, lift[k + 1], 0)).normalized()
			var n3 := (wb + Vector3(0, lift[k + 1], 0)).normalized()
			var face := n0 + n1 + n2 + n3
			tri(st, rows[k][i], rows[k][j], rows[k + 1][i], cols[k], cols[k], cols[k + 1], face, [n0, n1, n2])
			tri(st, rows[k][j], rows[k + 1][j], rows[k + 1][i], cols[k], cols[k + 1], cols[k + 1], face, [n1, n3, n2])
		tri(st, rows[3][i], rows[3][j], peak, white, white, white, Vector3.UP, [(wa + Vector3(0, 3, 0)).normalized(), (wb + Vector3(0, 3, 0)).normalized(), Vector3.UP])
		if stony and h > 1.3 and rng.randf() < 0.55:
			icicle(st, (rows[0][i] as Vector3).lerp(rows[0][j], rng.randf()) + wa * 0.03, minf(0.05 + r * 0.025, 0.10), rng.randf_range(0.25, 0.8) * minf(h * 0.35, 1.2), rng, 4)


## Montinho de neve torto em volta do pé de uma pedra ou lasca.
static func collar(st: SurfaceTool, at: Vector3, r: float, h: float, rng: RandomNumberGenerator, wide := 1.5) -> void:
	var n := 14
	var rows: Array = [[], [], []]
	for i in n:
		var a := TAU * i / n
		var way := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.85, 1.18)
		rows[0].append(at + way * r * wide - Vector3(0, 0.12, 0))
		rows[1].append(at + way * r * lerpf(1.0, wide, 0.45) + Vector3(0, h * rng.randf_range(0.35, 0.6), 0))
		rows[2].append(at + way * r * 0.75 + Vector3(0, h * rng.randf_range(0.8, 1.15), 0))
	var cols := [Color("#c3dbf1"), Color("#e6f2fd"), Color("#f6fbff")]
	for i in n:
		var j := (i + 1) % n
		var na := (((rows[0][i] as Vector3) - at) * Vector3(1, 0, 1)).normalized() * 0.55 + Vector3.UP * 0.8
		var nb := (((rows[0][j] as Vector3) - at) * Vector3(1, 0, 1)).normalized() * 0.55 + Vector3.UP * 0.8
		for k in 2:
			tri(st, rows[k][i], rows[k][j], rows[k + 1][i], cols[k], cols[k], cols[k + 1], na + nb, [na.normalized(), nb.normalized(), na.normalized()])
			tri(st, rows[k][j], rows[k + 1][j], rows[k + 1][i], cols[k], cols[k + 1], cols[k + 1], na + nb, [nb.normalized(), nb.normalized(), na.normalized()])


## Grupo de colunas de pedra em degrau, com neve acumulada no pé.
static func rocks(seed_value: int, size: float, count := 4, flat := 1.0) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := start()
	for i in count:
		var a := TAU * i / maxf(count - 1, 1.0) + rng.randf_range(-0.4, 0.4)
		var off := Vector3.ZERO if i == 0 else Vector3(cos(a), 0, sin(a)) * size * rng.randf_range(0.6, 0.85)
		var h := size * (1.35 if i == 0 else rng.randf_range(0.45, 1.0)) * flat
		var r := size * (0.62 if i == 0 else rng.randf_range(0.36, 0.55))
		var tip := Vector3(rng.randf_range(-0.10, 0.10), 0, rng.randf_range(-0.10, 0.10)) * h
		prism(st, off, r, h, rng, Color("#3d4f6b"), Color("#8296b2"), minf(0.12 + r * 0.24, 0.5), 5 + rng.randi() % 3, rng.randf_range(0.74, 0.92), tip)
	if size > 0.8:
		collar(st, Vector3.ZERO, size * 1.05, size * 0.22, rng, 1.4)
	return done(st)


## Cristal de gelo: tronco de faces desiguais lapidadas e ponta cortada em bisel, azul
## fundo no pé e quase branco na ponta.
static func shard(st: SurfaceTool, at: Vector3, r: float, h: float, lean: Vector3, rng: RandomNumberGenerator, snowy := true) -> void:
	var sides := 6
	var spin := rng.randf() * TAU
	var rings: Array = [[], [], [], []]
	var chisel := rng.randf() * TAU
	for i in sides:
		var a := spin + TAU * (i + rng.randf_range(-0.26, 0.26)) / sides
		var way := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.82, 1.12)
		var slant := cos(a - chisel) * 0.10
		rings[0].append(at + way * r * 0.86 - Vector3(0, 0.6, 0))
		rings[1].append(at + way * r + lean * 0.10 + Vector3(0, h * rng.randf_range(0.08, 0.16), 0))
		rings[2].append(at + way * r * 0.86 + lean * 0.62 + Vector3(0, h * (0.62 + slant + rng.randf_range(-0.05, 0.05)), 0))
		rings[3].append(at + way * r * 0.46 + lean * 0.86 + Vector3(0, h * (0.84 + slant * 0.7), 0))
	var apex := at + lean + Vector3(cos(chisel), 0, sin(chisel)) * r * 0.22 + Vector3(0, h, 0)
	var rim := Color("#b4e6f8")
	var frost := Color("#f4fcff") if snowy else Color("#dff8ff")
	var deep := Color("#083a7c")
	var body := Color("#1b7cbe")
	var clear := Color("#5cbce4")
	var edge := clampf(r * 0.11, 0.025, 0.14)
	for i in sides:
		var j := (i + 1) % sides
		var out: Vector3 = rings[1][i] + rings[1][j] - (at + lean * 0.10) * 2.0 + Vector3(0, 0.1, 0)
		var tone := rng.randf_range(-0.30, 0.30)      # cada face pega a luz de um jeito
		var c0 := deep.lerp(body, 0.35 + tone * 0.5)
		var c1 := body.lerp(clear, 0.40 + tone)
		var c2 := clear.lerp(frost, 0.25 + maxf(tone, 0.0))
		panel(st, rings[0][i], rings[0][j], rings[1][j], rings[1][i], deep, body, deep, c0, edge, out)
		panel(st, rings[1][i], rings[1][j], rings[2][j], rings[2][i], body.lerp(rim, 0.55), rim, c0, c1, edge, out)
		panel(st, rings[2][i], rings[2][j], rings[3][j], rings[3][i], rim, frost, c1, c2, edge * 0.8, out + Vector3(0, r, 0))
		tri(st, rings[3][i], rings[3][j], apex, frost, frost, frost, out + Vector3(0, r * 2.0, 0))


## Drusa: um cristal mestre, irmãos abertos em leque, miúdos no pé, neve e cacos.
static func shards(seed_value: int, size: float, count := 5) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := start()
	shard(st, Vector3.ZERO, size * 0.24, size, Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)) * size, rng)
	var spin := rng.randf() * TAU
	for i in count:
		var a := spin + TAU * i / count + rng.randf_range(-0.25, 0.25)
		var way := Vector3(cos(a), 0, sin(a))
		var h := size * rng.randf_range(0.34, 0.78)
		shard(st, way * size * rng.randf_range(0.20, 0.30), h * rng.randf_range(0.17, 0.26), h, way * h * rng.randf_range(0.25, 0.5), rng)
	for i in count + 2:
		var a := spin + 0.4 + TAU * i / (count + 2.0)
		var way := Vector3(cos(a), 0, sin(a))
		var h := size * rng.randf_range(0.10, 0.24)
		shard(st, way * size * rng.randf_range(0.36, 0.52), h * 0.26, h, way * h * rng.randf_range(0.3, 0.9), rng, false)
	collar(st, Vector3.ZERO, size * 0.34, size * 0.10, rng, 1.7)
	return done(st)
