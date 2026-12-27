extends SceneTree
## Gera as malhas low poly dos efeitos em res://vfx/meshes (facetas com normal reta):
##   godot --headless --path . --script res://tools/vfx/make_meshes.gd
## Tamanho 1: o efeito escala. puff, rock e chip têm centro no meio; flame, crystal e
## spike nascem na base; needle e splinter são compridas no eixo Y.

const OUT := "res://vfx/meshes/"
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_rng.seed = 41
	_save("puff", _ball(1, 0.5, 0.13, Vector3(1, 0.92, 1)))
	_save("fireball", _ball(2, 0.5, 0.0, Vector3(1, 1, 1)))
	_save("rock", _ball(0, 0.5, 0.26, Vector3(1, 0.78, 0.9)))
	_save("chip", _spindle(4, [[-0.32, 0.0], [-0.02, 0.3], [0.42, 0.0]], 0.22, 0.45))
	_save("needle", _spindle(4, [[-0.5, 0.0], [0.18, 0.055], [0.5, 0.0]], 0.0, 1.0))
	_save("splinter", _spindle(4, [[-0.5, 0.02], [-0.3, 0.09], [0.3, 0.07], [0.5, 0.0]], 0.2, 0.5))
	_save("crystal", _spindle(6, [[-0.06, 0.13], [0.58, 0.17], [1.0, 0.0]], 0.1, 1.0))
	_save("spike", _spindle(5, [[-0.05, 0.2], [0.35, 0.13], [1.0, 0.0]], 0.15, 1.0))
	_save("flame", _flame())
	_save("star", _star())
	_save("drop", _spindle(5, [[-0.3, 0.0], [-0.1, 0.2], [0.5, 0.0]], 0.0, 1.0))
	print("MALHAS OK")
	quit()


func _save(name: String, triangles: PackedVector3Array) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var middle := Vector3.ZERO
	for p in triangles:
		middle += p / triangles.size()
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var normal := (c - a).cross(b - a)
		if normal.length_squared() < 0.0000001:
			continue
		normal = normal.normalized()
		if normal.dot((a + b + c) / 3.0 - Vector3(middle.x, clampf((a.y + b.y + c.y) / 3.0, middle.y * 0.6, middle.y * 1.4), middle.z)) < 0.0:
			normal = -normal
			var swap := b
			b = c
			c = swap
		for p: Vector3 in [a, b, c]:
			tool.set_normal(normal)
			tool.set_uv(Vector2(0.5, 0.5))
			tool.add_vertex(p)
	ResourceSaver.save(tool.commit(), OUT + name + ".res")


## Icosfera irregular. Cantos iguais recebem o mesmo desvio, para a malha não abrir.
func _ball(cuts: int, radius: float, rough: float, squash: Vector3) -> PackedVector3Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
			3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	var points := PackedVector3Array()
	for f: int in faces:
		points.append((v[f] as Vector3).normalized())
	for cut in cuts:
		var finer := PackedVector3Array()
		for i in range(0, points.size(), 3):
			var a := points[i]
			var b := points[i + 1]
			var c := points[i + 2]
			var ab := (a + b).normalized()
			var bc := (b + c).normalized()
			var ca := (c + a).normalized()
			finer.append_array(PackedVector3Array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]))
		points = finer
	var bump := {}
	for i in points.size():
		var key := points[i].snapped(Vector3.ONE * 0.001)
		if not bump.has(key):
			bump[key] = 1.0 + _rng.randf_range(-rough, rough)
		points[i] = points[i] * float(bump[key]) * radius * squash
	return points


## Sólido de anéis [altura, raio] em volta do eixo Y; `flat` achata a profundidade.
func _spindle(sides: int, rows: Array, rough: float, flat: float) -> PackedVector3Array:
	var rings := []
	for row: Array in rows:
		var ring := PackedVector3Array()
		for i in sides:
			var a := TAU * i / sides
			var r := float(row[1]) * (1.0 + _rng.randf_range(-rough, rough))
			ring.append(Vector3(cos(a) * r, float(row[0]), sin(a) * r * flat))
		rings.append(ring)
	return _skin(rings, sides)


func _skin(rings: Array, sides: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in rings.size() - 1:
		for i in sides:
			var j := (i + 1) % sides
			out.append_array(PackedVector3Array([rings[k][i], rings[k + 1][i], rings[k][j], rings[k][j], rings[k + 1][i], rings[k + 1][j]]))
	return out


## Labareda: gota facetada que torce e termina em ponta.
func _flame() -> PackedVector3Array:
	var rings := []
	for row: Array in [[0.0, 0.1, 0.0], [0.1, 0.23, 0.01], [0.24, 0.27, 0.04], [0.4, 0.22, 0.05], [0.56, 0.15, 0.0], [0.72, 0.09, -0.06], [0.87, 0.04, -0.09], [1.0, 0.0, -0.05]]:
		var ring := PackedVector3Array()
		for i in 7:
			var a := TAU * i / 7.0 + float(row[0]) * 1.5
			ring.append(Vector3(cos(a) * float(row[1]) + float(row[2]), float(row[0]), sin(a) * float(row[1])))
		rings.append(ring)
	return _skin(rings, 7)


func _star() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 10:
		var a := TAU * i / 10.0 + PI * 0.5
		var b := TAU * (i + 1) / 10.0 + PI * 0.5
		var p := Vector3(cos(a), sin(a), 0) * (0.5 if i % 2 == 0 else 0.22)
		var q := Vector3(cos(b), sin(b), 0) * (0.5 if i % 2 == 1 else 0.22)
		for z: float in [0.14, -0.14]:
			out.append_array(PackedVector3Array([p, q, Vector3(0, 0, z)]))
	return out
