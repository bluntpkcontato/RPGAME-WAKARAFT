extends RefCounted
## Arquitetura do Ermo: pedra aparelhada, telha de escama, torres, telhados e muralha.
## Castelo, muralha da vila, igreja e quartel saem todos daqui, com as mesmas texturas
## pintadas (tools/pintar_texturas_vila.py) em vez de foto de pedra.

const Craft = preload("res://scripts/world/village_craft.gd")
const Crystal = preload("res://scripts/world/travel_stone.gd")
const DIR := "res://assets/world/vila/"
const STONE_M := 4.0      # metros que uma volta da textura cobre
const SCALE_M := 2.56

const IVORY := "#e2d2b2"      # pedra do castelo
const SAND := "#c4b18e"       # muralha e prédios da vila
const SHADE := "#a99a86"      # pé das paredes
const TRIM := "#e3d6ba"
const ROYAL := "#4f7fe0"      # telhado do castelo
const GOLD := "#e8b844"
const CRIMSON := "#a8242f"

static var _mats := {}


## `flat`: a textura segue o UV da peça (torres e telhados); sem ele, projeta pelo mundo.
static func surface(file: String, tint: String, flat := false, double := false, period := 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%.2f" % [file, tint, flat, double, period]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(DIR + file + "_cor.png")
	m.albedo_color = Color(tint)
	m.normal_enabled = true
	m.normal_texture = load(DIR + file + "_nor.png")
	m.normal_scale = 0.75
	m.roughness = 0.9
	m.metallic_specular = 0.25
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if double:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not flat:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_triplanar_sharpness = 10.0
		m.uv1_scale = Vector3.ONE / (period if period > 0.0 else (SCALE_M if file == "escama" else STONE_M))
	_mats[key] = m
	return m


static func trim() -> StandardMaterial3D:
	return Craft.mat("", TRIM)


static func gold() -> StandardMaterial3D:
	return Craft.mat("iron", GOLD)


# --- Formas com UV ---------------------------------------------------------------

## Sólido de revolução com a textura dando `wraps` voltas inteiras; `period` é a altura dela em metros.
static func turned(parent: Node3D, material: Material, profile: Array, at: Vector3, segments: int, wraps: int, period: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normals: Array[Vector2] = []
	var run: Array[float] = [float(profile[0].y) if period == STONE_M else 0.0]
	for i in profile.size() - 1:
		var d: Vector2 = (profile[i + 1] as Vector2) - (profile[i] as Vector2)
		normals.append(Vector2(d.y, -d.x).normalized())
		run.append(run[i] + d.length())
	for i in profile.size() - 1:
		var n0 := normals[i]
		var n1 := normals[i]
		if i > 0 and normals[i - 1].dot(n0) > 0.64:
			n0 = (normals[i - 1] + normals[i]).normalized()
		if i < normals.size() - 1 and normals[i + 1].dot(n1) > 0.64:
			n1 = (normals[i + 1] + normals[i]).normalized()
		for s in segments:
			var quad: Array = []
			for corner: Array in [[i, n0, s], [i, n0, s + 1], [i + 1, n1, s], [i + 1, n1, s + 1]]:
				var a := TAU * float(corner[2]) / float(segments)
				var p: Vector2 = profile[corner[0]]
				var n: Vector2 = corner[1]
				quad.append([Vector3(sin(a) * p.x, p.y, -cos(a) * p.x), Vector3(sin(a) * n.x, n.y, -cos(a) * n.x),
						Vector2(-float(corner[2]) / segments * wraps, -run[corner[0]] / period)])
			for k: int in [0, 1, 2, 1, 3, 2]:
				st.set_normal(quad[k][1])
				st.set_uv(quad[k][2])
				st.add_vertex(quad[k][0])
	st.generate_tangents()
	return Craft._commit(parent, st, material, at)


## Águas de telhado: cada polígono convexo com as fiadas deitadas e a subida para o alto.
static func slopes(parent: Node3D, material: Material, faces: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in faces:
		var order := face.duplicate()
		var normal := ((order[2] as Vector3) - (order[0] as Vector3)).cross((order[1] as Vector3) - (order[0] as Vector3)).normalized()
		if normal.y < 0.0:
			order.reverse()
			normal = -normal
		var across := Vector3.UP.cross(normal).normalized()
		var up := normal.cross(across).normalized()
		for k in range(1, order.size() - 1):
			for p: Vector3 in [order[0], order[k], order[k + 1]]:
				st.set_normal(normal)
				st.set_uv(Vector2(p.dot(across), -p.dot(up)) / SCALE_M)
				st.add_vertex(p)
	st.generate_tangents()
	return Craft._commit(parent, st, material, Vector3.ZERO)


## Chapa recortada em (x, y) com espessura em z: o Craft.slab com as faces viradas para fora,
## para a pedra e o vitral pegarem luz (nele uma das faces sai escura).
static func panel(parent: Node3D, material: Material, outline: PackedVector2Array, thick: float, at := Vector3.ZERO) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(outline)
	var put := func(points: Array, normal: Vector3) -> void:
		var wound := ((points[1] as Vector3) - (points[0] as Vector3)).cross((points[2] as Vector3) - (points[0] as Vector3))
		if wound.dot(normal) > 0.0:
			points.reverse()      # no Godot a frente é horária
		for p: Vector3 in points:
			st.set_normal(normal)
			st.set_uv(Vector2(p.x + p.z, p.y))
			st.add_vertex(p)
	for side: float in [-1.0, 1.0]:
		for i in range(0, tris.size(), 3):
			put.call([0, 1, 2].map(func(k: int) -> Vector3: return Vector3(outline[tris[i + k]].x, outline[tris[i + k]].y, side * thick * 0.5)), Vector3(0, 0, side))
	var area := 0.0
	for i in outline.size():
		area += outline[i].cross(outline[(i + 1) % outline.size()])
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var d := (b - a).normalized() * signf(area)
		var n := Vector3(d.y, -d.x, 0)
		var t := thick * 0.5
		put.call([Vector3(a.x, a.y, -t), Vector3(b.x, b.y, -t), Vector3(a.x, a.y, t)], n)
		put.call([Vector3(b.x, b.y, -t), Vector3(b.x, b.y, t), Vector3(a.x, a.y, t)], n)
	return Craft._commit(parent, st, material, at)


## Telhado de duas águas, com cumeeira dourada e beiral. `half` = meia-largura e meio-comprimento.
static func gabled(parent: Node3D, at: Vector3, half: Vector2, rise: float, tint: String, along_x := false) -> void:
	var spot := func(x: float, y: float, z: float) -> Vector3: return at + (Vector3(z, y, x) if along_x else Vector3(x, y, z))
	var drop := 0.45
	var out := half.x + drop * half.x / rise * 0.9
	var faces: Array = []
	for s: float in [-1.0, 1.0]:
		faces.append([spot.call(s * out, -drop, -half.y), spot.call(s * out, -drop, half.y), spot.call(0.0, rise, half.y), spot.call(0.0, rise, -half.y)])
	slopes(parent, surface("escama", tint, true, true), faces)
	var wood := Craft.mat("wood", "#4e3019")
	for s: float in [-1.0, 1.0]:
		Craft.tube(parent, wood, [spot.call(s * out, -drop, -half.y), spot.call(s * out, -drop, half.y)], 0.11, 6)
		for e: float in [-half.y, half.y]:
			Craft.tube(parent, trim(), [spot.call(s * out, -drop, e), spot.call(0.0, rise, e)], 0.14, 6)
	Craft.tube(parent, gold(), [spot.call(0.0, rise + 0.05, -half.y - 0.1), spot.call(0.0, rise + 0.05, half.y + 0.1)], 0.15, 8)
	for e: float in [-half.y, half.y]:
		finial(parent, spot.call(0.0, rise + 0.1, e), 0.8)


## Telhado de quatro águas com a cumeeira ao longo do lado maior.
static func hipped(parent: Node3D, low: Vector3, high: Vector2, rise: float, tint: String) -> void:
	var x0 := low.x; var z0 := low.z; var x1 := high.x; var z1 := high.y; var y := low.y
	var w := x1 - x0
	var d := z1 - z0
	var inset := minf(w, d) * 0.5
	var r0 := Vector3(x0 + inset, y + rise, z0 + inset)
	var r1 := Vector3(x1 - inset, y + rise, z1 - inset)
	var a := Vector3(x0, y, z0); var b := Vector3(x1, y, z0); var c := Vector3(x1, y, z1); var e := Vector3(x0, y, z1)
	var faces := [[e, c, r1], [c, b, r0, r1], [b, a, r0], [a, e, r1, r0]] if d >= w else [[e, c, r1, r0], [c, b, r1], [b, a, r0, r1], [a, e, r0]]
	slopes(parent, surface("escama", tint, true, true), faces)
	for edge: Array in [[a, r0], [e, r1 if d >= w else r0], [b, r0 if d >= w else r1], [c, r1]]:
		Craft.tube(parent, trim(), edge, 0.11, 6)
	Craft.tube(parent, gold(), [r0, r1], 0.14, 8)
	for edge: Array in [[a, b], [b, c], [c, e], [e, a]]:
		Craft.tube(parent, Craft.mat("wood", "#4e3019"), edge, 0.11, 6)
	finial(parent, r0, 0.7)
	finial(parent, r1, 0.7)


## Pináculo dourado; com `flag` leva uma flâmula carmesim.
static func finial(parent: Node3D, at: Vector3, size: float, flag := false) -> void:
	Craft.lathe(parent, gold(), [Vector2(0.10, 0.0), Vector2(0.06, 0.16), Vector2(0.17, 0.34), Vector2(0.17, 0.46), Vector2(0.05, 0.62), Vector2(0.0, 1.25)].map(
			func(p: Vector2) -> Vector2: return p * size), at, 10)
	if flag:
		var top := at + Vector3(0, 1.15 * size, 0)
		var tip := top + Vector3(0, 1.1, 0)
		Craft.tube(parent, gold(), [top, tip], 0.03, 5)
		var rows: Array = [[], []]
		for i in 6:
			var t := i / 5.0
			var sway := Vector3(t * 1.35, sin(t * 5.0) * 0.08, sin(t * 6.0) * 0.12)
			rows[0].append(tip + sway + Vector3(0, -0.05 - t * 0.18, 0))
			rows[1].append(tip + sway + Vector3(0, -0.62 + t * 0.26, 0))
		Craft.cloth(parent, Craft.mat("cloth", CRIMSON), rows)


# --- Aberturas ---------------------------------------------------------------------

## Janela em arco. `panes`: cores do vitral; vazio = luz quente de vela.
static func window(parent: Node3D, at: Vector3, yaw: float, width: float, height: float, panes: Array = []) -> void:
	var n := Craft.node(parent, at, yaw)
	var spring := height * 0.5 - width * 0.5
	var outline := PackedVector2Array([Vector2(-width * 0.5, -height * 0.5), Vector2(width * 0.5, -height * 0.5)])
	for i in 11:      # ogiva
		var t := i / 10.0 * 2.0 - 1.0
		outline.append(Vector2(-t * width * 0.5, spring + (1.0 - pow(absf(t), 1.6)) * width * 0.78))
	if panes.is_empty():
		panel(n, _glow(), outline, 0.06, Vector3(0, 0, 0.03))
	else:
		for i in panes.size():
			var u0 := -0.5 + float(i) / panes.size()
			var u1 := -0.5 + float(i + 1) / panes.size()
			var strip := Geometry2D.intersect_polygons(outline, PackedVector2Array([Vector2(u0 * width, -height), Vector2(u1 * width, -height), Vector2(u1 * width, height), Vector2(u0 * width, height)]))
			for part: PackedVector2Array in strip:
				panel(n, _pane(panes[i]), part, 0.06, Vector3(0, 0, 0.03))
	var frame: Array = []
	for i in range(1, outline.size()):
		frame.append(Vector3(outline[i].x, outline[i].y, 0.08))
	frame.append(Vector3(outline[0].x, outline[0].y, 0.08))
	Craft.tube(n, trim(), frame, 0.09 if width > 0.7 else 0.06, 6)
	Craft.block(n, trim(), Vector3(width + 0.4, 0.16, 0.3), Vector3(0, -height * 0.5 - 0.04, 0.1), Vector3.ZERO, 0.04)
	var lead := Craft.mat("iron", "#3a3d49")
	if width > 0.7:
		Craft.tube(n, lead, [Vector3(0, -height * 0.5, 0.075), Vector3(0, spring + width * 0.74, 0.075)], 0.028, 5)
		for y: float in [-0.16, 0.2]:
			Craft.tube(n, lead, [Vector3(-width * 0.5, y * height, 0.075), Vector3(width * 0.5, y * height, 0.075)], 0.024, 5)


static func _glow() -> StandardMaterial3D:
	return _pane("#ffd98c", 0.55)


static func _pane(hex: String, glow := 0.30) -> StandardMaterial3D:
	var key := "pane|%s|%.2f" % [hex, glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = 0.25
		m.emission_enabled = true
		m.emission = Color(hex)
		m.emission_energy_multiplier = glow
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


# --- Torre -------------------------------------------------------------------------

## Torre redonda: pé alargado, faixas claras, mísulas e chapéu de escamas em sino.
## `opts`: roof (altura), tint, stone, flag, crown (ameias em vez de chapéu largo), windows, from (altura
## em que começa), low (nó que recebe o corpo até `cut`; o resto vai em `parent`).
static func tower(parent: Node3D, at: Vector3, r: float, h: float, opts := {}) -> void:
	var stone := surface("pedra", str(opts.get("stone", IVORY)), true)
	var wraps := maxi(1, roundi(TAU * r / STONE_M))
	var from := float(opts.get("from", 0.0))
	var roof := float(opts.get("roof", r * 2.9))
	var seg := maxi(14, int(r * 5.0) + 12)
	var cut := float(opts.get("cut", 0.0))
	var body := [Vector2(r * 1.22, 0.0), Vector2(r * 1.19, 0.55), Vector2(r * 1.03, 1.35), Vector2(r, 2.6), Vector2(r * 0.96, h - 0.9)] if from <= 0.0 \
			else [Vector2(r, from), Vector2(r * 0.97, h - 0.9)]
	if cut > 0.0:
		var low: Node3D = opts["low"]
		turned(low, stone, [body[0], body[1], body[2], body[3], Vector2(r * 0.99, cut)], at, seg, wraps, STONE_M)
		Craft.lathe(low, trim(), [Vector2(r * 1.05, cut - 0.14), Vector2(r * 1.05, cut), Vector2(0.0, cut + 0.01)], at, seg)
		turned(parent, stone, [Vector2(r * 0.99, cut), body[4]], at, seg, wraps, STONE_M)
	else:
		turned(parent, stone, body, at, seg, wraps, STONE_M)
	# Galeria sobre mísulas.
	var count := maxi(8, roundi(TAU * r * 1.1 / 0.72))
	for i in count:
		var a := TAU * i / count
		var d := Vector3(sin(a), 0, cos(a))
		Craft.block(parent, trim(), Vector3(0.24, 0.55, 0.42), at + d * r * 1.04 + Vector3(0, h - 0.98, 0), Vector3(0, rad_to_deg(a), 0), 0.07)
	turned(parent, stone, [Vector2(r * 0.9, h - 0.74), Vector2(r * 1.2, h - 0.72), Vector2(r * 1.2, h + 0.25)], at, seg, wraps, STONE_M)
	for band: float in [h - 0.72, h * 0.5] if from <= 0.0 else [h - 0.72]:
		var wide := r * (1.22 if band > h - 1.0 else 1.0)
		Craft.lathe(parent, trim(), [Vector2(wide - 0.05, band), Vector2(wide + 0.05, band + 0.05), Vector2(wide + 0.05, band + 0.17), Vector2(wide - 0.05, band + 0.22)], at, seg)
	var hat := r * 1.42
	var base := h + 0.12
	if bool(opts.get("crown", false)):
		Craft.lathe(parent, trim(), [Vector2(r * 1.24, h + 0.2), Vector2(r * 1.24, h + 0.34), Vector2(r * 0.8, h + 0.34)], at, seg)
		var teeth := maxi(8, roundi(TAU * r * 1.15 / 1.0))
		for i in teeth:
			var a := TAU * (i + 0.5) / teeth
			var d := Vector3(sin(a), 0, cos(a))
			Craft.block(parent, surface("pedra", str(opts.get("stone", IVORY))), Vector3(0.56, 0.62, 0.34), at + d * r * 1.08 + Vector3(0, h + 0.62, 0), Vector3(0, rad_to_deg(a), 0), 0.05)
			Craft.block(parent, trim(), Vector3(0.66, 0.13, 0.44), at + d * r * 1.08 + Vector3(0, h + 0.98, 0), Vector3(0, rad_to_deg(a), 0), 0.04)
		turned(parent, stone, [Vector2(r * 0.8, h + 0.3), Vector2(r * 0.8, h + 1.5)], at, seg, wraps, STONE_M)
		hat = r * 0.98
		base = h + 1.35
	if roof > 0.0:
		hat_roof(parent, at + Vector3(0, base, 0), hat, roof, str(opts.get("tint", ROYAL)), bool(opts.get("flag", false)))
	var windows := int(opts.get("windows", 4))
	for i in windows:
		var a := TAU * i / windows + float(opts.get("turn", PI * 0.25))
		var d := Vector3(sin(a), 0, cos(a))
		var size := clampf(r * 0.42, 0.42, 1.1)
		window(parent, at + d * (r * 0.97 - 0.02) + Vector3(0, h * 0.5 + minf(1.9, h * 0.22), 0) if from <= 0.0 else at + d * (r * 0.97) + Vector3(0, lerpf(from, h, 0.55), 0), a, size, size * 2.3)


## Chapéu em sino: beiral aberto que afina numa agulha.
static func hat_roof(parent: Node3D, at: Vector3, r: float, h: float, tint: String, flag := false, tip := true) -> void:
	var seg := maxi(14, int(r * 6.0) + 10)
	var wraps := maxi(2, roundi(TAU * r * 0.72 / SCALE_M))
	turned(parent, surface("escama", tint, true), [Vector2(r, 0.0), Vector2(r * 0.80, h * 0.10), Vector2(r * 0.60, h * 0.25), Vector2(r * 0.40, h * 0.46),
			Vector2(r * 0.20, h * 0.72), Vector2(r * 0.05, h)], at, seg, wraps, SCALE_M)
	Craft.lathe(parent, Craft.mat("wood", "#4e3019"), [Vector2(r * 0.55, 0.02), Vector2(r * 0.99, -0.05)], at, seg)      # forro do beiral
	Craft.lathe(parent, gold(), [Vector2(r * 0.97, -0.1), Vector2(r + 0.05, -0.05), Vector2(r + 0.05, 0.05), Vector2(r * 0.95, 0.09)], at, seg)
	if tip:
		Craft.lathe(parent, gold(), [Vector2(r * 0.13, h * 0.86), Vector2(r * 0.15, h * 0.88), Vector2(r * 0.10, h * 0.93)], at, 12)
		finial(parent, at + Vector3(0, h * 0.97, 0), clampf(r * 0.55, 0.6, 1.4), flag)


# --- Muralha -------------------------------------------------------------------------

## Um lance de muralha entre dois pontos: pé alargado, corpo, passadiço claro e ameias com chapéu.
## `ground` devolve a altura do chão em (x, z); o lance desce em degraus quando o chão cai.
static func rampart(parent: Node3D, a: Vector3, b: Vector3, h: float, thick: float, tint: String, ground := Callable(), merlons := true) -> Array[Transform3D]:
	var teeth: Array[Transform3D] = []      # onde vai cada ameia, para quem as desenha num MultiMesh
	var length := a.distance_to(b)
	var way := (b - a) / length
	var yaw := atan2(-way.z, way.x)
	var bays := maxi(1, roundi(length / 5.0)) if ground.is_valid() else 1
	var stone := surface("pedra", tint)
	var foot := surface("pedra", "#" + Color(tint).darkened(0.2).to_html(false))
	for i in bays:
		var p := a.lerp(b, float(i) / bays)
		var q := a.lerp(b, float(i + 1) / bays)
		var mid := (p + q) * 0.5
		var low := a.y
		var y := a.y
		if ground.is_valid():
			var g0 := float(ground.call(p.x, p.z))
			var g1 := float(ground.call(q.x, q.z))
			low = minf(g0, g1) - 0.3
			y = snappedf(maxf(g0, g1), 0.25)
		var span := p.distance_to(q)
		var n := Craft.node(parent, Vector3(mid.x, 0, mid.z), yaw)
		Craft.block(n, stone, Vector3(span, y + h - low, thick), Vector3(0, (y + h + low) * 0.5, 0), Vector3.ZERO, 0.0)
		Craft.block(n, foot, Vector3(span, y + 0.6 - low, thick + 0.36), Vector3(0, (y + 0.6 + low) * 0.5, 0), Vector3.ZERO, 0.0)
		Craft.block(n, trim(), Vector3(span, 0.16, thick + 0.34), Vector3(0, y + h + 0.02, 0), Vector3.ZERO, 0.05)
		Craft.solid(n, Vector3(0, (y + h + low) * 0.5, 0), Vector3(span, y + h - low, thick))
		if not ground.is_valid():
			var ribs := int(span / 5.0)
			for k in range(1, ribs):
				buttress(n, Vector3(-span * 0.5 + span * k / ribs, y, 0), thick, h, tint)
		else:
			buttress(n, Vector3(-span * 0.5, y, 0), thick, h, tint, low - y)
		var count := maxi(1, int(span / 1.35))
		for k in count:
			var x := -span * 0.5 + (k + 0.5) * span / count
			var spot := p + way * (x + span * 0.5)
			if minf(spot.distance_to(a), spot.distance_to(b)) < 2.7:
				continue      # nas pontas fica o disco da torre
			for s: float in [-1.0, 1.0] if thick > 1.4 else [0.0]:
				var deep := 0.36 if thick > 1.4 else thick * 0.72
				var at := Vector3(x, y + h + 0.42, s * (thick * 0.5 - 0.12))
				teeth.append(n.transform * Transform3D(Basis(), at))
				if not merlons:
					continue
				Craft.block(n, stone, Vector3(0.74, 0.66, deep), at, Vector3.ZERO, 0.04)
				Craft.block(n, trim(), Vector3(0.86, 0.13, deep + 0.12), at + Vector3(0, 0.39, 0), Vector3.ZERO, 0.045)
	return teeth


static func buttress(n: Node3D, at: Vector3, thick: float, h: float, tint: String, low := 0.0) -> void:
	for s: float in [-1.0, 1.0]:
		var z := s * (thick * 0.5 + 0.14)
		var tall := h - 0.55 - low
		Craft.block(n, surface("pedra", tint), Vector3(0.62, tall, 0.4), at + Vector3(0, low + tall * 0.5, z), Vector3.ZERO, 0.04)
		Craft.block(n, trim(), Vector3(0.74, 0.16, 0.52), at + Vector3(0, h - 0.5, z), Vector3.ZERO, 0.05)


# --- Enfeites ---------------------------------------------------------------------------

## Cristal lapidado (o mesmo dos marcos de viagem), que gira devagar.
static func gem(parent: Node3D, at: Vector3, radius: float, up: float, down: float, spin := 0.0) -> Node3D:
	var n := Craft.node(parent, at)
	n.set_meta("live", true)
	var mi := MeshInstance3D.new()
	mi.mesh = Crystal._gem_mesh(radius, up, down)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/travel_crystal.gdshader")
	m.set_shader_parameter("glow", 0.75)
	mi.material_override = m
	n.add_child(mi)
	if spin != 0.0 and DisplayServer.get_name() != "headless":
		var turn := n.create_tween().set_loops()
		turn.tween_property(n, "rotation:y", TAU, absf(spin)).from(0.0)
	return n


## Cavaleiro de pedra, de pé, com as mãos no punho da espada. Olha para +Z.
static func knight_statue(parent: Node3D, at: Vector3, yaw: float) -> void:
	var n := Craft.node(parent, at, yaw)
	var stone := Craft.mat("stone", "#e2d8c4")
	var dark := Craft.mat("stone", "#b8ad99")
	Craft.block(n, surface("pedra", SAND), Vector3(1.9, 2.0, 1.9), Vector3(0, 0.0, 0), Vector3.ZERO, 0.06)
	Craft.block(n, trim(), Vector3(2.15, 0.2, 2.15), Vector3(0, 1.06, 0), Vector3.ZERO, 0.06)
	Craft.block(n, surface("pedra", IVORY), Vector3(1.4, 0.5, 1.4), Vector3(0, 1.4, 0), Vector3.ZERO, 0.05)
	Craft.block(n, gold(), Vector3(0.9, 0.34, 0.06), Vector3(0, 0.62, 0.96), Vector3.ZERO, 0.02)
	var y := 1.65
	for s: float in [-1.0, 1.0]:
		Craft.tube(n, stone, [Vector3(s * 0.25, y, 0.0), Vector3(s * 0.23, y + 0.62, 0.05), Vector3(s * 0.17, y + 1.25, 0.0)], [0.16, 0.15, 0.2], 10)
		Craft.block(n, dark, Vector3(0.25, 0.16, 0.5), Vector3(s * 0.26, y + 0.08, 0.1), Vector3.ZERO, 0.06)
		Craft.ball(n, dark, Vector3(s * 0.23, y + 0.66, 0.13), 0.13)
		Craft.ball(n, dark, Vector3(s * 0.45, y + 2.1, 0.0), 0.26, Vector3(1.0, 0.85, 1.0))
		Craft.tube(n, stone, [Vector3(s * 0.47, y + 2.0, 0.02), Vector3(s * 0.5, y + 1.6, 0.2), Vector3(s * 0.07, y + 1.5, 0.5)], [0.13, 0.12, 0.1], 9)
	Craft.lathe(n, stone, [Vector2(0.42, 1.0), Vector2(0.33, 1.3), Vector2(0.42, 1.8), Vector2(0.4, 2.12), Vector2(0.16, 2.28), Vector2(0.13, 2.4)], Vector3(0, y, 0), 16)
	Craft.lathe(n, dark, [Vector2(0.44, 1.18), Vector2(0.46, 1.24), Vector2(0.42, 1.3)], Vector3(0, y, 0), 16)
	# Elmo fechado com penacho.
	Craft.lathe(n, stone, [Vector2(0.17, 2.34), Vector2(0.25, 2.42), Vector2(0.26, 2.68), Vector2(0.18, 2.88), Vector2(0.0, 2.95)], Vector3(0, y, 0), 14)
	Craft.block(n, dark, Vector3(0.36, 0.05, 0.1), Vector3(0, y + 2.65, 0.22), Vector3.ZERO, 0.01)
	Craft.tube(n, dark, [Vector3(0, y + 2.7, 0.2), Vector3(0, y + 3.06, 0.05), Vector3(0, y + 2.98, -0.25), Vector3(0, y + 2.6, -0.4)], [0.04, 0.1, 0.1, 0.03], 8)
	# Manto caído nas costas.
	var rows: Array = []
	for i in 6:
		var t := i / 5.0
		var row: Array = []
		for k in 7:
			var u := k / 3.0 - 1.0
			row.append(Vector3(u * (0.42 + t * 0.2), y + 2.15 - t * 2.0, -0.24 - t * 0.22 + sin(u * 7.0) * 0.045 * t))
		rows.append(row)
	Craft.cloth(n, Craft.mat("cloth", "#cfc4ae"), rows)
	# Espada fincada no pedestal.
	Craft.block(n, stone, Vector3(0.17, 1.35, 0.06), Vector3(0, y + 0.68, 0.52), Vector3.ZERO, 0.025)
	Craft.block(n, gold(), Vector3(0.62, 0.1, 0.12), Vector3(0, y + 1.38, 0.52), Vector3.ZERO, 0.03)
	Craft.tube(n, dark, [Vector3(0, y + 1.38, 0.52), Vector3(0, y + 1.72, 0.52)], 0.045, 7)
	Craft.ball(n, gold(), Vector3(0, y + 1.76, 0.52), 0.08)
	Craft.solid(n, Vector3(0, 1.3, 0), Vector3(2.0, 3.6, 2.0))


## Cipreste podado: três volumes de folha num vaso ou no chão.
static func cypress(parent: Node3D, at: Vector3, h: float) -> void:
	Craft.tube(parent, Craft.mat("wood", "#5a3d28"), [at - Vector3(0, 0.15, 0), at + Vector3(0, h * 0.22, 0)], [h * 0.036, h * 0.026], 8)
	# Uma chama só: tufos subindo em espiral, escuros na dobra e claros na ponta.
	const RINGS := 26
	const TURNS := 22
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var seed_ := at.x * 1.7 + at.z * 2.3
	for r in RINGS + 1:
		var t := float(r) / RINGS
		var body := h * 0.172 * pow(sin(PI * pow(lerpf(0.05, 1.0, t), 0.62)), 0.85)
		for k in TURNS + 1:
			var a := TAU * (k % TURNS) / TURNS
			var tuft := sin(a * 5.0 + t * 17.0 + seed_) * 0.5 + sin(a * 3.0 - t * 29.0 + seed_ * 1.9) * 0.3 + sin(a * 8.0 + t * 43.0) * 0.2
			var lift := tuft * (1.0 - t * 0.55)
			var radius := maxf(0.0, body * (1.0 + 0.17 * lift))
			var lean := Vector3(sin(seed_), 0, cos(seed_ * 1.3)) * h * 0.02 * t * t
			st.set_color(Color("#1f5230").lerp(Color("#5fa850"), clampf(0.42 + lift * 0.42 + t * 0.18, 0.0, 1.0)))
			st.set_uv(Vector2(float(k) / TURNS, t))
			st.add_vertex(at + lean + Vector3(cos(a) * radius, h * (0.13 + 0.87 * t) + lift * h * 0.012, sin(a) * radius))
	for r in RINGS:
		for k in TURNS:
			var i0 := r * (TURNS + 1) + k
			var i1 := i0 + TURNS + 1
			for index: int in [i0, i0 + 1, i1, i0 + 1, i1 + 1, i1]:
				st.add_index(index)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _leafy()
	parent.add_child(mi)
	Craft.solid(parent, at + Vector3(0, 1.0, 0), Vector3(0.6, 2.0, 0.6))


static func _leafy() -> StandardMaterial3D:
	if not _mats.has("leafy"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.9
		m.metallic_specular = 0.2
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["leafy"] = m
	return _mats["leafy"]


## Coluna de encosto: base quadrada, fuste com barriga e capitel. `h` é onde o arco nasce.
static func column(parent: Node3D, at: Vector3, h: float, r: float) -> void:
	Craft.block(parent, trim(), Vector3(r * 3.0, 0.5, r * 3.0), at + Vector3(0, 0.1, 0), Vector3.ZERO, 0.04)
	Craft.lathe(parent, trim(), [Vector2(r * 1.4, 0.35), Vector2(r * 1.4, 0.43), Vector2(r * 1.08, 0.52), Vector2(r * 1.1, h * 0.4), Vector2(r * 0.95, h - 0.42),
			Vector2(r * 1.12, h - 0.38), Vector2(r * 1.12, h - 0.32), Vector2(r * 0.98, h - 0.29), Vector2(r * 1.5, h - 0.12)], at, 14)
	Craft.block(parent, trim(), Vector3(r * 3.2, 0.16, r * 3.2), at + Vector3(0, h - 0.05, 0), Vector3.ZERO, 0.04)
	Craft.solid(parent, at + Vector3(0, h * 0.5, 0), Vector3(r * 2.2, h, r * 2.2))
