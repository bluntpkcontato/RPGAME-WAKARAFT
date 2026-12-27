extends RefCounted
## Móveis e ofícios da vila modelados em código, com curvas de verdade:
## torno (lathe) para barris, frascos e pedras de amolar; tubos por caminho para
## ferragens, cordas e o cachorro; lona com caimento para as bancas.
##
## Tudo aqui é visual + colisores estáticos; cada máquina monta o seu igual.
## Referências: forja com lareira de pedra, coifa, fole duplo, tina de têmpera e
## bigorna sobre tronco; bancas de feira sobre cavaletes, com toldo de lona.
##
## A câmera é fixa e olha do sudeste para baixo (45°): telhados e toldos cobrem
## só o fundo de cada posto, para o que importa ficar visível.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const NightLamp = preload("res://scripts/world/night_lamp.gd")

static var _cache := {}
static var _meshes := {}


# --- Materiais ---------------------------------------------------------------

static func mat(kind: String, hex: String, glow := 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%.2f" % [kind, hex, glow]
	if _cache.has(key):
		return _cache[key]
	var m: StandardMaterial3D
	match kind:
		"wood":
			m = LowPoly.wood_material(hex)
		"stone":
			m = LowPoly.stone_material(hex)
		"iron":
			m = LowPoly.material(hex, 0.65)
		"glow":
			m = LowPoly.material(hex, 0.0, glow)
		"glass":
			m = StandardMaterial3D.new()
			m.albedo_color = Color(hex)
			m.roughness = 0.12
			m.metallic_specular = 0.9
			m.emission_enabled = true
			m.emission = Color(hex)
			m.emission_energy_multiplier = 0.22
		"cloth":
			m = LowPoly.material(hex)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"solid":   # peças extrudadas: sem descarte de face
			m = LowPoly.material(hex, 0.0)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"solid_iron":
			m = LowPoly.material(hex, 0.65)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_:
			m = LowPoly.material(hex)
	_cache[key] = m
	return m


# --- Formas ------------------------------------------------------------------

static func node(parent: Node3D, at := Vector3.ZERO, yaw := 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = yaw
	parent.add_child(n)
	return n


static func _commit(parent: Node3D, st: SurfaceTool, material: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = commit(st)
	mi.material_override = material
	mi.position = at
	parent.add_child(mi)
	return mi


static func _vert(st: SurfaceTool, v: Vector3, n: Vector3) -> void:
	st.set_normal(n)
	st.set_uv(Vector2(v.x + v.z, v.y))
	st.add_vertex(v)


## Sólido de revolução: `profile` é uma lista de (raio, altura). Cantos com mais
## de 50° ficam vivos; o resto é liso.
static func lathe(parent: Node3D, material: Material, profile: Array, at := Vector3.ZERO, segments := 24) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normals: Array[Vector2] = []
	for i in profile.size() - 1:
		var d: Vector2 = (profile[i + 1] as Vector2) - (profile[i] as Vector2)
		normals.append(Vector2(d.y, -d.x).normalized())
	for i in profile.size() - 1:
		var n0 := normals[i]
		var n1 := normals[i]
		if i > 0 and normals[i - 1].dot(normals[i]) > 0.64:
			n0 = (normals[i - 1] + normals[i]).normalized()
		if i < normals.size() - 1 and normals[i + 1].dot(normals[i]) > 0.64:
			n1 = (normals[i + 1] + normals[i]).normalized()
		var p0: Vector2 = profile[i]
		var p1: Vector2 = profile[i + 1]
		for s in segments:
			var quad: Array = []
			for corner: Array in [[p0, n0, s], [p0, n0, s + 1], [p1, n1, s], [p1, n1, s + 1]]:
				var a := TAU * float(corner[2]) / float(segments)
				var p: Vector2 = corner[0]
				var n: Vector2 = corner[1]
				quad.append([Vector3(sin(a) * p.x, p.y, -cos(a) * p.x), Vector3(sin(a) * n.x, n.y, -cos(a) * n.x)])
			for k: int in [0, 1, 2, 1, 3, 2]:
				_vert(st, quad[k][0], quad[k][1])
	return _commit(parent, st, material, at)


## Tubo liso ao longo de um caminho; `radii` acompanha os pontos (ou um só valor).
static func tube(parent: Node3D, material: Material, path: Array, radii: Variant, sides := 8, at := Vector3.ZERO) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var u := Vector3.ZERO
	for i in path.size():
		var t: Vector3 = ((path[mini(i + 1, path.size() - 1)] as Vector3) - (path[maxi(i - 1, 0)] as Vector3)).normalized()
		if i == 0:
			u = t.cross(Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.UP).normalized()
		else:
			u = (u - t * u.dot(t)).normalized()   # quadro transportado: sem torcer
		var v := u.cross(t).normalized()
		var r := float(radii) if radii is float or radii is int else float(radii[i])
		var ring: Array = []
		for s in sides:
			var a := TAU * float(s) / float(sides)
			var n := u * cos(a) + v * sin(a)
			ring.append([(path[i] as Vector3) + n * r, n])
		rings.append(ring)
	for i in path.size() - 1:
		for s in sides:
			var q := [rings[i][s], rings[i][(s + 1) % sides], rings[i + 1][s], rings[i + 1][(s + 1) % sides]]
			for k: int in [0, 1, 2, 1, 3, 2]:
				_vert(st, q[k][0], q[k][1])
	for end: int in [0, path.size() - 1]:
		var out: Vector3 = ((path[end] as Vector3) - (path[1 if end == 0 else end - 1] as Vector3)).normalized()
		for s in sides:
			var a: Vector3 = rings[end][s][0]
			var b: Vector3 = rings[end][(s + 1) % sides][0]
			_vert(st, path[end], out)
			_vert(st, b if end == 0 else a, out)
			_vert(st, a if end == 0 else b, out)
	return _commit(parent, st, material, at)


## Pontos de uma curva de Bézier quadrática.
static func arc_points(a: Vector3, mid: Vector3, b: Vector3, steps := 10) -> Array:
	var out: Array = []
	for i in steps + 1:
		var t := float(i) / float(steps)
		out.append(a.lerp(mid, t).lerp(mid.lerp(b, t), t))
	return out


static func circle_points(center: Vector3, radius: float, from := 0.0, to := TAU, steps := 24) -> Array:
	var out: Array = []
	for i in steps + 1:
		var a := lerpf(from, to, float(i) / float(steps))
		out.append(center + Vector3(cos(a) * radius, 0, sin(a) * radius))
	return out


static func ball(parent: Node3D, material: Material, at: Vector3, radius: float, squash := Vector3.ONE) -> MeshInstance3D:
	var key := "ball|%.3f" % radius
	if not _meshes.has(key):
		var sm := SphereMesh.new()
		sm.radius = radius
		sm.height = radius * 2.0
		sm.radial_segments = 14
		sm.rings = 8
		_meshes[key] = sm
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[key]
	mi.material_override = material
	mi.position = at
	mi.scale = squash
	parent.add_child(mi)
	return mi


## Caixa de quinas chanfradas: pega luz nas bordas em vez de parecer um cubo.
static func block(parent: Node3D, material: Material, size: Vector3, at: Vector3, euler_deg := Vector3.ZERO, bevel := 0.03) -> MeshInstance3D:
	var key := "block|%s|%.3f" % [size, bevel]
	if not _meshes.has(key):
		var h := size * 0.5
		var c := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.6)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Faces (6), arestas (12) e cantos (8), cada uma plana.
		var faces: Array = []
		for axis in 3:
			for s: float in [-1.0, 1.0]:
				var quad: Array = []
				for uv: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var p := Vector3.ZERO
					p[axis] = s * h[axis]
					p[(axis + 1) % 3] = uv.x * (h[(axis + 1) % 3] - c)
					p[(axis + 2) % 3] = uv.y * (h[(axis + 2) % 3] - c)
					quad.append(p)
				faces.append(quad)
		for axis in 3:
			var b := (axis + 1) % 3
			var d := (axis + 2) % 3
			for sb: float in [-1.0, 1.0]:
				for sd: float in [-1.0, 1.0]:
					var quad: Array = []
					for step: Array in [[-1.0, true], [1.0, true], [1.0, false], [-1.0, false]]:
						var p := Vector3.ZERO
						p[axis] = float(step[0]) * (h[axis] - c)
						p[b] = sb * (h[b] if step[1] else h[b] - c)
						p[d] = sd * (h[d] - c if step[1] else h[d])
						quad.append(p)
					faces.append(quad)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					faces.append([Vector3(sx * h.x, sy * (h.y - c), sz * (h.z - c)), Vector3(sx * (h.x - c), sy * h.y, sz * (h.z - c)), Vector3(sx * (h.x - c), sy * (h.y - c), sz * h.z)])
		for face: Array in faces:
			var centre := Vector3.ZERO
			for p: Vector3 in face:
				centre += p
			centre /= float(face.size())
			var normal := ((face[1] as Vector3) - (face[0] as Vector3)).cross((face[2] as Vector3) - (face[0] as Vector3)).normalized()
			var order: Array = face.duplicate()
			if normal.dot(centre) < 0.0:
				normal = -normal
			else:
				order.reverse()   # frente = sentido horário
			for k in range(1, order.size() - 1):
				for p: Vector3 in [order[0], order[k], order[k + 1]]:
					_vert(st, p, normal)
		_meshes[key] = commit(st)
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[key]
	mi.material_override = material
	mi.position = at
	mi.rotation_degrees = euler_deg
	parent.add_child(mi)
	return mi


## Silhueta (x, y) extrudada em z. Use material "solid"/"solid_iron".
static func slab(parent: Node3D, material: Material, outline: PackedVector2Array, thickness: float, at := Vector3.ZERO) -> MeshInstance3D:
	var tris := Geometry2D.triangulate_polygon(outline)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var z := side * thickness * 0.5
		for i in range(0, tris.size(), 3):
			for k: int in [0, 1, 2]:
				var p := outline[tris[i + k]]
				_vert(st, Vector3(p.x, p.y, z), Vector3(0, 0, side))
	var area := 0.0
	for i in outline.size():
		area += outline[i].cross(outline[(i + 1) % outline.size()])
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var d := (b - a).normalized()
		var n := Vector3(d.y, -d.x, 0) * (1.0 if area > 0.0 else -1.0)
		var t := thickness * 0.5
		for p: Vector3 in [Vector3(a.x, a.y, -t), Vector3(b.x, b.y, -t), Vector3(a.x, a.y, t), Vector3(b.x, b.y, -t), Vector3(b.x, b.y, t), Vector3(a.x, a.y, t)]:
			_vert(st, p, n)
	return _commit(parent, st, material, at)


## Pano: `rows` são linhas de pontos com a mesma quantidade.
static func cloth(parent: Node3D, material: Material, rows: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in rows.size() - 1:
		for k in (rows[i] as Array).size() - 1:
			for p: Vector3 in [rows[i][k], rows[i][k + 1], rows[i + 1][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]]:
				st.set_uv(Vector2(p.x, p.z))
				st.add_vertex(p)
	st.generate_normals()
	return _commit(parent, st, material, Vector3.ZERO)


## Setor de anel (assento curvo, degraus).
static func ring_plank(parent: Node3D, material: Material, inner: float, outer: float, from: float, to: float, y: float, thick: float) -> void:
	var steps := maxi(int((to - from) * outer / 0.16), 4)
	var profile := [[inner, y], [outer - 0.02, y], [outer, y + thick * 0.5], [outer - 0.02, y + thick], [inner, y + thick], [inner - 0.015, y + thick * 0.5], [inner, y]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var at := func(p: Array, a: float) -> Vector3: return Vector3(cos(a) * float(p[0]), float(p[1]), sin(a) * float(p[0]))
	for s in steps:
		var a0 := lerpf(from, to, float(s) / steps)
		var a1 := lerpf(from, to, float(s + 1) / steps)
		for i in profile.size() - 1:
			for p: Vector3 in [at.call(profile[i], a0), at.call(profile[i], a1), at.call(profile[i + 1], a0), at.call(profile[i], a1), at.call(profile[i + 1], a1), at.call(profile[i + 1], a0)]:
				st.add_vertex(p)
	for end: float in [from, to]:
		for i in range(1, profile.size() - 2):
			var tri: Array = [at.call(profile[0], end), at.call(profile[i], end), at.call(profile[i + 1], end)]
			if end == to:
				tri.reverse()
			for p: Vector3 in tri:
				st.add_vertex(p)
	st.generate_normals()
	var m := material.duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_commit(parent, st, m, Vector3.ZERO)


static func solid(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.position = center
	body.add_child(col)
	parent.add_child(body)


static func _puffs(parent: Node3D, at: Vector3, color: Color, amount: int, size: float, rise: float, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.position = at
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 14.0
	pm.initial_velocity_min = rise * 0.7
	pm.initial_velocity_max = rise
	pm.gravity = Vector3(0.05, 0.05, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	var tex := GradientTexture1D.new()
	tex.gradient = fade
	pm.color_ramp = tex
	p.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	mesh.material = m
	p.draw_pass_1 = mesh
	parent.add_child(p)
	return p


# --- Peças avulsas ------------------------------------------------------------

static func barrel(parent: Node3D, at: Vector3, height := 0.92, open_top := false) -> Node3D:
	var n := node(parent, at)
	_props().barrel(n, height, open_top)
	return n


static func sack(parent: Node3D, at: Vector3, scale_by := 1.0) -> void:
	var n := node(parent, at, at.x * 1.7)
	n.scale = Vector3.ONE * scale_by
	_props().sack(n)


## Carregado na hora: prop_models.gd usa as formas deste arquivo.
static func _props() -> GDScript:
	return load("res://scripts/world/prop_models.gd")


static func _hammer(parent: Node3D, at: Vector3, euler: Vector3) -> void:
	var n := node(parent, at)
	n.rotation_degrees = euler
	tube(n, mat("wood", "#9a6a3c"), [Vector3(0, -0.2, 0), Vector3(0, 0.0, 0), Vector3(0, 0.17, 0)], [0.028, 0.022, 0.026], 7)
	block(n, mat("iron", "#565a63"), Vector3(0.19, 0.09, 0.09), Vector3(0, 0.2, 0), Vector3.ZERO, 0.02)


static func _tongs(parent: Node3D, at: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		tube(parent, mat("iron", "#4a4d55"), [at + Vector3(side * 0.07, -0.3, 0), at + Vector3(side * 0.025, -0.05, 0),
				at + Vector3(-side * 0.02, 0.05, 0), at + Vector3(-side * 0.06, 0.13, 0), at + Vector3(-side * 0.015, 0.2, 0)], 0.014, 5)


# --- Ferraria ----------------------------------------------------------------

## Oficina aberta do ferreiro. Frente em +Z local; 4,2 m de largura por 3,6 m.
static func smithy(parent: Node3D, at: Vector3, yaw: float) -> Node3D:
	var root := node(parent, at, yaw)
	root.name = "Smithy"
	var timber := mat("wood", "#6e4526")
	var timber_dark := mat("wood", "#4c3019")
	# Piso de lajes irregulares.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471
	for ix in 5:
		for iz in 5:
			var p := Vector3(-1.7 + ix * 0.85 + (0.2 if iz % 2 else -0.2), 0.035, -1.45 + iz * 0.72)
			var r := rng.randf_range(0.34, 0.43)
			var slabstone := lathe(root, mat("stone", "#8b857a" if (ix + iz) % 3 else "#777268"),
					[Vector2(0.0, -0.03), Vector2(r, -0.03), Vector2(r - 0.04, 0.035), Vector2(0.0, 0.045)], p, 7)
			slabstone.rotation.y = rng.randf() * TAU
	_forge_hearth(root, Vector3(-0.85, 0, -1.15), rng)
	_bellows(root, Vector3(-1.82, 0, -0.55))
	_anvil(root, Vector3(0.35, 0, 0.45))
	_quench(root, Vector3(1.55, 0, -0.15))
	_tool_rack(root, Vector3(0.95, 0, -1.55))
	_workbench(root, Vector3(1.45, 0, 1.05))
	_grindstone(root, Vector3(-1.45, 0, 0.95))
	# Telhado de telhas redondas só sobre o fundo (forja e ferramentas).
	for x: float in [-2.05, 2.05]:
		for z: float in [-1.85, -0.75]:
			var top := 2.62 if z > -1.0 else 3.05
			lathe(root, mat("stone", "#7d776c"), [Vector2(0.0, 0.0), Vector2(0.2, 0.0), Vector2(0.15, 0.2), Vector2(0.0, 0.2)], Vector3(x, 0, z), 8)
			tube(root, timber, [Vector3(x, 0.15, z), Vector3(x, top, z)], [0.105, 0.085], 8)
		# Mão-francesa curva.
		tube(root, timber_dark, arc_points(Vector3(x, 1.95, -0.75), Vector3(x * 0.99, 2.55, -0.75), Vector3(x - signf(x) * 0.62, 2.6, -0.75)), 0.05, 6)
	for beam: Array in [[-0.75, 2.62], [-1.85, 3.05]]:
		block(root, timber_dark, Vector3(4.45, 0.14, 0.16), Vector3(0, beam[1], beam[0]))
	_shingles(root, Vector3(0, 2.7, -0.6), Vector3(0, 3.22, -2.08), 4.55, "#9a4b33", "#843f2c")
	for x: float in [-2.05, 2.05]:
		solid(root, Vector3(x, 1.2, -0.75), Vector3(0.24, 2.4, 0.24))
	solid(root, Vector3(0, 0.6, -1.5), Vector3(4.0, 1.2, 0.8))
	return root


static func _shingles(parent: Node3D, low: Vector3, high: Vector3, width: float, a_hex: String, b_hex: String) -> void:
	var run := high - low
	var length := run.length()
	var rows := int(ceil(length / 0.3)) + 1
	var tile_w := 0.27
	var columns := int(width / tile_w)
	var up := run / length
	var normal := up.cross(Vector3.RIGHT).normalized()
	if normal.y < 0.0:
		normal = -normal
	var outline := PackedVector2Array([Vector2(-0.125, 0.36), Vector2(-0.125, 0.11)])
	for i in 7:
		var a := PI + PI * float(i) / 6.0
		outline.append(Vector2(cos(a) * 0.125, 0.11 + sin(a) * 0.11))
	outline.append_array(PackedVector2Array([Vector2(0.125, 0.11), Vector2(0.125, 0.36)]))
	var shared: Mesh = null
	var basis := Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up))
	for r in rows:
		var shift := tile_w * 0.5 if r % 2 else 0.0
		for c in columns:
			var p := low + up * (float(r) * 0.27 - 0.1) + normal * (0.035 + 0.004 * float((c + r) % 3)) \
					+ Vector3(-width * 0.5 + tile_w * (float(c) + 0.5) + shift - tile_w * 0.25, 0, 0)
			var tile: MeshInstance3D
			if shared == null:
				tile = slab(parent, mat("solid", a_hex), outline, 0.035)
				shared = tile.mesh
			else:
				tile = MeshInstance3D.new()
				tile.mesh = shared
				parent.add_child(tile)
			tile.material_override = mat("solid", a_hex if (c * 3 + r * 5) % 4 else b_hex)
			tile.transform = Transform3D(basis, p)
	tube(parent, mat("wood", "#4c3019"), [high + Vector3(-width * 0.5, 0.08, 0), high + Vector3(width * 0.5, 0.08, 0)], 0.07, 7)


static func _forge_hearth(root: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var n := node(root, at)
	var body := lathe(n, mat("stone", "#6f6a66"), [Vector2(0.0, 0.0), Vector2(0.72, 0.0), Vector2(0.76, 0.1), Vector2(0.68, 0.2),
			Vector2(0.65, 0.76), Vector2(0.74, 0.84), Vector2(0.74, 0.92), Vector2(0.55, 0.92), Vector2(0.5, 0.82), Vector2(0.0, 0.82)])
	body.scale = Vector3(1.12, 1.0, 0.82)
	for i in 16:   # pedras arredondadas da borda
		var a := TAU * float(i) / 16.0
		block(n, mat("stone", "#8f897d" if i % 2 else "#7b766d"), Vector3(0.28, 0.14, 0.19),
				Vector3(sin(a) * 0.71, 0.95, -cos(a) * 0.52), Vector3(0, rad_to_deg(-a), 0), 0.05)
	for i in 8:   # pedras do corpo
		var a := TAU * float(i) / 8.0 + 0.2
		ball(n, mat("stone", "#827c72"), Vector3(sin(a) * 0.74, 0.42 + 0.18 * float(i % 2), -cos(a) * 0.54), 0.13, Vector3(1.2, 0.85, 0.7))
	var coals: Array[MeshInstance3D] = []
	for i in 34:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.45
		var hot := rng.randf() < 0.55
		var coal := ball(n, mat("glow", "#ff6a1c", 2.1) if hot else mat("plain", "#241c18"),
				Vector3(sin(a) * d * 1.05, 0.9 + rng.randf() * 0.05 + (0.45 - d) * 0.1, -cos(a) * d * 0.75), rng.randf_range(0.05, 0.085), Vector3(1, 0.65, 1))
		if hot:
			coal.set_meta("live", true)
			coals.append(coal)
	for i in 3:
		ball(n, mat("glow", "#ffc04a", 2.6), Vector3(-0.1 + 0.1 * i, 0.99, 0.02 * i), 0.06, Vector3(1, 0.6, 1))
	# Barra em brasa descansando no fogo.
	tube(n, mat("glow", "#ff8a2a", 1.8), [Vector3(0.1, 1.0, 0.05), Vector3(0.45, 1.01, 0.2)], 0.022, 6)
	tube(n, mat("iron", "#3b3d44"), [Vector3(0.45, 1.01, 0.2), Vector3(0.9, 1.02, 0.39)], 0.022, 6)
	# Coifa curva e chaminé, apoiadas em dois pés de ferro no fundo.
	var hood := mat("iron", "#45474f")
	lathe(n, hood, [Vector2(0.58, 1.98), Vector2(0.62, 2.04), Vector2(0.52, 2.16), Vector2(0.34, 2.36), Vector2(0.23, 2.62),
			Vector2(0.2, 3.45), Vector2(0.27, 3.5), Vector2(0.27, 3.6), Vector2(0.17, 3.6), Vector2(0.16, 2.6), Vector2(0.54, 2.02), Vector2(0.58, 1.98)])
	tube(n, mat("iron", "#2c2e34"), circle_points(Vector3(0, 2.02, 0), 0.62), 0.028, 6)
	for x: float in [-0.56, 0.56]:
		tube(n, hood, [Vector3(x, 0.8, -0.42), Vector3(x, 2.05, -0.36), Vector3(x * 0.92, 2.05, -0.1)], 0.035, 6)
	_puffs(n, Vector3(0, 3.7, 0), Color(0.72, 0.7, 0.69, 0.5), 14, 0.16, 0.65, 3.6)
	_puffs(n, Vector3(0, 1.05, 0), Color(1.0, 0.62, 0.2, 0.9), 14, 0.016, 0.9, 0.9)
	var light := OmniLight3D.new()
	light.light_color = Color("#ff8a3c")
	light.light_energy = 1.5
	light.omni_range = 4.6
	light.position = Vector3(0, 1.45, 0.25)
	n.add_child(light)
	var flicker := n.create_tween().set_loops()
	for e: float in [2.1, 1.35, 1.8, 1.2, 1.55]:
		flicker.tween_property(light, "light_energy", e, 0.19)
	var breathe := n.create_tween().set_loops()
	for coal in coals.slice(0, 8):
		breathe.tween_property(coal, "scale", Vector3(1.25, 0.85, 1.25), 0.16)
		breathe.tween_property(coal, "scale", Vector3(1, 0.65, 1), 0.16)


static func _bellows(root: Node3D, at: Vector3) -> void:
	var n := node(root, at, deg_to_rad(-38.0))   # bico aponta para a lareira (+x local)
	var board := mat("wood", "#7c5230")
	var leather := mat("plain", "#6b3f26")
	var outline := PackedVector2Array()
	for i in 17:   # contorno em gota
		var a := PI * 0.5 + PI * float(i) / 16.0
		outline.append(Vector2(cos(a) * 0.34 - 0.08, sin(a) * 0.34))
	outline.append(Vector2(0.48, -0.06))
	outline.append(Vector2(0.48, 0.06))
	for x: float in [-0.28, 0.2]:   # cavalete
		block(n, mat("wood", "#4c3019"), Vector3(0.1, 0.52, 0.42), Vector3(x, 0.26, 0))
	var bottom := slab(n, mat("solid", "#7c5230"), outline, 0.06, Vector3(0, 0.55, 0))
	bottom.rotation.x = -PI * 0.5
	var lung := node(n, Vector3(0, 0.58, 0))
	lung.set_meta("live", true)
	for i in 3:   # sanfona de couro
		var fold := slab(lung, mat("solid", "#6b3f26" if i % 2 == 0 else "#50301d"), outline, 0.085, Vector3(0, 0.045 + i * 0.075, 0))
		fold.rotation.x = -PI * 0.5
		fold.scale = Vector3.ONE * (0.96 if i % 2 == 0 else 0.84)
	var top := node(lung, Vector3(0, 0.285, 0))
	var lid := slab(top, mat("solid", "#7c5230"), outline, 0.055)
	lid.rotation.x = -PI * 0.5
	tube(top, board, arc_points(Vector3(-0.34, 0.02, 0), Vector3(-0.62, 0.06, 0), Vector3(-0.72, 0.22, 0), 6), 0.028, 6)
	ball(top, leather, Vector3(-0.72, 0.23, 0), 0.045)
	tube(n, mat("iron", "#3b3d44"), [Vector3(0.45, 0.62, 0), Vector3(0.68, 0.68, 0), Vector3(0.9, 0.86, 0)], [0.055, 0.042, 0.028], 8)
	var pump := n.create_tween().set_loops()
	pump.tween_property(lung, "scale:y", 0.55, 0.75).set_trans(Tween.TRANS_SINE)
	pump.tween_property(lung, "scale:y", 1.0, 0.95).set_trans(Tween.TRANS_SINE)


static func _anvil(root: Node3D, at: Vector3) -> void:
	var n := node(root, at, deg_to_rad(-14.0))
	lathe(n, mat("wood", "#6d4a2c"), [Vector2(0.0, 0.0), Vector2(0.36, 0.0), Vector2(0.31, 0.1), Vector2(0.28, 0.46), Vector2(0.3, 0.5), Vector2(0.0, 0.5)], Vector3.ZERO, 13)
	lathe(n, mat("wood", "#c39a66"), [Vector2(0.0, 0.502), Vector2(0.26, 0.502), Vector2(0.0, 0.51)], Vector3.ZERO, 13)
	for r: float in [0.09, 0.18]:
		tube(n, mat("wood", "#8a6238"), circle_points(Vector3(0, 0.508, 0), r), 0.006, 4)
	tube(n, mat("iron", "#2c2e34"), circle_points(Vector3(0, 0.4, 0), 0.292), 0.022, 5)
	# Silhueta clássica: pé largo, cintura curva e mesa.
	var body := PackedVector2Array([Vector2(-0.26, 0.0), Vector2(0.24, 0.0), Vector2(0.22, 0.06), Vector2(0.12, 0.1), Vector2(0.09, 0.17),
			Vector2(0.12, 0.23), Vector2(0.24, 0.27), Vector2(0.27, 0.37), Vector2(-0.33, 0.37), Vector2(-0.34, 0.31),
			Vector2(-0.18, 0.27), Vector2(-0.09, 0.2), Vector2(-0.1, 0.13), Vector2(-0.18, 0.08), Vector2(-0.28, 0.06)])
	var steel := mat("solid_iron", "#6b7079")
	slab(n, steel, body, 0.19, Vector3(0, 0.51, 0))
	block(n, mat("iron", "#8d929c"), Vector3(0.62, 0.055, 0.22), Vector3(-0.03, 0.89, 0), Vector3.ZERO, 0.018)
	tube(n, mat("iron", "#7b808a"), [Vector3(0.24, 0.845, 0), Vector3(0.4, 0.85, 0), Vector3(0.53, 0.868, 0), Vector3(0.63, 0.9, 0)], [0.1, 0.068, 0.036, 0.006], 10)
	_hammer(n, Vector3(-0.04, 0.965, 0.03), Vector3(0, 25, 90))
	_puffs(n, Vector3(0.05, 0.95, 0), Color(1.0, 0.75, 0.3, 0.9), 5, 0.012, 0.7, 0.5)
	solid(root, at + Vector3(0, 0.45, 0), Vector3(0.8, 0.9, 0.5))


static func _quench(root: Node3D, at: Vector3) -> void:
	var n := barrel(root, at, 0.7, true)
	lathe(n, mat("glass", "#2f6f84"), [Vector2(0.0, 0.625), Vector2(0.272, 0.625), Vector2(0.0, 0.627)])
	for i in 2:
		tube(n, mat("plain", "#7fb6c4"), circle_points(Vector3(0.03, 0.628, 0.02), 0.09 + i * 0.09), 0.004, 4)
	# Lâmina esfriando.
	var blade := node(n, Vector3(0.08, 0.6, -0.05))
	blade.rotation_degrees = Vector3(12, 30, -16)
	slab(blade, mat("solid_iron", "#b9c0cc"), PackedVector2Array([Vector2(-0.04, 0), Vector2(0.04, 0), Vector2(0.035, 0.34), Vector2(0.0, 0.42), Vector2(-0.035, 0.34)]), 0.018)
	_puffs(n, Vector3(0, 0.72, 0), Color(0.86, 0.9, 0.93, 0.34), 6, 0.07, 0.35, 2.2)
	solid(root, at + Vector3(0, 0.4, 0), Vector3(0.75, 0.8, 0.75))


static func _tool_rack(root: Node3D, at: Vector3) -> void:
	var n := node(root, at)
	var wood := mat("wood", "#7c5230")
	block(n, mat("wood", "#5a3a20"), Vector3(1.7, 0.95, 0.07), Vector3(0, 1.55, -0.08))
	for x: float in [-0.9, 0.9]:
		tube(n, wood, [Vector3(x, 0, 0), Vector3(x, 2.1, 0)], 0.06, 7)
		ball(n, wood, Vector3(x, 2.12, 0), 0.07)
	tube(n, mat("iron", "#3b3d44"), [Vector3(-0.9, 1.9, 0.02), Vector3(0.9, 1.9, 0.02)], 0.022, 6)
	for i in 3:
		_hammer(n, Vector3(-0.68 + i * 0.22, 1.6, 0.05), Vector3.ZERO)
	_tongs(n, Vector3(0.05, 1.6, 0.05))
	_tongs(n, Vector3(0.27, 1.6, 0.05))
	for i in 2:   # ferraduras
		var y := 1.68 - i * 0.3
		var shoe: Array = []
		for k in 13:
			var a := deg_to_rad(-55.0 + 290.0 * k / 12.0)
			shoe.append(Vector3(0.55 + cos(a) * 0.11, y + sin(a) * 0.12, 0.02))
		tube(n, mat("iron", "#8a8f99"), shoe, 0.022, 6)
	# Escudo pronto pendurado.
	var shield := PackedVector2Array([Vector2(-0.18, 0.16), Vector2(0.18, 0.16), Vector2(0.17, -0.02), Vector2(0.1, -0.16), Vector2(0.0, -0.23), Vector2(-0.1, -0.16), Vector2(-0.17, -0.02)])
	slab(n, mat("solid", "#1d6a70"), shield, 0.05, Vector3(-0.45, 1.22, 0.02))
	ball(n, mat("iron", "#f2c14e"), Vector3(-0.45, 1.23, 0.06), 0.055, Vector3(1, 1, 0.6))


static func _workbench(root: Node3D, at: Vector3) -> void:
	var n := node(root, at, deg_to_rad(-18.0))
	var top := mat("wood", "#a8743f")
	var leg := mat("wood", "#5a3a20")
	for i in 3:
		block(n, top, Vector3(1.25, 0.1, 0.22), Vector3(0, 0.84, -0.23 + i * 0.23), Vector3.ZERO, 0.028)
	for x: float in [-0.48, 0.48]:
		for z: float in [-1.0, 1.0]:
			tube(n, leg, [Vector3(x * 1.16, 0, z * 0.33), Vector3(x, 0.8, z * 0.2)], [0.055, 0.045], 7)
		tube(n, leg, [Vector3(x * 1.08, 0.32, -0.28), Vector3(x * 1.08, 0.32, 0.28)], 0.03, 6)
	tube(n, leg, [Vector3(-0.52, 0.32, 0), Vector3(0.52, 0.32, 0)], 0.032, 6)
	var iron := mat("iron", "#4a4d55")
	block(n, iron, Vector3(0.16, 0.13, 0.2), Vector3(-0.53, 0.95, 0.18))   # morsa
	block(n, iron, Vector3(0.06, 0.13, 0.2), Vector3(-0.39, 0.95, 0.18))
	tube(n, iron, [Vector3(-0.62, 0.94, 0.18), Vector3(-0.74, 0.94, 0.18)], 0.015, 5)
	tube(n, iron, [Vector3(-0.74, 0.86, 0.18), Vector3(-0.74, 1.02, 0.18)], 0.012, 5)
	for row in 2:
		for i in 3 - row:
			block(n, mat("iron", "#c98a52" if row == 0 else "#b7bcc6"), Vector3(0.12, 0.07, 0.24),
					Vector3(0.22 + i * 0.14 + row * 0.07, 0.925 + row * 0.072, -0.12), Vector3.ZERO, 0.022)
	var sword := node(n, Vector3(0.05, 0.905, 0.2))
	sword.rotation_degrees = Vector3(-90, 0, -82)
	slab(sword, mat("solid_iron", "#c3cad6"), PackedVector2Array([Vector2(-0.038, -0.02), Vector2(0.038, -0.02), Vector2(0.032, 0.5), Vector2(0.0, 0.6), Vector2(-0.032, 0.5)]), 0.016)
	block(sword, mat("iron", "#c9a227"), Vector3(0.18, 0.035, 0.04), Vector3(0, -0.04, 0))
	tube(sword, mat("plain", "#6b3f26"), [Vector3(0, -0.05, 0), Vector3(0, -0.19, 0)], 0.022, 6)
	_hammer(n, Vector3(-0.2, 0.93, -0.14), Vector3(0, -40, 90))
	solid(root, at + Vector3(0, 0.45, 0), Vector3(1.3, 0.9, 0.75))


static func _grindstone(root: Node3D, at: Vector3) -> void:
	var n := node(root, at, deg_to_rad(20.0))
	var wood := mat("wood", "#6e4526")
	for z: float in [-0.17, 0.17]:
		for x: float in [-0.36, 0.36]:
			tube(n, wood, [Vector3(x, 0, z * 1.25), Vector3(x * 0.3, 0.66, z)], 0.04, 6)
		block(n, wood, Vector3(0.62, 0.06, 0.07), Vector3(0, 0.26, z * 1.1))
	var wheel := node(n, Vector3(0, 0.68, 0))
	wheel.set_meta("live", true)
	var disc := lathe(wheel, mat("stone", "#b0a894"), [Vector2(0.0, -0.08), Vector2(0.33, -0.08), Vector2(0.37, -0.05), Vector2(0.37, 0.05), Vector2(0.33, 0.08), Vector2(0.0, 0.08)])
	disc.rotation.x = PI * 0.5
	for i in 3:   # veios que mostram o giro
		var a := TAU * i / 3.0
		tube(wheel, mat("stone", "#8d8674"), [Vector3(0, 0, 0.083), Vector3(cos(a) * 0.3, sin(a) * 0.3, 0.083)], 0.012, 4)
	tube(wheel, mat("iron", "#3b3d44"), [Vector3(0, 0, -0.24), Vector3(0, 0, 0.24), Vector3(0.13, 0, 0.25), Vector3(0.13, 0, 0.37)], 0.022, 6)
	ball(wheel, wood, Vector3(0.13, 0, 0.38), 0.038)
	var trough := lathe(n, mat("wood", "#5a3a20"), [Vector2(0.0, 0.2), Vector2(0.2, 0.2), Vector2(0.26, 0.33), Vector2(0.22, 0.33), Vector2(0.18, 0.25), Vector2(0.0, 0.25)])
	trough.scale = Vector3(1.6, 1.0, 0.7)
	wheel.create_tween().set_loops().tween_property(wheel, "rotation:z", -TAU, 3.4).from(0.0)
	solid(root, at + Vector3(0, 0.5, 0), Vector3(0.85, 1.0, 0.55))


# --- Feira ---------------------------------------------------------------------

## Banca de feira. Frente em +Z. `goods`: "potions", "food" ou "snow".
static func stall(parent: Node3D, at: Vector3, yaw: float, stripe_hex: String, goods: String) -> Node3D:
	var root := node(parent, at, yaw)
	root.name = "Stall_" + goods
	_props().stall_frame(root, stripe_hex, goods)
	match goods:
		"potions":
			_potions(root)
		"food":
			_food(root)
	solid(root, Vector3(0, 0.55, 0.18), Vector3(2.8, 1.1, 1.0))
	for x: float in [-1.38, 1.38]:
		solid(root, Vector3(x, 1.2, -0.72), Vector3(0.16, 2.4, 0.16))
	# Lanterna pendurada no canto da frente.
	tube(root, mat("iron", "#2c2e34"), [Vector3(1.38, 2.34, 0.1), Vector3(1.55, 2.3, 0.22), Vector3(1.55, 2.14, 0.22)], 0.012, 5)
	_lantern(root, Vector3(1.55, 2.0, 0.22), 3.6)
	return root


## Posto do baú: estrado de tábuas sob toldo roxo, com o baú grande e a carga guardada atrás.
## Igual em toda vila, para ser reconhecido de longe. Frente em +Z; o guardião fica em KEEPER_AT.
const KEEPER_AT := Vector3(-0.78, 0.13, 0.12)


static func chest_post(parent: Node3D, at: Vector3, yaw: float) -> Node3D:
	var post := node(parent, at, yaw)
	post.name = "ChestPost"
	var root := node(post)      # o que não se mexe; o baú fica fora por causa da tampa
	root.name = "Frame"
	var wood := mat("wood", "#9a6538")
	var wood_b := mat("wood", "#85542d")
	var dark := mat("wood", "#54361f")
	var iron := mat("iron", "#3b3f48")
	var gold := mat("plain", "#f2c14e")
	var purple := "#5f479c"
	# Estrado: vigas, tábuas e um degrau.
	for z: float in [-0.92, 0.92]:
		block(root, dark, Vector3(3.3, 0.14, 0.12), Vector3(0, 0.05, z), Vector3.ZERO, 0.02)
	for i in 11:
		block(root, wood if i % 2 else wood_b, Vector3(0.285, 0.06, 1.94), Vector3(-1.45 + i * 0.29, 0.1, 0), Vector3.ZERO, 0.012)
	# Tapete com barra dourada debaixo do baú e do guardião.
	block(root, mat("cloth", purple), Vector3(2.7, 0.012, 1.15), Vector3(0, 0.134, 0.2), Vector3.ZERO, 0.004)
	for z: float in [-0.32, 0.72]:
		block(root, gold, Vector3(2.62, 0.006, 0.04), Vector3(0, 0.142, z), Vector3.ZERO, 0.002)
	# Postes, travessas e parede de fundo.
	for x: float in [-1.52, 1.52]:
		for z: float in [-0.88, 0.8]:
			var top := 2.86 if z < 0.0 else 2.46
			tube(root, dark, [Vector3(x, 0, z), Vector3(x, top, z)], [0.085, 0.065], 8)
			lathe(root, iron, [Vector2(0.0, 0.0), Vector2(0.12, 0.0), Vector2(0.1, 0.1), Vector2(0.0, 0.1)], Vector3(x, 0.12, z), 8)
		tube(root, dark, [Vector3(x, 2.80, -0.95), Vector3(x, 2.41, 0.9)], 0.045, 6)
		tube(root, dark, arc_points(Vector3(x, 1.85, 0.8), Vector3(x, 2.36, 0.8), Vector3(x - signf(x) * 0.5, 2.41, 0.8), 7), 0.036, 6)
	for edge: Vector2 in [Vector2(-0.88, 2.82), Vector2(0.8, 2.43)]:
		tube(root, dark, [Vector3(-1.72, edge.y, edge.x), Vector3(1.72, edge.y, edge.x)], 0.046, 7)
	for i in 10:
		block(root, wood_b if i % 2 else wood, Vector3(0.29, 1.32 + 0.05 * (i % 3), 0.05), Vector3(-1.32 + i * 0.293, 0.78, -0.9), Vector3.ZERO, 0.015)
	block(root, dark, Vector3(3.0, 0.08, 0.36), Vector3(0, 1.46, -0.76), Vector3.ZERO, 0.02)
	# Carga guardada: caixas e sacos no chão, embrulhos e baú pequeno na prateleira.
	for c: Array in [[-1.18, 0.42, -0.62], [-0.66, 0.34, -0.66], [1.22, 0.44, -0.6]]:
		block(root, wood, Vector3.ONE * float(c[1]), Vector3(c[0], 0.13 + float(c[1]) * 0.5, c[2]), Vector3(0, float(c[0]) * 9.0, 0), 0.02)
		for y: float in [0.2, 0.8]:
			block(root, dark, Vector3(float(c[1]) + 0.03, 0.05, float(c[1]) + 0.03), Vector3(c[0], 0.13 + float(c[1]) * y, c[2]), Vector3(0, float(c[0]) * 9.0, 0), 0.01)
	sack(root, Vector3(-1.2, 0.55, -0.62), 0.55)
	var parcels := ["#b9533f", "#4f7fa6", "#c79a4a", "#6f8f4a", "#8a5fa8"]
	for i in 5:
		var size := Vector3(0.34, 0.2 + 0.05 * (i % 3), 0.24)
		var p := Vector3(-1.12 + i * 0.52, 1.5 + size.y * 0.5, -0.76)
		block(root, mat("cloth", parcels[i]), size, p, Vector3(0, i * 7 - 12, 0), 0.03)
		block(root, gold, Vector3(size.x + 0.012, 0.03, size.z + 0.012), p, Vector3(0, i * 7 - 12, 0), 0.006)
	# Toldo listrado de roxo, com barra de pontas.
	var stripes := 8
	var w := 3.4 / stripes
	var back := Vector3(0, 2.92, -1.05)
	var front := Vector3(0, 2.46, 1.06)
	for s in stripes:
		var hex := purple if s % 2 == 0 else "#efe3c8"
		var rows: Array = []
		for j in 9:
			var t := j / 8.0
			var row: Array = []
			for k in 7:
				var p := back.lerp(front, t)
				row.append(Vector3(-1.7 + w * (s + k / 6.0), p.y + 0.02 - sin(t * PI) * 0.09 + sin(k / 6.0 * PI) * (0.035 + 0.03 * sin(t * PI)), p.z))
			rows.append(row)
		cloth(root, mat("cloth", hex), rows)
		var tip := PackedVector2Array([Vector2(-w * 0.5, 0.03), Vector2(-w * 0.5, -0.12), Vector2(0, -0.28), Vector2(w * 0.5, -0.12), Vector2(w * 0.5, 0.03)])
		slab(root, mat("solid", "#efe3c8" if s % 2 == 0 else purple), tip, 0.02, Vector3(-1.7 + w * (s + 0.5), front.y, front.z + 0.01))
		ball(root, gold, Vector3(-1.7 + w * (s + 0.5), front.y - 0.3, front.z + 0.01), 0.034)
	tube(root, gold, [Vector3(-1.72, front.y + 0.035, front.z + 0.02), Vector3(1.72, front.y + 0.035, front.z + 0.02)], 0.024, 6)
	# Placa com o desenho do baú, no alto da frente.
	var sign_at := Vector3(0, 2.92, 0.98)
	for x: float in [-0.36, 0.36]:
		tube(root, dark, [Vector3(x, 2.42, 0.98), Vector3(x, 3.16, 0.98)], 0.03, 6)
	block(root, dark, Vector3(1.02, 0.62, 0.06), sign_at, Vector3.ZERO, 0.03)
	block(root, mat("wood", "#c79a63"), Vector3(0.9, 0.5, 0.08), sign_at, Vector3.ZERO, 0.02)
	var face := sign_at + Vector3(0, 0, 0.05)
	block(root, mat("wood", "#8c3b30"), Vector3(0.44, 0.17, 0.05), face + Vector3(0, -0.09, 0), Vector3.ZERO, 0.012)
	block(root, mat("wood", "#a2483a"), Vector3(0.44, 0.13, 0.05), face + Vector3(0, 0.085, 0), Vector3.ZERO, 0.04)
	block(root, gold, Vector3(0.47, 0.03, 0.06), face + Vector3(0, 0.005, 0), Vector3.ZERO, 0.006)
	for x: float in [-0.19, 0.19]:
		block(root, gold, Vector3(0.035, 0.32, 0.058), face + Vector3(x, -0.01, 0), Vector3.ZERO, 0.006)
	block(root, gold, Vector3(0.09, 0.1, 0.075), face + Vector3(0, -0.01, 0), Vector3.ZERO, 0.012)
	tube(root, iron, [Vector3(1.52, 2.34, 0.8), Vector3(1.66, 2.32, 0.98), Vector3(1.66, 2.16, 0.98)], 0.012, 5)
	_lantern(root, Vector3(1.66, 2.0, 0.98), 4.5)
	bake(root)
	var chest: Node3D = _props().chest(post, true)
	chest.position = Vector3(0.62, 0.14, 0.12)
	solid(post, Vector3(0.62, 0.5, 0.12), Vector3(1.1, 1.0, 0.72))
	solid(post, Vector3(0, 0.9, -0.78), Vector3(3.1, 1.8, 0.4))
	for x: float in [-1.52, 1.52]:
		solid(post, Vector3(x, 1.2, 0.8), Vector3(0.18, 2.4, 0.18))
	return post


static func _lantern(parent: Node3D, at: Vector3, reach: float) -> void:
	var iron := mat("iron", "#2c2e34")
	lathe(parent, mat("glow", "#ffcf7a", 1.5), [Vector2(0.0, -0.11), Vector2(0.07, -0.1), Vector2(0.1, 0.0), Vector2(0.07, 0.09), Vector2(0.0, 0.1)], at, 10)
	lathe(parent, iron, [Vector2(0.0, 0.16), Vector2(0.03, 0.15), Vector2(0.11, 0.09), Vector2(0.075, 0.08), Vector2(0.0, 0.08)], at, 10)
	lathe(parent, iron, [Vector2(0.0, -0.15), Vector2(0.085, -0.12), Vector2(0.075, -0.095), Vector2(0.0, -0.095)], at, 10)
	for i in 4:
		var a := TAU * i / 4.0 + PI * 0.25
		var d := Vector3(cos(a), 0, sin(a))
		tube(parent, iron, [at + d * 0.075 + Vector3(0, -0.1, 0), at + d * 0.108, at + d * 0.075 + Vector3(0, 0.09, 0)], 0.008, 4)
	var lamp := OmniLight3D.new()
	lamp.set_script(NightLamp)
	lamp.position = at
	lamp.omni_range = reach
	lamp.light_energy = 0.0
	lamp.add_to_group("night_lights")
	parent.add_child(lamp)


static func _bottle(parent: Node3D, at: Vector3, shape: int, hex: String) -> void:
	var profiles := [
		[Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.115, 0.07), Vector2(0.095, 0.15), Vector2(0.032, 0.2), Vector2(0.03, 0.27), Vector2(0.044, 0.285), Vector2(0.0, 0.285)],
		[Vector2(0.0, 0.0), Vector2(0.06, 0.0), Vector2(0.066, 0.2), Vector2(0.03, 0.27), Vector2(0.026, 0.35), Vector2(0.038, 0.365), Vector2(0.0, 0.365)],
		[Vector2(0.0, 0.0), Vector2(0.075, 0.0), Vector2(0.092, 0.05), Vector2(0.092, 0.14), Vector2(0.062, 0.17), Vector2(0.068, 0.2), Vector2(0.0, 0.2)],
	]
	var profile: Array = profiles[shape % 3]
	lathe(parent, mat("glass", hex), profile, at, 12)
	var top: float = (profile[-1] as Vector2).y
	lathe(parent, mat("wood", "#a9794a"), [Vector2(0.0, top), Vector2(0.026, top), Vector2(0.032, top + 0.045), Vector2(0.0, top + 0.05)], at, 9)


static func _potions(root: Node3D) -> void:
	var colors := ["#c8434f", "#3f8fd0", "#6cbf4a", "#a45bc4", "#e0a128", "#35b6a0"]
	# Degrau ao fundo para uma segunda fileira.
	block(root, mat("wood", "#54361f"), Vector3(2.3, 0.14, 0.24), Vector3(0, 1.015, -0.1))
	for i in 9:
		_bottle(root, Vector3(-1.02 + i * 0.255, 1.085, -0.1), i, colors[i % colors.size()])
	for i in 8:
		_bottle(root, Vector3(-0.95 + i * 0.22, 0.945, 0.2 + 0.05 * (i % 2)), i + 1, colors[(i + 3) % colors.size()])
	# Livro aberto e almofariz.
	for side: float in [-1.0, 1.0]:
		block(root, mat("plain", "#efe3c8"), Vector3(0.17, 0.035, 0.24), Vector3(0.9 + side * 0.087, 0.97, 0.38), Vector3(0, 0, side * 7.0), 0.01)
	block(root, mat("plain", "#7a2f2f"), Vector3(0.37, 0.02, 0.27), Vector3(0.9, 0.952, 0.38))
	lathe(root, mat("stone", "#9a948a"), [Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.13, 0.13), Vector2(0.1, 0.13), Vector2(0.07, 0.04), Vector2(0.0, 0.04)], Vector3(-1.02, 0.945, 0.4), 12)
	tube(root, mat("stone", "#7d776c"), [Vector3(-1.02, 1.0, 0.4), Vector3(-0.9, 1.17, 0.42)], [0.035, 0.022], 7)
	# Ramos de ervas secando na travessa de trás.
	for i in 5:
		var x := -1.0 + i * 0.5
		tube(root, mat("plain", "#8a7048"), [Vector3(x, 2.7, -0.72), Vector3(x, 2.54, -0.72)], 0.008, 4)
		var leaf := mat("plain", ["#6f8f3f", "#8a9c4c", "#9a7fb0"][i % 3])
		for k in 6:
			var a := TAU * k / 6.0
			tube(root, leaf, [Vector3(x, 2.55, -0.72), Vector3(x + cos(a) * 0.07, 2.36, -0.72 + sin(a) * 0.07), Vector3(x + cos(a) * 0.11, 2.26, -0.72 + sin(a) * 0.11)], [0.016, 0.03, 0.004], 5)
	# Caldeirão borbulhando ao lado.
	var at := Vector3(-1.95, 0, 0.35)
	lathe(root, mat("iron", "#2f3138"), [Vector2(0.0, 0.2), Vector2(0.22, 0.24), Vector2(0.34, 0.4), Vector2(0.33, 0.56), Vector2(0.26, 0.66),
			Vector2(0.3, 0.72), Vector2(0.24, 0.72), Vector2(0.22, 0.64), Vector2(0.0, 0.62)], at)
	lathe(root, mat("glow", "#7dff8a", 1.2), [Vector2(0.0, 0.65), Vector2(0.232, 0.65), Vector2(0.0, 0.655)], at)
	for i in 3:
		var a := TAU * i / 3.0
		tube(root, mat("iron", "#2f3138"), [at + Vector3(cos(a) * 0.3, 0, sin(a) * 0.3), at + Vector3(cos(a) * 0.22, 0.3, sin(a) * 0.22)], 0.03, 6)
		tube(root, mat("wood", "#4c3019"), [at + Vector3(cos(a + 1.0) * 0.28, 0.04, sin(a + 1.0) * 0.28), at + Vector3(-cos(a + 1.0) * 0.12, 0.1, -sin(a + 1.0) * 0.12)], 0.045, 7)
	_puffs(root, at + Vector3(0, 0.72, 0), Color(0.55, 1.0, 0.6, 0.45), 10, 0.05, 0.3, 1.8)
	solid(root, at + Vector3(0, 0.4, 0), Vector3(0.65, 0.8, 0.65))


static func _basket(parent: Node3D, at: Vector3, radius: float) -> void:
	var r := radius
	lathe(parent, mat("wood", "#b08048"), [Vector2(0.0, 0.0), Vector2(r * 0.75, 0.0), Vector2(r * 0.98, 0.07), Vector2(r, 0.16),
			Vector2(r * 0.9, 0.16), Vector2(r * 0.82, 0.07), Vector2(0.0, 0.06)], at, 16)
	for y: float in [0.055, 0.105, 0.162]:
		tube(parent, mat("wood", "#8a5f32"), circle_points(at + Vector3(0, y, 0), r * (0.965 if y < 0.1 else 1.0), 0.0, TAU, 20), 0.012, 5)


static func _food(root: Node3D) -> void:
	for entry: Array in [[-0.9, "#c8432f"], [-0.3, "#c2b836"]]:
		var at := Vector3(entry[0], 0.945, 0.28)
		_basket(root, at, 0.26)
		for i in 7:
			var a := TAU * i / 6.0
			var d := 0.13 if i < 6 else 0.0
			var p := at + Vector3(cos(a) * d, 0.16 + (0.07 if i == 6 else 0.0), sin(a) * d)
			ball(root, mat("plain", entry[1]), p, 0.075)
			tube(root, mat("plain", "#5a3a20"), [p + Vector3(0, 0.065, 0), p + Vector3(0.012, 0.115, 0)], 0.008, 4)
	for i in 3:   # pães
		var x := 0.18 + i * 0.2
		tube(root, mat("plain", "#c98a44"), [Vector3(x, 0.99, 0.06), Vector3(x + 0.015, 1.02, 0.18), Vector3(x + 0.02, 1.02, 0.34), Vector3(x + 0.015, 0.99, 0.46)], [0.035, 0.082, 0.082, 0.035], 10)
		for k in 2:
			tube(root, mat("plain", "#e8bd7a"), [Vector3(x - 0.04, 1.095, 0.2 + k * 0.11), Vector3(x + 0.06, 1.095, 0.24 + k * 0.11)], 0.012, 5)
	for i in 3:   # queijos
		var at := Vector3(0.98, 0.945 + i * 0.105, 0.18 - (0.02 * i))
		lathe(root, mat("plain", "#e8b83e"), [Vector2(0.0, 0.0), Vector2(0.17 - i * 0.02, 0.0), Vector2(0.19 - i * 0.02, 0.05), Vector2(0.17 - i * 0.02, 0.1), Vector2(0.0, 0.105)], at, 18)
	# Réstias de alho e linguiças penduradas atrás.
	for i in 3:
		var x := -0.8 + i * 0.28
		tube(root, mat("plain", "#8a7048"), [Vector3(x, 2.7, -0.72), Vector3(x, 2.2, -0.72)], 0.009, 4)
		for k in 4:
			ball(root, mat("plain", "#eee6d6"), Vector3(x + (0.035 if k % 2 else -0.035), 2.48 - k * 0.085, -0.72), 0.052, Vector3(1, 0.9, 1))
	for i in 3:
		var x := 0.35 + i * 0.26
		var path: Array = []
		for k in 9:
			var a := PI + PI * k / 8.0
			path.append(Vector3(x + cos(a) * 0.1, 2.66 + sin(a) * 0.34, -0.72))
		tube(root, mat("plain", "#8f3b2b"), path, [0.012, 0.034, 0.04, 0.042, 0.042, 0.042, 0.04, 0.034, 0.012], 8)
	sack(root, Vector3(1.75, 0, 0.35), 1.0)
	sack(root, Vector3(1.9, 0, -0.2), 0.85)
	var crate := barrel(root, Vector3(-1.85, 0, 0.2), 0.72, true)
	for i in 8:
		var a := TAU * i / 7.0
		ball(crate, mat("plain", "#7fa83e"), Vector3(cos(a) * 0.14, 0.7, sin(a) * 0.14), 0.09)


# --- Praça e taverna ----------------------------------------------------------

## Banco curvo acompanhando o chafariz: `angle` é o meio do arco.
static func curved_bench(parent: Node3D, center: Vector3, radius: float, angle: float, span := 0.62) -> void:
	var n := node(parent, center)
	var wood := mat("wood", "#8a5a34")
	ring_plank(n, wood, radius - 0.24, radius - 0.02, angle - span * 0.5, angle + span * 0.5, 0.44, 0.075)
	ring_plank(n, wood, radius + 0.0, radius + 0.22, angle - span * 0.5, angle + span * 0.5, 0.44, 0.075)
	ring_plank(n, wood, radius + 0.25, radius + 0.33, angle - span * 0.47, angle + span * 0.47, 0.74, 0.16)
	for k in 3:
		var a := angle + span * 0.4 * float(k - 1)
		var d := Vector3(cos(a), 0, sin(a))
		tube(n, mat("iron", "#2f3034"), [d * (radius - 0.18), d * (radius - 0.14) + Vector3(0, 0.46, 0)], 0.035, 7)
		tube(n, mat("iron", "#2f3034"), [d * (radius + 0.28), d * (radius + 0.16) + Vector3(0, 0.46, 0), d * (radius + 0.3) + Vector3(0, 0.9, 0)], 0.03, 7)
	var mid := Vector3(cos(angle), 0, sin(angle)) * (radius + 0.05)
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 0.8, radius * span)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.position = mid + Vector3(0, 0.4, 0)
	body.rotation.y = -angle
	body.add_child(col)
	n.add_child(body)


## Lampião de ferro com braço em voluta. O braço aponta para `toward`.
static func lamp_post(parent: Node3D, at: Vector3, toward: Vector3) -> void:
	var dir := toward - at
	var n := node(parent, at, atan2(dir.x, dir.z))
	var iron := mat("iron", "#2f3034")
	lathe(n, mat("stone", "#7d776c"), [Vector2(0.0, 0.0), Vector2(0.26, 0.0), Vector2(0.22, 0.14), Vector2(0.13, 0.2), Vector2(0.0, 0.2)], Vector3.ZERO, 10)
	tube(n, iron, [Vector3(0, 0.15, 0), Vector3(0, 0.5, 0), Vector3(0, 2.6, 0)], [0.1, 0.055, 0.04], 9)
	for y: float in [0.5, 2.3]:
		lathe(n, iron, [Vector2(0.0, -0.05), Vector2(0.085, -0.02), Vector2(0.085, 0.02), Vector2(0.0, 0.05)], Vector3(0, y, 0), 10)
	var arm := arc_points(Vector3(0, 2.55, 0), Vector3(0, 3.15, 0.15), Vector3(0, 2.98, 0.55), 12)
	tube(n, iron, arm, 0.028, 7)
	var curl: Array = []
	for i in 22:
		var t := float(i) / 21.0
		var a := PI * 1.2 + t * TAU * 1.15
		var r := 0.2 * (1.0 - t * 0.68)
		curl.append(Vector3(0, 2.62 + sin(a) * r, 0.2 + cos(a) * r))
	tube(n, iron, curl, 0.014, 5)
	tube(n, iron, [Vector3(0, 2.98, 0.55), Vector3(0, 2.84, 0.55)], 0.012, 5)
	_lantern(n, Vector3(0, 2.68, 0.55), 7.0)
	solid(parent, at + Vector3(0, 1.2, 0), Vector3(0.25, 2.4, 0.25))


static func _mug(parent: Node3D, at: Vector3) -> void:
	lathe(parent, mat("wood", "#9a6a3c"), [Vector2(0.0, 0.0), Vector2(0.07, 0.0), Vector2(0.062, 0.15), Vector2(0.0, 0.14)], at, 11)
	tube(parent, mat("iron", "#3b3d44"), circle_points(at + Vector3(0, 0.04, 0), 0.069, 0.0, TAU, 12), 0.008, 4)
	lathe(parent, mat("plain", "#f7efd8"), [Vector2(0.062, 0.14), Vector2(0.055, 0.18), Vector2(0.0, 0.19)], at, 11)
	tube(parent, mat("wood", "#7c5230"), arc_points(at + Vector3(0.062, 0.12, 0), at + Vector3(0.15, 0.08, 0), at + Vector3(0.064, 0.03, 0), 6), 0.014, 5)


static func tavern_table(parent: Node3D, at: Vector3) -> void:
	var n := node(parent, at)
	var top := mat("wood", "#94643a")
	var leg := mat("wood", "#54361f")
	for i in 3:
		block(n, top, Vector3(2.2, 0.09, 0.3), Vector3(0, 0.78, -0.31 + i * 0.31), Vector3.ZERO, 0.035)
	for x: float in [-0.85, 0.85]:
		for side: float in [-1.0, 1.0]:
			tube(n, leg, arc_points(Vector3(x, 0, side * 0.46), Vector3(x, 0.38, side * 0.02), Vector3(x, 0.74, side * 0.34), 8), 0.055, 7)
		block(n, leg, Vector3(0.12, 0.08, 0.82), Vector3(x, 0.71, 0))
	tube(n, leg, [Vector3(-0.85, 0.34, 0), Vector3(0.85, 0.34, 0)], 0.045, 7)
	for side: float in [-1.0, 1.0]:
		block(n, top, Vector3(2.0, 0.09, 0.34), Vector3(0, 0.45, side * 0.85), Vector3.ZERO, 0.035)
		for x: float in [-0.75, 0.75]:
			for dx: float in [-1.0, 1.0]:
				tube(n, leg, [Vector3(x + dx * 0.13, 0, side * 0.85), Vector3(x + dx * 0.04, 0.42, side * 0.85)], 0.035, 6)
	_mug(n, Vector3(-0.6, 0.825, 0.16))
	_mug(n, Vector3(-0.2, 0.825, -0.2))
	_mug(n, Vector3(0.68, 0.825, 0.12))
	lathe(n, mat("plain", "#a2553a"), [Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.14, 0.13), Vector2(0.075, 0.26), Vector2(0.095, 0.32), Vector2(0.07, 0.32), Vector2(0.0, 0.27)], Vector3(0.2, 0.825, -0.05), 14)
	tube(n, mat("plain", "#a2553a"), arc_points(Vector3(0.29, 1.12, -0.05), Vector3(0.43, 1.05, -0.05), Vector3(0.32, 0.95, -0.05), 7), 0.018, 6)
	solid(n, Vector3(0, 0.45, 0), Vector3(2.2, 0.9, 2.0))


static func well(parent: Node3D, at: Vector3) -> Node3D:
	var n := node(parent, at)
	n.name = "Well"
	lathe(n, mat("stone", "#77726a"), [Vector2(0.9, 0.0), Vector2(0.96, 0.05), Vector2(0.92, 0.76), Vector2(0.72, 0.76), Vector2(0.72, 0.3)])
	for row in 3:
		for i in 13:
			var a := TAU * (i + 0.5 * (row % 2)) / 13.0
			block(n, mat("stone", ["#928c80", "#817b71", "#9d9789"][(i + row) % 3]), Vector3(0.42, 0.22, 0.17),
					Vector3(sin(a) * 0.93, 0.13 + row * 0.24, -cos(a) * 0.93), Vector3(0, rad_to_deg(-a), 0), 0.06)
	lathe(n, mat("stone", "#a29c8e"), [Vector2(0.7, 0.76), Vector2(1.05, 0.76), Vector2(1.08, 0.83), Vector2(1.03, 0.9), Vector2(0.72, 0.9), Vector2(0.7, 0.76)])
	lathe(n, mat("glass", "#1f4c5c"), [Vector2(0.0, 0.5), Vector2(0.72, 0.5), Vector2(0.0, 0.502)])
	var wood := mat("wood", "#6e4526")
	for x: float in [-0.95, 0.95]:
		tube(n, wood, [Vector3(x, 0.3, 0), Vector3(x, 2.35, 0)], 0.075, 8)
		for side: float in [-1.0, 1.0]:
			tube(n, wood, arc_points(Vector3(x, 1.75, 0), Vector3(x, 2.15, side * 0.05), Vector3(x, 2.3, side * 0.5), 7), 0.038, 6)
	tube(n, wood, [Vector3(-0.95, 1.85, 0), Vector3(0.95, 1.85, 0)], 0.075, 9)
	for i in 8:   # corda enrolada no sarilho
		tube(n, mat("plain", "#c2a873"), _coil(-0.22 + i * 0.05, 0.09), 0.018, 5)
	tube(n, mat("plain", "#c2a873"), [Vector3(0.05, 1.77, 0.05), Vector3(0.05, 1.3, 0.05)], 0.012, 5)
	tube(n, mat("iron", "#3b3d44"), [Vector3(0.95, 1.85, 0), Vector3(1.12, 1.85, 0), Vector3(1.12, 1.62, 0), Vector3(1.26, 1.62, 0)], 0.024, 6)
	lathe(n, mat("wood", "#8a5a34"), [Vector2(0.0, 0.0), Vector2(0.13, 0.0), Vector2(0.17, 0.26), Vector2(0.14, 0.26), Vector2(0.11, 0.05), Vector2(0.0, 0.05)], Vector3(0.05, 1.0, 0.05), 12)
	tube(n, mat("iron", "#3b3d44"), arc_points(Vector3(-0.11, 1.25, 0.05), Vector3(0.05, 1.46, 0.05), Vector3(0.21, 1.25, 0.05), 8), 0.012, 4)
	for side: float in [-1.0, 1.0]:
		var face := node(n, Vector3.ZERO, 0.0 if side < 0.0 else PI)
		_shingles(face, Vector3(0, 2.3, -0.68), Vector3(0, 2.78, 0), 2.3, "#8d4a36", "#a05640")
	solid(n, Vector3(0, 0.6, 0), Vector3(2.0, 1.2, 2.0))
	return n


static func _coil(x: float, radius: float) -> Array:
	var out: Array = []
	for i in 13:
		var a := TAU * float(i) / 12.0
		out.append(Vector3(x, 1.85 + sin(a) * radius, cos(a) * radius))
	return out


# --- Caramelo -------------------------------------------------------------------

## Vira-lata caramelo, de frente para -Z. Devolve o nó; "legs" e "tail" ficam em
## metadados para a animação (village_dog.gd).
static func dog(parent: Node3D) -> Node3D:
	var root := node(parent)
	var fur := mat("plain", "#c6823c")
	var shade := mat("plain", "#9c5f2a")
	var cream := mat("plain", "#f2ddb4")
	var black := mat("plain", "#1d1613")
	var body := node(root, Vector3(0, 0.34, 0))
	tube(body, fur, [Vector3(0, 0.0, 0.3), Vector3(0, 0.005, 0.25), Vector3(0, 0.0, 0.12), Vector3(0, -0.012, -0.03), Vector3(0, 0.0, -0.17), Vector3(0, 0.02, -0.25), Vector3(0, 0.03, -0.28)],
			[0.03, 0.115, 0.125, 0.135, 0.16, 0.12, 0.035], 14)
	ball(body, cream, Vector3(0, -0.045, -0.2), 0.11, Vector3(0.92, 0.95, 0.85))   # peito claro
	tube(body, fur, [Vector3(0, 0.02, -0.2), Vector3(0, 0.12, -0.29), Vector3(0, 0.19, -0.33)], [0.105, 0.085, 0.08], 12)
	var head := node(body, Vector3(0, 0.23, -0.35))
	ball(head, fur, Vector3.ZERO, 0.13, Vector3(1.0, 0.95, 0.98))
	tube(head, cream, [Vector3(0, -0.025, -0.07), Vector3(0, -0.038, -0.15), Vector3(0, -0.038, -0.2)], [0.072, 0.055, 0.035], 11)
	ball(head, black, Vector3(0, -0.012, -0.222), 0.028, Vector3(1.25, 0.95, 0.9))
	tube(head, shade, arc_points(Vector3(-0.038, -0.082, -0.15), Vector3(0, -0.1, -0.19), Vector3(0.038, -0.082, -0.15), 7), 0.006, 4)
	ball(head, mat("plain", "#e07a80"), Vector3(0.012, -0.095, -0.17), 0.022, Vector3(0.9, 0.45, 1.25))
	for side: float in [-1.0, 1.0]:
		ball(head, black, Vector3(side * 0.052, 0.022, -0.115), 0.023, Vector3(1, 1.15, 0.6))
		ball(head, mat("glow", "#ffffff", 0.6), Vector3(side * 0.045, 0.032, -0.132), 0.0065)
		ball(head, cream, Vector3(side * 0.055, 0.062, -0.1), 0.018, Vector3(1.2, 0.7, 0.6))
		# Orelha caída.
		tube(head, shade, [Vector3(side * 0.085, 0.085, 0.01), Vector3(side * 0.15, 0.095, 0.01), Vector3(side * 0.172, 0.01, -0.005), Vector3(side * 0.16, -0.055, -0.03)],
				[0.035, 0.052, 0.045, 0.012], 9)
	tube(body, mat("plain", "#b83a32"), circle_points(Vector3.ZERO, 0.092, 0.0, TAU, 18), 0.017, 6, Vector3(0, 0.12, -0.295)).rotation_degrees.x = -38.0
	ball(body, mat("iron", "#f2c14e"), Vector3(0, 0.035, -0.375), 0.026)
	var tail := node(body, Vector3(0, 0.05, 0.27))
	tube(tail, fur, arc_points(Vector3.ZERO, Vector3(0, 0.05, 0.18), Vector3(0, 0.27, 0.1), 8), [0.04, 0.042, 0.044, 0.043, 0.04, 0.036, 0.03, 0.022, 0.008], 9)
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		for front in 2:
			var z := -0.17 if front == 0 else 0.18
			var leg := node(root, Vector3(side * 0.09, 0.3, z))
			var path := [Vector3(0, 0.03, 0), Vector3(0, -0.13, 0.0 if front == 0 else 0.035), Vector3(0, -0.27, -0.005)]
			tube(leg, fur, path, [0.058, 0.038, 0.032], 9)
			ball(leg, cream, Vector3(0, -0.273, -0.018), 0.042, Vector3(1.0, 0.65, 1.3))
			legs.append([leg, (0.0 if front == 0 else PI) + (0.0 if side < 0.0 else PI)])
	root.set_meta("legs", legs)
	root.set_meta("tail", tail)
	root.set_meta("head", head)
	return root


# --- Fonte ----------------------------------------------------------------------

const _JET := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying float h;
void vertex() { h = VERTEX.y + VERTEX.x * 0.3; }
void fragment() {
	float flow = 0.5 + 0.5 * sin(h * 34.0 + TIME * 15.0);
	ALBEDO = mix(vec3(0.55, 0.80, 0.95), vec3(1.0), flow * 0.8);
	ALPHA = 0.45 + 0.4 * flow;
}
"""
const _POOL := """
shader_type spatial;
render_mode cull_disabled;
uniform float ring_radius = 1.0;
varying vec2 p;
void vertex() { p = VERTEX.xz; }
void fragment() {
	float r = length(p);
	float impact = sin((r - ring_radius) * 26.0 - TIME * 7.0 * sign(r - ring_radius)) * exp(-abs(r - ring_radius) * 4.0);
	float swell = sin(p.x * 7.0 + TIME * 1.7) * sin(p.y * 8.0 - TIME * 1.3);
	float foam = smoothstep(0.55, 0.95, impact) * 0.8;
	ALBEDO = mix(vec3(0.07, 0.30, 0.40), vec3(0.20, 0.55, 0.65), 0.5 + 0.35 * swell + 0.3 * impact);
	ALBEDO = mix(ALBEDO, vec3(0.88, 0.96, 1.0), foam);
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	EMISSION = vec3(0.02, 0.07, 0.09);
}
"""


static func _shader_mat(key: String, code: String, params := {}) -> ShaderMaterial:
	var sh: Shader = _cache.get(key)
	if sh == null:
		sh = Shader.new()
		sh.code = code
		_cache[key] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	for p: String in params:
		m.set_shader_parameter(p, params[p])
	return m


static func _splash(parent: Node3D, y: float, radius: float, amount: int) -> void:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.45
	p.preprocess = 0.45
	p.position = Vector3(0, y, 0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_radius = radius + 0.03
	pm.emission_ring_inner_radius = radius - 0.03
	pm.emission_ring_height = 0.0
	pm.emission_ring_axis = Vector3.UP
	pm.direction = Vector3.UP
	pm.spread = 40.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 0.95
	pm.gravity = Vector3(0, -4.5, 0)
	p.process_material = pm
	var drop := SphereMesh.new()
	drop.radius = 0.018
	drop.height = 0.036
	drop.radial_segments = 6
	drop.rings = 3
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color("#e4f4fc")
	drop.material = dm
	p.draw_pass_1 = drop
	parent.add_child(p)


static func _jets(parent: Node3D, count: int, offset: float, from_r: float, from_y: float, to_r: float, to_y: float, rise: float) -> void:
	var water := _shader_mat("jet", _JET)
	for i in count:
		var a := TAU * i / float(count) + offset
		var d := Vector3(sin(a), 0, -cos(a))
		var start := d * from_r + Vector3(0, from_y, 0)
		var end := d * to_r + Vector3(0, to_y, 0)
		var mid := d * lerpf(from_r, to_r, 0.62) + Vector3(0, from_y + rise * 2.0, 0)
		var path := arc_points(start, mid, end, 14)
		var radii: Array = []
		for k in path.size():
			radii.append(lerpf(0.034, 0.017, float(k) / (path.size() - 1)))
		var jet := tube(parent, water, path, radii, 6)
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		jet.set_meta("live", true)


## Chafariz de três andares: tanque com molduras, duas taças e pinha no topo.
static func fountain(parent: Node3D, at: Vector3) -> Node3D:
	var n := node(parent, at)
	n.name = "Fountain"
	var stone := mat("stone", "#b9b09f")
	var trim := mat("stone", "#d3cab6")
	var dark := mat("stone", "#857d70")
	lathe(n, dark, [Vector2(2.45, 0.0), Vector2(2.4, 0.1), Vector2(2.28, 0.14), Vector2(1.9, 0.14)], Vector3.ZERO, 40)
	# Tanque.
	lathe(n, stone, [Vector2(2.06, 0.12), Vector2(2.1, 0.22), Vector2(1.98, 0.3), Vector2(1.94, 0.6), Vector2(2.0, 0.66)], Vector3.ZERO, 40)
	lathe(n, trim, [Vector2(2.0, 0.66), Vector2(2.14, 0.72), Vector2(2.16, 0.8), Vector2(2.08, 0.87), Vector2(1.82, 0.87),
			Vector2(1.74, 0.82), Vector2(1.72, 0.72)], Vector3.ZERO, 40)
	lathe(n, stone, [Vector2(1.72, 0.72), Vector2(1.7, 0.28), Vector2(0.0, 0.26)], Vector3.ZERO, 40)
	for i in 8:   # pilastras com bola
		var a := TAU * (i + 0.5) / 8.0
		var d := Vector3(sin(a), 0, -cos(a))
		block(n, dark, Vector3(0.3, 0.7, 0.2), d * 2.03 + Vector3(0, 0.45, 0), Vector3(0, rad_to_deg(-a), 0), 0.07)
		block(n, trim, Vector3(0.4, 0.1, 0.34), d * 2.04 + Vector3(0, 0.89, 0), Vector3(0, rad_to_deg(-a), 0), 0.04)
		ball(n, trim, d * 2.04 + Vector3(0, 1.02, 0), 0.1)
		if i % 2 == 0:   # carranca de bronze nas faces
			var f := TAU * float(i) / 8.0 + TAU / 16.0 * 1.0
			var fd := Vector3(sin(f + TAU / 16.0), 0, -cos(f + TAU / 16.0))
			ball(n, mat("iron", "#b98a46"), fd * 1.97 + Vector3(0, 0.47, 0), 0.13, Vector3(1, 1.1, 0.6))
	lathe(n, _shader_mat("pool", _POOL, {"ring_radius": 1.34}), [Vector2(0.0, 0.7), Vector2(1.72, 0.7)], Vector3.ZERO, 40).set_meta("live", true)
	# Pedestal torneado e taça grande.
	lathe(n, trim, [Vector2(0.55, 0.26), Vector2(0.55, 0.5), Vector2(0.42, 0.62), Vector2(0.44, 0.76), Vector2(0.24, 0.9),
			Vector2(0.2, 1.05), Vector2(0.34, 1.32), Vector2(0.32, 1.44), Vector2(0.18, 1.54), Vector2(0.18, 1.62)], Vector3.ZERO, 24)
	lathe(n, stone, [Vector2(0.18, 1.58), Vector2(0.45, 1.62), Vector2(0.82, 1.76), Vector2(1.04, 1.92)], Vector3.ZERO, 32)
	lathe(n, trim, [Vector2(1.04, 1.92), Vector2(1.08, 1.98), Vector2(1.02, 2.03), Vector2(0.92, 2.02), Vector2(0.86, 1.93), Vector2(0.4, 1.83), Vector2(0.0, 1.81)], Vector3.ZERO, 32)
	for i in 16:   # gomos sob a taça
		var a := TAU * i / 16.0
		var d := Vector3(sin(a), 0, -cos(a))
		tube(n, trim, [d * 0.3 + Vector3(0, 1.585, 0), d * 0.68 + Vector3(0, 1.69, 0), d * 0.98 + Vector3(0, 1.88, 0)], [0.02, 0.045, 0.03], 6)
	lathe(n, _shader_mat("pool", _POOL, {"ring_radius": 0.66}), [Vector2(0.0, 1.955), Vector2(0.92, 1.955)], Vector3.ZERO, 32).set_meta("live", true)
	# Coluna do meio, taça de cima e pinha.
	lathe(n, trim, [Vector2(0.22, 1.82), Vector2(0.14, 2.0), Vector2(0.12, 2.22), Vector2(0.2, 2.36), Vector2(0.11, 2.46), Vector2(0.11, 2.52)])
	lathe(n, stone, [Vector2(0.1, 2.5), Vector2(0.3, 2.55), Vector2(0.55, 2.7)])
	lathe(n, trim, [Vector2(0.55, 2.7), Vector2(0.58, 2.76), Vector2(0.52, 2.79), Vector2(0.44, 2.73), Vector2(0.0, 2.68)])
	lathe(n, _shader_mat("pool", _POOL, {"ring_radius": 0.12}), [Vector2(0.0, 2.75), Vector2(0.47, 2.75)]).set_meta("live", true)
	# No lugar da pinha, cristais iguais ao da torre do castelo.
	lathe(n, trim, [Vector2(0.09, 2.68), Vector2(0.09, 2.86), Vector2(0.2, 2.96), Vector2(0.0, 3.0)])
	var kit: GDScript = load("res://scripts/world/castle_kit.gd")
	kit.gem(n, Vector3(0, 3.5, 0), 0.24, 0.85, 0.55)
	for i in 5:
		var a := TAU * i / 5.0
		var shard: Node3D = kit.gem(n, Vector3(cos(a) * 0.2, 3.2, sin(a) * 0.2), 0.11, 0.42 + 0.1 * (i % 2), 0.3)
		shard.rotation = Vector3(sin(a) * 0.45, 0, -cos(a) * 0.45)
	# Água: do topo para a taça de cima, dela para a grande e dela para o tanque.
	_jets(n, 5, 0.3, 0.05, 3.2, 0.3, 2.76, 0.2)
	_jets(n, 6, 0.0, 0.55, 2.76, 0.72, 1.97, 0.1)
	_jets(n, 10, 0.31, 1.06, 2.0, 1.36, 0.72, 0.16)
	_splash(n, 0.72, 1.34, 90)
	_splash(n, 1.97, 0.68, 40)
	solid(n, Vector3(0, 0.6, 0), Vector3(3.5, 1.2, 3.5))
	solid(n, Vector3(0, 0.45, 0), Vector3(2.4, 0.9, 4.0))
	solid(n, Vector3(0, 0.45, 0), Vector3(4.0, 0.9, 2.4))
	return n


# --- Juntar malhas --------------------------------------------------------------

static func _signature(m: Material) -> String:
	if not m is StandardMaterial3D:
		return "id:%d" % m.get_instance_id()
	var s := m as StandardMaterial3D
	return "%s|%s|%s|%.2f|%.2f|%s|%s|%.2f|%d|%d|%s|%s|%.2f|%d" % [s.albedo_color, s.albedo_texture, s.normal_texture, s.roughness, s.metallic,
			s.emission if s.emission_enabled else Color.BLACK, s.emission_enabled, s.emission_energy_multiplier, s.cull_mode, s.transparency,
			s.uv1_scale, s.uv1_triplanar, s.normal_scale, s.stencil_mode]


static func _is_live(n: Node, root: Node) -> bool:
	while n != null and n != root:
		if n.has_meta("live") or not (n as Node3D).visible:
			return true
		n = n.get_parent()
	return false


class Bucket:
	var material: Material
	var shadow := 0
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()


static var _read := {}      # malha -> dados de cada superfície, só durante a montagem


## Os dados da malha sem perguntar à placa de vídeo. surface_get_arrays() lê de volta da placa e
## espera por ela: eram 24 mil leituras e 7 s da abertura. Quem recebe não deve alterar os vetores.
static func _arrays_of(mesh: Mesh, surface: int) -> Array:
	if mesh is PrimitiveMesh and mesh.get_class() != "PrimitiveMesh" and not (mesh as PrimitiveMesh).flip_faces:
		return (mesh as PrimitiveMesh).get_mesh_arrays()
	if _read.is_empty():
		_forget_later()
	if not _read.has(mesh):
		_read[mesh] = {}
	var kept: Dictionary = _read[mesh]
	if not kept.has(surface):
		kept[surface] = mesh.surface_get_arrays(surface)
	return kept[surface]


## Montando em fatias, os dados valem até o mundo ficar pronto (world_manager.gd chama forget()).
static func _forget_later() -> void:
	if not WorldBuild.sliced:
		forget.call_deferred()


static func forget() -> void:
	_read.clear()


## st.commit() que já deixa os dados à mão para o bake(), que vem logo depois.
static func commit(st: SurfaceTool) -> ArrayMesh:
	var arrays := st.commit_to_arrays()
	var mesh := ArrayMesh.new()
	if arrays[Mesh.ARRAY_VERTEX] == null or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return mesh
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if arrays[Mesh.ARRAY_TANGENT] == null and arrays[Mesh.ARRAY_NORMAL] != null:
		# sem tangente o motor grava esta, tirada da normal: a mesma conta, para fundir igual
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var tangents := PackedFloat32Array()
		tangents.resize(normals.size() * 4)
		for i in normals.size():
			var n := normals[i]
			var t := Vector3(n.z, -n.x, n.y).cross(n).normalized()
			tangents[i * 4] = t.x
			tangents[i * 4 + 1] = t.y
			tangents[i * 4 + 2] = t.z
			tangents[i * 4 + 3] = 1.0
		arrays[Mesh.ARRAY_TANGENT] = tangents
	if _read.is_empty():
		_forget_later()
	_read[mesh] = {0: arrays, "once": true}
	return mesh


## Funde as peças paradas de `root` numa malha por material. Muito menos chamadas
## de desenho; o que se mexe fica marcado com a meta "live" e não é tocado.
static func bake(root: Node3D) -> void:
	var groups := {}
	var spent: Array[MeshInstance3D] = []
	var inverse := root.global_transform.affine_inverse()
	for found: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		if mi.mesh == null or mi.skin != null or _is_live(mi, root):
			continue
		var usable := true
		for s in mi.mesh.get_surface_count():
			# Shader só entra na fusão se for marcado: os que dependem do espaço local
			# da peça (balanço, por exemplo) quebrariam.
			var active := mi.get_active_material(s)
			if not (active is StandardMaterial3D or (active != null and active.has_meta("bakeable"))):
				usable = false
		if not usable:
			continue
		var xf := inverse * mi.global_transform
		var turn := xf.basis.inverse().transposed()
		var mirrored := xf.basis.determinant() < 0.0
		for s in mi.mesh.get_surface_count():
			var arrays := _arrays_of(mi.mesh, s)
			var material := mi.get_active_material(s)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var has_t: bool = arrays[Mesh.ARRAY_TANGENT] != null and not (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).is_empty()
			var has_uv: bool = arrays[Mesh.ARRAY_TEX_UV] != null and not (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).is_empty()
			var has_c: bool = arrays[Mesh.ARRAY_COLOR] != null and not (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty()
			var key := "%s|%d%d%d|%d" % [_signature(material), int(has_t), int(has_uv), int(has_c), mi.cast_shadow]
			if not groups.has(key):
				var fresh := Bucket.new()
				fresh.material = material
				fresh.shadow = mi.cast_shadow
				groups[key] = fresh
			var g: Bucket = groups[key]
			var base := g.v.size()
			# A peça inteira de uma vez, na conta nativa do motor: vértice por vértice em script
			# isto levava segundos da abertura.
			var normals: PackedVector3Array = Transform3D(turn, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			if not turn.is_conformal() or not is_equal_approx(turn.x.length_squared(), 1.0):
				for i in normals.size():
					normals[i] = normals[i].normalized()
			g.v.append_array(xf * vertices)
			g.n.append_array(normals)
			if has_t:
				var tangents: PackedFloat32Array = (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
				for i in vertices.size():
					var t := (xf.basis * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])).normalized()
					tangents[i * 4] = t.x
					tangents[i * 4 + 1] = t.y
					tangents[i * 4 + 2] = t.z
					if mirrored:
						tangents[i * 4 + 3] = -tangents[i * 4 + 3]
				g.t.append_array(tangents)
			if has_uv:
				g.uv.append_array(arrays[Mesh.ARRAY_TEX_UV])
			if has_c:
				g.c.append_array(arrays[Mesh.ARRAY_COLOR])
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if indices.is_empty():
				indices.resize(vertices.size())
				for i in vertices.size():
					indices[i] = i
			var shifted := PackedInt32Array()
			shifted.resize(indices.size())
			for i in range(0, indices.size(), 3):
				shifted[i] = indices[i] + base
				shifted[i + 1] = indices[i + (2 if mirrored else 1)] + base
				shifted[i + 2] = indices[i + (1 if mirrored else 2)] + base
			g.i.append_array(shifted)
		spent.append(mi)
	for g: Bucket in groups.values():
		if g.v.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.v
		arrays[Mesh.ARRAY_NORMAL] = g.n
		arrays[Mesh.ARRAY_INDEX] = g.i
		if not g.t.is_empty():
			arrays[Mesh.ARRAY_TANGENT] = g.t
		if not g.uv.is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = g.uv
		if not g.c.is_empty():
			arrays[Mesh.ARRAY_COLOR] = g.c
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "Baked"
		mi.mesh = mesh
		mi.material_override = g.material
		mi.cast_shadow = g.shadow as GeometryInstance3D.ShadowCastingSetting
		root.add_child(mi, true)
	for mi in spent:
		if _read.has(mi.mesh) and (_read[mi.mesh] as Dictionary).has("once"):
			_read.erase(mi.mesh)      # peça feita na hora: já foi para a malha fundida
		if mi.get_child_count() == 0:
			mi.get_parent().remove_child(mi)
			mi.queue_free()
		else:
			mi.mesh = null
