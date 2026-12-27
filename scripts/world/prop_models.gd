extends RefCounted
## Objetos que se repetem pelo mapa: baú, barril, saca, caixote e a armação das
## bancas. Cada um é montado uma vez, fundido numa malha só (uma superfície por
## material) e reaproveitado por todas as cópias.
##
## Frente em +Z local, base em y = 0.

const Craft = preload("res://scripts/world/village_craft.gd")

static var _cache := {}

## Dobradiça da tampa do baú: a tampa abre girando o nó "Lid" em x (ângulo negativo).
const CHEST_HINGE := Vector3(0.0, 0.575, -0.365)


# --- Fusão -------------------------------------------------------------------

static func _cached(key: String, builder: Callable) -> ArrayMesh:
	if not _cache.has(key):
		var temp := Node3D.new()
		builder.call(temp)
		_cache[key] = _merge(temp)
		temp.free()
	return _cache[key]


static func _collect(node: Node, xf: Transform3D, groups: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var turn := xf.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			var material := mi.get_active_material(s)
			var arrays := mi.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var has_uv: bool = arrays[Mesh.ARRAY_TEX_UV] != null and not (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).is_empty()
			if not groups.has(material):
				groups[material] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "i": PackedInt32Array()}
			var g: Dictionary = groups[material]
			var base: int = (g.v as PackedVector3Array).size()
			for i in points.size():
				g.v.append(xf * points[i])
				g.n.append((turn * normals[i]).normalized())
				g.uv.append((arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[i] if has_uv else Vector2.ZERO)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			if indices == null or (indices as PackedInt32Array).is_empty():
				for i in points.size():
					g.i.append(base + i)
			else:
				for i: int in indices:
					g.i.append(base + i)
	for child in node.get_children():
		_collect(child, xf * (child as Node3D).transform if child is Node3D else xf, groups)


static func _merge(root: Node3D) -> ArrayMesh:
	var groups := {}
	_collect(root, Transform3D.IDENTITY, groups)
	var mesh := ArrayMesh.new()
	for material: Material in groups:
		var g: Dictionary = groups[material]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.v
		arrays[Mesh.ARRAY_NORMAL] = g.n
		arrays[Mesh.ARRAY_TEX_UV] = g.uv
		arrays[Mesh.ARRAY_INDEX] = g.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


static func _place(parent: Node3D, mesh: ArrayMesh, at := Vector3.ZERO, label := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if label != "":
		mi.name = label
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	return mi


# --- Sólidos convexos --------------------------------------------------------

static func _convex(parent: Node3D, material: Material, faces: Array) -> void:
	var middle := Vector3.ZERO
	var count := 0
	for face: Array in faces:
		for p: Vector3 in face:
			middle += p
			count += 1
	middle /= float(count)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in faces:
		var centre := Vector3.ZERO
		for p: Vector3 in face:
			centre += p
		centre /= float(face.size())
		var normal := Vector3.ZERO
		for k in range(1, face.size() - 1):
			normal += ((face[k] as Vector3) - (face[0] as Vector3)).cross((face[k + 1] as Vector3) - (face[0] as Vector3))
		normal = normal.normalized()
		var order: Array = face.duplicate()
		if normal.dot(centre - middle) < 0.0:
			normal = -normal
		else:
			order.reverse()   # frente = sentido horário
		for k in range(1, order.size() - 1):
			for p: Vector3 in [order[0], order[k], order[k + 1]]:
				Craft._vert(st, p, normal)
	Craft._commit(parent, st, material, Vector3.ZERO)


## Prisma deitado em x: `section` é um polígono convexo em (z, y).
static func _prism(parent: Node3D, material: Material, section: Array, x0: float, x1: float) -> void:
	var faces: Array = []
	for x: float in [x0, x1]:
		var cap: Array = []
		for p: Vector2 in section:
			cap.append(Vector3(x, p.y, p.x))
		faces.append(cap)
	for i in section.size():
		var a: Vector2 = section[i]
		var b: Vector2 = section[(i + 1) % section.size()]
		faces.append([Vector3(x0, a.y, a.x), Vector3(x0, b.y, b.x), Vector3(x1, b.y, b.x), Vector3(x1, a.y, a.x)])
	_convex(parent, material, faces)


## Placa de frente: polígono convexo em (x, y) com espessura em z.
static func _plate(parent: Node3D, material: Material, outline: Array, thickness: float, at: Vector3) -> void:
	var faces: Array = []
	for side: float in [-0.5, 0.5]:
		var cap: Array = []
		for p: Vector2 in outline:
			cap.append(at + Vector3(p.x, p.y, side * thickness))
		faces.append(cap)
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		var z := Vector3(0, 0, thickness * 0.5)
		faces.append([at + Vector3(a.x, a.y, 0) - z, at + Vector3(b.x, b.y, 0) - z, at + Vector3(b.x, b.y, 0) + z, at + Vector3(a.x, a.y, 0) + z])
	_convex(parent, material, faces)


# --- Baú ---------------------------------------------------------------------

## `royal`: madeira vermelha com ferragens douradas (quartos do castelo).
static func chest(parent: Node3D, royal := false) -> Node3D:
	var root := Craft.node(parent)
	root.name = "ChestModel"
	_place(root, _cached("chest_body|%s" % royal, _chest_body.bind(royal)), Vector3.ZERO, "Body")
	var lid := Craft.node(root, CHEST_HINGE)
	lid.name = "Lid"
	chest_lid(lid, royal)
	return root


const LID_OPEN := -1.15


## Abre ou fecha a tampa do baú montado dentro de `holder`. Pode ser chamada a
## todo quadro: só age quando o estado muda.
static func set_chest_open(holder: Node, open: bool, animate := true) -> void:
	var lid := holder.get_node_or_null("ChestModel/Lid") as Node3D
	if lid == null or lid.get_meta("open", false) == open:
		return
	lid.set_meta("open", open)
	var angle := LID_OPEN if open else 0.0
	if animate and lid.is_inside_tree():
		var sm := lid.get_node_or_null("/root/SoundManager")
		if sm != null and open:
			sm.call("play_3d", "chest_open", lid.global_position, 16.0)
		var tween := lid.create_tween()
		tween.tween_property(lid, "rotation:x", angle, 0.55).set_trans(Tween.TRANS_BACK if open else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		lid.rotation.x = angle


## Só a tampa, com a origem na dobradiça de trás.
static func chest_lid(parent: Node3D, royal := false) -> MeshInstance3D:
	return _place(parent, _cached("chest_lid|%s" % royal, _chest_lid.bind(royal)))


static func _chest_palette(royal: bool) -> Dictionary:
	return {
		"plank": Craft.mat("wood", "#8c3b30" if royal else "#a86f3a"),
		"plank_b": Craft.mat("wood", "#7c322b" if royal else "#94602f"),
		"dark": Craft.mat("wood", "#3f2416" if royal else "#54351e"),
		"core": Craft.mat("plain", "#22150d"),
		"metal": Craft.mat("iron", "#d8a53f" if royal else "#4d525d"),
		"stud": Craft.mat("iron", "#f6d37a" if royal else "#8d93a0"),
		"brass": Craft.mat("iron", "#f2c45a"),
	}


static func _chest_body(root: Node3D, royal: bool) -> void:
	var c := _chest_palette(royal)
	Craft.block(root, c.core, Vector3(1.04, 0.3, 0.66), Vector3(0, 0.27, 0), Vector3.ZERO, 0.01)
	# Ouro lá dentro: só aparece com a tampa aberta.
	var rng := RandomNumberGenerator.new()
	rng.seed = 977
	for i in 90:
		var x := rng.randf_range(-0.45, 0.45)
		var z := rng.randf_range(-0.25, 0.25)
		var heap := 0.43 + 0.09 * maxf(0.0, 1.0 - Vector2(x / 0.45, z / 0.28).length()) + rng.randf_range(-0.012, 0.012)
		Craft.lathe(root, c.brass, [Vector2(0.0, 0.0), Vector2(0.055, 0.0), Vector2(0.055, 0.014), Vector2(0.0, 0.014)], Vector3(x, heap, z), 8).rotation = Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
	Craft.block(root, c.brass, Vector3(0.94, 0.02, 0.56), Vector3(0, 0.425, 0), Vector3.ZERO, 0.005)
	for row in 3:
		var y := 0.19 + row * 0.146
		var tone: Material = c.plank if row != 1 else c.plank_b
		for side: float in [-1.0, 1.0]:
			Craft.block(root, tone, Vector3(1.08, 0.137, 0.05), Vector3(0, y, side * 0.335), Vector3.ZERO, 0.016)
			Craft.block(root, tone, Vector3(0.05, 0.137, 0.64), Vector3(side * 0.525, y, 0), Vector3.ZERO, 0.016)
	# Base saliente, pés e aro do bocal.
	Craft.block(root, c.dark, Vector3(1.15, 0.075, 0.77), Vector3(0, 0.11, 0), Vector3.ZERO, 0.025)
	for x: float in [-0.49, 0.49]:
		for z: float in [-0.31, 0.31]:
			Craft.block(root, c.metal, Vector3(0.18, 0.09, 0.17), Vector3(x, 0.045, z), Vector3.ZERO, 0.035)
	for side: float in [-1.0, 1.0]:
		Craft.block(root, c.metal, Vector3(1.15, 0.052, 0.05), Vector3(0, 0.562, side * 0.36), Vector3.ZERO, 0.014)
		Craft.block(root, c.metal, Vector3(0.05, 0.052, 0.72), Vector3(side * 0.55, 0.562, 0), Vector3.ZERO, 0.014)
	# Cantoneiras em L e cintas da frente, com rebites.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			Craft.block(root, c.metal, Vector3(0.13, 0.43, 0.022), Vector3(sx * 0.492, 0.345, sz * 0.368), Vector3.ZERO, 0.007)
			Craft.block(root, c.metal, Vector3(0.022, 0.43, 0.11), Vector3(sx * 0.558, 0.345, sz * 0.312), Vector3.ZERO, 0.007)
			for y: float in [0.19, 0.345, 0.5]:
				Craft.ball(root, c.stud, Vector3(sx * 0.492, y, sz * 0.381), 0.019)
				Craft.ball(root, c.stud, Vector3(sx * 0.571, y, sz * 0.312), 0.019)
	for x: float in [-0.27, 0.27]:
		for sz: float in [-1.0, 1.0]:
			Craft.block(root, c.metal, Vector3(0.095, 0.43, 0.022), Vector3(x, 0.345, sz * 0.37), Vector3.ZERO, 0.007)
			for y: float in [0.19, 0.5]:
				Craft.ball(root, c.stud, Vector3(x, y, sz * 0.383), 0.019)
	# Fechadura em escudo com buraco de chave.
	_plate(root, c.brass, [Vector2(-0.105, 0.075), Vector2(0.105, 0.075), Vector2(0.105, -0.045), Vector2(0.0, -0.125), Vector2(-0.105, -0.045)], 0.035, Vector3(0, 0.485, 0.387))
	Craft.ball(root, c.core, Vector3(0, 0.49, 0.405), 0.027, Vector3(1, 1, 0.35))
	Craft.block(root, c.core, Vector3(0.018, 0.055, 0.01), Vector3(0, 0.452, 0.406), Vector3.ZERO, 0.003)
	# Argolas laterais.
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.11, 0.11]:
			Craft.block(root, c.metal, Vector3(0.03, 0.08, 0.06), Vector3(side * 0.56, 0.4, z), Vector3.ZERO, 0.008)
		Craft.tube(root, c.stud, Craft.arc_points(Vector3(side * 0.578, 0.4, -0.11), Vector3(side * 0.66, 0.2, 0), Vector3(side * 0.578, 0.4, 0.11), 10), 0.019, 7)


## Faixa curva da tampa entre os ângulos a0 e a1 (0 = frente, PI = fundo).
static func _arc_piece(parent: Node3D, material: Material, a0: float, a1: float, outer: float, inner: float, x0: float, x1: float) -> void:
	var p := func(a: float, grow: float) -> Vector2:
		return Vector2(0.365 + cos(a) * (0.372 + grow), 0.012 + sin(a) * (0.3 + grow))
	_prism(parent, material, [p.call(a0, outer), p.call(a1, outer), p.call(a1, inner), p.call(a0, inner)], x0, x1)


static func _chest_lid(root: Node3D, royal: bool) -> void:
	var c := _chest_palette(royal)
	for i in 7:
		_arc_piece(root, c.plank if i % 2 == 0 else c.plank_b, PI * i / 7.0 + 0.014, PI * (i + 1) / 7.0 - 0.014, 0.0, -0.048, -0.54, 0.54)
	# Miolo escuro (aparece nas frestas) e tampos das pontas.
	var half: Array = []
	var end: Array = []
	for i in 13:
		var a := PI * i / 12.0
		half.append(Vector2(0.365 + cos(a) * 0.33, 0.012 + sin(a) * 0.256))
		end.append(Vector2(0.365 + cos(a) * 0.362, 0.012 + sin(a) * 0.29))
	_prism(root, c.core, half, -0.5, 0.5)
	for side: float in [-1.0, 1.0]:
		_prism(root, c.dark, end, side * 0.5, side * 0.548)
	# Aros das pontas e cintas, contínuos com os do corpo.
	for band: Array in [[-0.563, -0.505], [0.505, 0.563], [-0.318, -0.222], [0.222, 0.318]]:
		for i in 14:
			_arc_piece(root, c.metal, PI * i / 14.0, PI * (i + 1) / 14.0, 0.017, -0.022, band[0], band[1])
	for x: float in [-0.534, -0.27, 0.27, 0.534]:
		for k: float in [0.14, 0.32, 0.5, 0.68]:
			var a := PI * k
			Craft.ball(root, c.stud, Vector3(x, 0.012 + sin(a) * 0.319, 0.365 + cos(a) * 0.391), 0.018)
	for z: float in [0.0, 0.73]:
		Craft.block(root, c.metal, Vector3(1.15, 0.055, 0.05), Vector3(0, 0.018, z), Vector3.ZERO, 0.014)
	# Aldrava que desce sobre a fechadura.
	Craft.block(root, c.brass, Vector3(0.085, 0.14, 0.03), Vector3(0, -0.005, 0.765), Vector3.ZERO, 0.012)
	Craft.ball(root, c.brass, Vector3(0, 0.05, 0.785), 0.03)


# --- Barril ------------------------------------------------------------------

static func barrel(parent: Node3D, height := 0.92, open_top := false) -> MeshInstance3D:
	return _place(parent, _cached("barrel|%.3f|%s" % [height, open_top], _barrel.bind(height, open_top)))


static func _barrel(root: Node3D, height: float, open_top: bool) -> void:
	var k := height / 0.92
	var profile := [Vector2(0.318, 0.0), Vector2(0.375, 0.17 * k), Vector2(0.41, 0.38 * k), Vector2(0.41, 0.54 * k), Vector2(0.375, 0.75 * k), Vector2(0.318, height)]
	var woods := [Craft.mat("wood", "#9a6638"), Craft.mat("wood", "#87562e")]
	var at := func(r: float, a: float, y: float) -> Vector3: return Vector3(sin(a) * r, y, -cos(a) * r)
	# Aduelas separadas, uma a uma.
	for s in 16:
		var a0 := TAU * s / 16.0 + 0.012
		var a1 := TAU * (s + 1) / 16.0 - 0.012
		for i in profile.size() - 1:
			var p: Vector2 = profile[i]
			var q: Vector2 = profile[i + 1]
			var o0: Vector3 = at.call(p.x, a0, p.y)
			var o1: Vector3 = at.call(p.x, a1, p.y)
			var o2: Vector3 = at.call(q.x, a1, q.y)
			var o3: Vector3 = at.call(q.x, a0, q.y)
			var i0: Vector3 = at.call(p.x - 0.038, a0, p.y)
			var i1: Vector3 = at.call(p.x - 0.038, a1, p.y)
			var i2: Vector3 = at.call(q.x - 0.038, a1, q.y)
			var i3: Vector3 = at.call(q.x - 0.038, a0, q.y)
			_convex(root, woods[s % 2], [[o0, o1, o2, o3], [i0, i1, i2, i3], [o0, o3, i3, i0], [o1, o2, i2, i1], [o0, o1, i1, i0], [o3, o2, i2, i3]])
	var core: Array = []
	for p: Vector2 in profile:
		core.append(Vector2(p.x - 0.022, clampf(p.y, 0.012, height - 0.012)))
	Craft.lathe(root, Craft.mat("plain", "#3a2414"), core, Vector3.ZERO, 16)
	Craft.lathe(root, woods[1], [Vector2(0.0, 0.02), Vector2(0.3, 0.02)], Vector3.ZERO, 16)
	if not open_top:
		# Tampa de tábuas, rebaixada dentro do aro, com a rolha.
		Craft.lathe(root, Craft.mat("plain", "#2c1c10"), [Vector2(0.29, height - 0.066), Vector2(0.0, height - 0.066)], Vector3.ZERO, 16)
		var x := -0.275
		var n := 0
		while x < 0.26:
			var next := minf(x + 0.11, 0.275)
			var z0 := sqrt(maxf(0.0784 - x * x, 0.004))
			var z1 := sqrt(maxf(0.0784 - next * next, 0.004))
			var corners := [Vector2(x + 0.005, -z0), Vector2(next - 0.005, -z1), Vector2(next - 0.005, z1), Vector2(x + 0.005, z0)]
			var faces: Array = []
			for y: float in [height - 0.066, height - 0.042]:
				var cap: Array = []
				for c: Vector2 in corners:
					cap.append(Vector3(c.x, y, c.y))
				faces.append(cap)
			for i in 4:
				var a: Vector2 = corners[i]
				var b: Vector2 = corners[(i + 1) % 4]
				faces.append([Vector3(a.x, height - 0.066, a.y), Vector3(b.x, height - 0.066, b.y), Vector3(b.x, height - 0.042, b.y), Vector3(a.x, height - 0.042, a.y)])
			_convex(root, woods[n % 2], faces)
			x = next
			n += 1
		Craft.lathe(root, Craft.mat("wood", "#5a3a20"), [Vector2(0.0, 0.0), Vector2(0.045, 0.0), Vector2(0.035, 0.03), Vector2(0.0, 0.034)], Vector3(0.1, height - 0.042, 0.08), 10)
	# Arcos de ferro com rebite.
	var iron := Craft.mat("iron", "#474b55")
	for hoop: Vector3 in [Vector3(0.337, 0.055, 0.075), Vector3(0.404, 0.3, 0.06), Vector3(0.404, 0.62, 0.06), Vector3(0.337, 0.865, 0.075)]:
		var y := hoop.y * k
		var h := hoop.z * 0.5
		Craft.lathe(root, iron, [Vector2(hoop.x - 0.016, y - h - 0.008), Vector2(hoop.x + 0.016, y - h), Vector2(hoop.x + 0.016, y + h), Vector2(hoop.x - 0.016, y + h + 0.008)], Vector3.ZERO, 16)
		Craft.ball(root, Craft.mat("iron", "#9096a3"), at.call(hoop.x + 0.016, PI * 0.75, y), 0.018)


# --- Saca --------------------------------------------------------------------

static func sack(parent: Node3D) -> MeshInstance3D:
	return _place(parent, _cached("sack", _sack))


## Ponto da lona: barriga torta, pregas no pescoço e boca franzida.
static func _sack_point(r: float, y: float, a: float, grow := 0.0) -> Vector3:
	var belly := clampf(1.0 - y / 0.42, 0.0, 1.0)
	var neck := clampf(1.0 - absf(y - 0.53) / 0.13, 0.0, 1.0)
	var mouth := clampf((y - 0.59) / 0.07, 0.0, 1.0)
	var wobble := 1.0 + belly * (0.075 * sin(a * 2.0 + 0.6) + 0.04 * sin(a * 5.0 + y * 13.0)) + neck * 0.14 * sin(a * 9.0) + mouth * 0.11 * sin(a * 5.0 + 0.4)
	var lift := mouth * 0.014 * sin(a * 5.0 + 2.0)
	var radius := r * wobble + grow
	return Vector3(sin(a) * radius, y + lift, -cos(a) * radius)


static func _sack(root: Node3D) -> void:
	var profile := [Vector2(0.0, 0.0), Vector2(0.23, 0.005), Vector2(0.305, 0.06), Vector2(0.318, 0.15), Vector2(0.292, 0.27), Vector2(0.235, 0.38),
			Vector2(0.14, 0.48), Vector2(0.09, 0.54), Vector2(0.092, 0.575), Vector2(0.14, 0.645), Vector2(0.155, 0.675), Vector2(0.125, 0.665), Vector2(0.06, 0.62), Vector2(0.0, 0.605)]
	var segments := 36
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in profile.size() - 1:
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[i + 1]
		for s in segments:
			var a0 := TAU * float(s) / segments
			var a1 := TAU * float(s + 1) / segments
			var quad := [_sack_point(p0.x, p0.y, a0), _sack_point(p0.x, p0.y, a1), _sack_point(p1.x, p1.y, a0), _sack_point(p1.x, p1.y, a1)]
			for k: int in [0, 1, 2, 1, 3, 2]:
				st.set_uv(Vector2.ZERO)
				st.add_vertex(quad[k])
	st.generate_normals()
	Craft._commit(root, st, Craft.mat("plain", "#bd9a62"), Vector3.ZERO)
	var rope := Craft.mat("plain", "#6e4f2c")
	for y: float in [0.546, 0.572]:
		Craft.tube(root, rope, Craft.circle_points(Vector3(0, y, 0), 0.104, 0.0, TAU, 24), 0.014, 6)
	Craft.ball(root, rope, Vector3(0.03, 0.56, 0.112), 0.028)
	Craft.tube(root, rope, [Vector3(0.03, 0.56, 0.115), Vector3(0.07, 0.5, 0.165), Vector3(0.09, 0.41, 0.225)], [0.013, 0.012, 0.018], 6)
	Craft.tube(root, rope, [Vector3(0.02, 0.56, 0.115), Vector3(0.0, 0.49, 0.17), Vector3(-0.025, 0.43, 0.215)], [0.013, 0.012, 0.018], 6)
	# Costura na lateral.
	var seam := Craft.mat("plain", "#8d6c42")
	for i in range(1, 5):
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[i + 1]
		for t: float in [0.15, 0.65]:
			var p := p0.lerp(p1, t)
			var mid := _sack_point(p.x, p.y, 2.25, 0.008)
			var side := Vector3(cos(2.25), 0, sin(2.25)) * 0.028
			Craft.tube(root, seam, [mid - side, mid + side], 0.007, 4)


# --- Caixote -----------------------------------------------------------------

static func crate(parent: Node3D, size: float) -> MeshInstance3D:
	var mi := _place(parent, _cached("crate", _crate))
	mi.scale = Vector3.ONE * size
	return mi


## Cubo de lado 1 com tábuas, moldura, travessa na diagonal e pregos.
static func _crate(root: Node3D) -> void:
	var boards := [Craft.mat("wood", "#b08a56"), Craft.mat("wood", "#9c7746")]
	var frame := Craft.mat("wood", "#6b4a2c")
	var nail := Craft.mat("iron", "#3d4048")
	Craft.block(root, Craft.mat("plain", "#2e2014"), Vector3(0.86, 0.9, 0.86), Vector3(0, 0.49, 0), Vector3.ZERO, 0.01)
	for turn in 4:
		var face := Craft.node(root, Vector3.ZERO, turn * PI * 0.5)
		for row in 3:
			Craft.block(face, boards[(row + turn) % 2], Vector3(0.84, 0.252, 0.05), Vector3(0, 0.235 + row * 0.262, 0.435), Vector3.ZERO, 0.018)
		Craft.block(face, frame, Vector3(0.98, 0.075, 0.045), Vector3(0, 0.49, 0.462), Vector3(0, 0, 37.0 if turn % 2 == 0 else -37.0), 0.014)
		for y: float in [0.065, 0.935]:
			Craft.block(face, frame, Vector3(0.8, 0.13, 0.075), Vector3(0, y, 0.462), Vector3.ZERO, 0.022)
			for x: float in [-0.34, 0.34]:
				Craft.ball(face, nail, Vector3(x, y, 0.502), 0.022, Vector3(1, 1, 0.6))
		Craft.block(face, frame, Vector3(0.135, 1.0, 0.135), Vector3(0.435, 0.5, 0.435), Vector3.ZERO, 0.028)
		for y: float in [0.065, 0.935]:
			Craft.ball(face, nail, Vector3(0.435, y, 0.505), 0.024, Vector3(1, 1, 0.6))
	for i in 4:
		Craft.block(root, boards[i % 2], Vector3(0.205, 0.05, 0.84), Vector3(-0.315 + i * 0.21, 0.955, 0), Vector3.ZERO, 0.016)


# --- Banca -------------------------------------------------------------------

## Balcão, postes, toldo e placa. As mercadorias ficam por conta de quem chama,
## sobre o tampo em y = 0,945. `emblem`: "potions", "food" ou "snow".
static func stall_frame(parent: Node3D, stripe_hex: String, emblem: String) -> MeshInstance3D:
	return _place(parent, _cached("stall|%s|%s" % [stripe_hex, emblem], _stall.bind(stripe_hex, emblem)), Vector3.ZERO, "Frame")


static func _stall(root: Node3D, stripe_hex: String, emblem: String) -> void:
	var wood := Craft.mat("wood", "#9a6538")
	var wood_b := Craft.mat("wood", "#85542d")
	var dark := Craft.mat("wood", "#54361f")
	var iron := Craft.mat("iron", "#3b3f48")
	var gold := Craft.mat("plain", "#f2c14e")
	var cream := "#efe3c8"
	var stripe := Craft.mat("solid", stripe_hex)
	var rope := Craft.mat("plain", "#c2a873")
	# Tampo com borda grossa.
	for i in 3:
		Craft.block(root, wood if i != 1 else wood_b, Vector3(2.7, 0.09, 0.3), Vector3(0, 0.9, -0.14 + i * 0.31), Vector3.ZERO, 0.03)
	Craft.block(root, dark, Vector3(2.8, 0.11, 0.075), Vector3(0, 0.885, 0.655), Vector3.ZERO, 0.03)
	for x: float in [-1.385, 1.385]:
		Craft.block(root, dark, Vector3(0.075, 0.11, 0.99), Vector3(x, 0.885, 0.2), Vector3.ZERO, 0.03)
	# Frente e lados de tábuas em pé, presas por duas travessas.
	for i in 12:
		var x := -1.155 + i * 0.21
		var drop := 0.02 if i % 3 == 1 else 0.0
		Craft.block(root, wood if i % 2 == 0 else wood_b, Vector3(0.2, 0.7 + drop, 0.055), Vector3(x, 0.5 - drop * 0.5, 0.545), Vector3.ZERO, 0.018)
	for x: float in [-1.25, 1.25]:
		for k in 3:
			Craft.block(root, wood_b if k % 2 == 0 else wood, Vector3(0.055, 0.7, 0.21), Vector3(x, 0.5, -0.04 + k * 0.215), Vector3.ZERO, 0.018)
	for y: float in [0.22, 0.76]:
		Craft.block(root, dark, Vector3(2.52, 0.085, 0.05), Vector3(0, y, 0.585), Vector3.ZERO, 0.018)
		for i in 7:
			Craft.ball(root, iron, Vector3(-1.14 + i * 0.38, y, 0.614), 0.022, Vector3(1, 1, 0.6))
	for x: float in [-1.26, 1.26]:
		for z: float in [-0.18, 0.56]:
			Craft.lathe(root, dark, [Vector2(0.0, 0.0), Vector2(0.1, 0.0), Vector2(0.075, 0.09), Vector2(0.085, 0.22), Vector2(0.068, 0.5),
					Vector2(0.085, 0.76), Vector2(0.078, 0.86), Vector2(0.0, 0.86)], Vector3(x, 0, z), 10)
	# Pano do mercador caindo do balcão.
	_plate(root, stripe, [Vector2(-0.4, 0.24), Vector2(0.4, 0.24), Vector2(0.4, -0.18), Vector2(0.0, -0.4), Vector2(-0.4, -0.18)], 0.022, Vector3(0, 0.6, 0.628))
	Craft.tube(root, gold, [Vector3(-0.4, 0.42, 0.642), Vector3(0, 0.2, 0.642), Vector3(0.4, 0.42, 0.642)], 0.018, 5)
	Craft.tube(root, gold, [Vector3(-0.44, 0.85, 0.655), Vector3(0.44, 0.85, 0.655)], 0.022, 6)
	_plate(root, gold, [Vector2(0.0, 0.11), Vector2(0.09, 0.0), Vector2(0.0, -0.11), Vector2(-0.09, 0.0)], 0.02, Vector3(0, 0.62, 0.645))
	# Postes com amarração de corda, pinhas e mãos-francesas.
	for x: float in [-1.38, 1.38]:
		for z: float in [-0.72, 0.1]:
			var top := 2.72 if z < 0.0 else 2.34
			Craft.tube(root, dark, [Vector3(x, 0, z), Vector3(x, top, z)], [0.078, 0.062], 8)
			Craft.lathe(root, iron, [Vector2(0.0, 0.0), Vector2(0.1, 0.0), Vector2(0.085, 0.09), Vector2(0.0, 0.09)], Vector3(x, 0, z), 8)
			if z < 0.0:
				Craft.lathe(root, wood, [Vector2(0.0, 0.0), Vector2(0.055, 0.0), Vector2(0.095, 0.05), Vector2(0.07, 0.11), Vector2(0.0, 0.19)], Vector3(x, top, z), 9)
			for k in 3:
				Craft.tube(root, rope, Craft.circle_points(Vector3(x, top - 0.2 - k * 0.04, z), 0.07, 0.0, TAU, 12), 0.016, 5)
		Craft.tube(root, dark, Craft.arc_points(Vector3(x, 1.82, 0.1), Vector3(x, 2.25, 0.1), Vector3(x - signf(x) * 0.46, 2.3, 0.1), 7), 0.034, 6)
		Craft.tube(root, dark, Craft.arc_points(Vector3(x, 2.2, -0.72), Vector3(x, 2.6, -0.72), Vector3(x - signf(x) * 0.46, 2.66, -0.72), 7), 0.034, 6)
	for edge: Vector2 in [Vector2(-0.72, 2.72), Vector2(0.1, 2.34)]:
		Craft.tube(root, dark, [Vector3(-1.56, edge.y, edge.x), Vector3(1.56, edge.y, edge.x)], 0.042, 7)
	# Toldo de lona listrada: barriga entre as travessas e gomos em cada faixa.
	var stripes := 8
	var width := 3.04
	var w := width / stripes
	var back := Vector3(0, 2.86, -0.86)
	var front := Vector3(0, 2.41, 0.26)
	for s in stripes:
		var hex := stripe_hex if s % 2 == 0 else cream
		var rows: Array = []
		for j in 9:
			var t := float(j) / 8.0
			var row: Array = []
			for k in 7:
				var x := -width * 0.5 + w * (s + k / 6.0)
				var p := back.lerp(front, t)
				var y := p.y + 0.015 - sin(t * PI) * 0.1 + sin(k / 6.0 * PI) * (0.035 + 0.03 * sin(t * PI))
				row.append(Vector3(x, y, p.z))
			rows.append(row)
		Craft.cloth(root, Craft.mat("cloth", hex), rows)
		# Barrado em ponta, com fita e borla.
		var centre := -width * 0.5 + w * (s + 0.5)
		var flap := Craft.mat("solid", cream if s % 2 == 0 else stripe_hex)
		_plate(root, flap, [Vector2(-w * 0.5, 0.03), Vector2(w * 0.5, 0.03), Vector2(w * 0.5, -0.11), Vector2(0.0, -0.27), Vector2(-w * 0.5, -0.11)], 0.018, Vector3(centre, front.y, front.z + 0.012))
		Craft.ball(root, gold, Vector3(centre, front.y - 0.295, front.z + 0.012), 0.033)
	Craft.tube(root, gold, [Vector3(-width * 0.5, front.y + 0.035, front.z + 0.022), Vector3(width * 0.5, front.y + 0.035, front.z + 0.022)], 0.024, 6)
	for side: float in [-1.0, 1.0]:
		var x := side * width * 0.5
		Craft.tube(root, dark, [back + Vector3(x, 0.015, 0), back.lerp(front, 0.5) + Vector3(x, -0.085, 0), front + Vector3(x, 0.015, 0)], 0.03, 6)
		for k in 3:   # panos das laterais
			var p := back.lerp(front, (k + 0.5) / 3.0)
			var y := p.y - sin((k + 0.5) / 3.0 * PI) * 0.1
			var next := back.lerp(front, (k + 1.0) / 3.0)
			var prev := back.lerp(front, k / 3.0)
			_convex(root, stripe if k != 1 else Craft.mat("solid", cream), _flap_faces(x, prev - Vector3(0, sin(k / 3.0 * PI) * 0.1, 0),
					next - Vector3(0, sin((k + 1) / 3.0 * PI) * 0.1, 0), Vector3(x, y - 0.24, p.z)))
	# Bandeirola no poste de trás.
	Craft.tube(root, dark, [Vector3(1.38, 2.8, -0.72), Vector3(1.38, 3.38, -0.72)], 0.022, 6)
	Craft.ball(root, gold, Vector3(1.38, 3.4, -0.72), 0.04)
	_plate(root, stripe, [Vector2(0.0, 0.0), Vector2(0.5, -0.11), Vector2(0.0, -0.3)], 0.018, Vector3(1.4, 3.34, -0.72))
	_sign_board(root, emblem, stripe_hex)


static func _flap_faces(x: float, a: Vector3, b: Vector3, tip: Vector3) -> Array:
	var points := [Vector3(x, a.y, a.z), Vector3(x, b.y, b.z), tip]
	var faces: Array = []
	var off := Vector3(0.009, 0, 0)
	faces.append([points[0] - off, points[1] - off, points[2] - off])
	faces.append([points[0] + off, points[1] + off, points[2] + off])
	for i in 3:
		var p: Vector3 = points[i]
		var q: Vector3 = points[(i + 1) % 3]
		faces.append([p - off, q - off, q + off, p + off])
	return faces


## Placa pendurada num braço de ferro, com o desenho do que se vende.
static func _sign_board(root: Node3D, emblem: String, stripe_hex: String) -> void:
	var iron := Craft.mat("iron", "#33363f")
	var at := Vector3(-1.82, 1.82, 0.14)
	Craft.tube(root, iron, [Vector3(-1.38, 2.16, 0.14), Vector3(-2.1, 2.16, 0.14)], 0.02, 6)
	Craft.tube(root, iron, Craft.arc_points(Vector3(-1.4, 1.85, 0.14), Vector3(-1.45, 2.14, 0.14), Vector3(-1.76, 2.16, 0.14), 8), 0.014, 5)
	Craft.ball(root, iron, Vector3(-2.11, 2.16, 0.14), 0.035)
	for x: float in [-0.19, 0.19]:
		Craft.tube(root, iron, [at + Vector3(x, 0.19, 0), Vector3(at.x + x, 2.16, 0.14)], 0.008, 4)
	Craft.block(root, Craft.mat("wood", "#54361f"), Vector3(0.56, 0.42, 0.055), at, Vector3.ZERO, 0.025)
	Craft.block(root, Craft.mat("wood", "#c79a63"), Vector3(0.47, 0.33, 0.07), at, Vector3.ZERO, 0.015)
	var face := at + Vector3(0, 0, 0.045)
	match emblem:
		"potions":
			Craft.ball(root, Craft.mat("glass", stripe_hex), face + Vector3(0, -0.04, 0), 0.095, Vector3(1, 1, 0.4))
			Craft.block(root, Craft.mat("glass", stripe_hex), Vector3(0.05, 0.1, 0.035), face + Vector3(0, 0.075, 0), Vector3.ZERO, 0.01)
			Craft.block(root, Craft.mat("wood", "#54361f"), Vector3(0.075, 0.035, 0.045), face + Vector3(0, 0.137, 0), Vector3.ZERO, 0.01)
		"food":
			Craft.tube(root, Craft.mat("plain", "#c98a44"), [face + Vector3(-0.17, -0.02, 0), face + Vector3(-0.07, 0, 0), face + Vector3(0.07, 0, 0), face + Vector3(0.17, -0.02, 0)], [0.035, 0.085, 0.085, 0.035], 10)
			for x: float in [-0.06, 0.04]:
				Craft.tube(root, Craft.mat("plain", "#f0cf94"), [face + Vector3(x - 0.015, -0.05, 0.085), face + Vector3(x + 0.035, 0.05, 0.085)], 0.012, 5)
		_:
			for turn: float in [0.0, 60.0, 120.0]:
				Craft.block(root, Craft.mat("plain", "#eaf4ff"), Vector3(0.24, 0.032, 0.025), face, Vector3(0, 0, turn), 0.008)
