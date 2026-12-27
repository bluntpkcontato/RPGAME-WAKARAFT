extends RefCounted
## Acabamento de pedra talhada do golem das runas: quinas chanfradas e gastas, rachaduras,
## musgo e âmbar aceso. As peças continuam em código; aqui elas ganham malha e pintura.
## Texturas: tools/make_golem_textures.py.

const DIR := "res://assets/enemies/textures/golem_"
const BEVEL := 0.032

class Build:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()


## `tones`: [cor da face, cor da quina gasta]. `skin`: stone, moss ou amber.
static func material(skin: String, face: String, edge: String, rough := 0.8, tile := 0.85) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.set_meta("tones", [Color(face), Color(edge)])
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = rough
	mat.metallic_specular = 0.45 if rough < 0.6 else 0.3
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * tile
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(DIR + skin + ".png"):
		mat.albedo_texture = load(DIR + skin + ".png")
	if skin != "amber" and ResourceLoader.exists(DIR + skin + "_n.png"):
		mat.normal_enabled = true
		mat.normal_texture = load(DIR + skin + "_n.png")
		mat.normal_scale = 0.9
	return mat


static func amber(hex: String, energy: float) -> StandardMaterial3D:
	var mat := material("amber", "ffffff", "b5703c", 0.35, 1.7)
	mat.albedo_color = Color(hex)
	mat.emission_enabled = true
	mat.emission = Color(hex)
	mat.emission_energy_multiplier = energy
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.emission_texture = mat.albedo_texture
	return mat


## Malha com cada face recuada e um chanfro em volta. `pairs`: [malha, transform].
static func chamfer(pairs: Array, tones: Array, mossy: bool) -> ArrayMesh:
	var out := Build.new()
	for pair: Array in pairs:
		_chamfer_one((pair[0] as Mesh).get_faces(), pair[1], tones, mossy, out)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out.v
	arrays[Mesh.ARRAY_NORMAL] = out.n
	arrays[Mesh.ARRAY_COLOR] = out.c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _chamfer_one(faces: PackedVector3Array, frame: Transform3D, tones: Array, mossy: bool, out: Build) -> void:
	# Triângulos vizinhos no mesmo plano viram uma face só.
	var ids := {}
	var at := PackedVector3Array()
	var tris: Array = []
	var owner_of := {}
	for i in range(0, faces.size(), 3):
		var tri := PackedInt32Array()
		for k in 3:
			var p := frame * faces[i + k]
			var key := p.snapped(Vector3.ONE * 0.001)
			if not ids.has(key):
				ids[key] = at.size()
				at.append(p)
			tri.append(ids[key])
		if tri[0] == tri[1] or tri[1] == tri[2] or tri[0] == tri[2]:
			continue
		var normal := (at[tri[2]] - at[tri[0]]).cross(at[tri[1]] - at[tri[0]]).normalized()
		tris.append([tri, normal, -1])
		for k in 3:
			owner_of[Vector2i(tri[k], tri[(k + 1) % 3])] = tris.size() - 1
	var groups: Array = []
	for t in tris.size():
		if tris[t][2] >= 0:
			continue
		var members := [t]
		tris[t][2] = groups.size()
		var head := 0
		while head < members.size():
			var tri: PackedInt32Array = tris[members[head]][0]
			head += 1
			for k in 3:
				var other: int = owner_of.get(Vector2i(tri[(k + 1) % 3], tri[k]), -1)
				if other >= 0 and tris[other][2] < 0 and (tris[other][1] as Vector3).dot(tris[t][1]) > 0.985:
					tris[other][2] = groups.size()
					members.append(other)
		groups.append([members, tris[t][1]])
	var corner := PackedVector3Array()
	corner.resize(at.size())
	var loops: Array = []
	for g in groups.size():
		var next := {}
		for t: int in groups[g][0]:
			var tri: PackedInt32Array = tris[t][0]
			for k in 3:
				var a := tri[k]
				var b := tri[(k + 1) % 3]
				var other: int = owner_of.get(Vector2i(b, a), -1)
				if other < 0 or tris[other][2] != g:
					next[b] = a   # anti-horário visto de fora
		var loop := PackedInt32Array()
		if not next.is_empty():
			var start: int = next.keys()[0]
			var here := start
			while loop.size() <= next.size():
				loop.append(here)
				here = next.get(here, start)
				if here == start:
					break
		loops.append(loop)
		for p: int in loop:
			corner[p] += groups[g][1] as Vector3
	for g in groups.size():
		var loop: PackedInt32Array = loops[g]
		var count := loop.size()
		if count < 3:
			continue
		var normal: Vector3 = groups[g][1]
		var middle := Vector3.ZERO
		for p: int in loop:
			middle += at[p] / count
		var room := INF
		for i in count:
			var along := (at[loop[(i + 1) % count]] - at[loop[i]]).normalized()
			room = minf(room, (middle - at[loop[i]]).cross(along).length())
		var width := minf(BEVEL, room * 0.24)
		var up := clampf(normal.y, -1.0, 1.0)
		var face: Color = (tones[0] as Color) * (0.86 + 0.16 * up)
		if mossy and up > 0.55:
			face = face.lerp(Color("66784a"), 0.45 * smoothstep(0.55, 0.95, up))
		face.a = 1.0
		var worn: Color = tones[1]
		var inner := PackedVector3Array()
		for i in count:
			var p := at[loop[i]]
			var into := normal.cross((p - at[loop[i - 1]]).normalized())
			var onto := normal.cross((at[loop[(i + 1) % count]] - p).normalized())
			inner.append(p + (into + onto) / maxf(1.0 + into.dot(onto), 0.35) * width)
		for i in count:
			var j := (i + 1) % count
			var pi := at[loop[i]]
			var pj := at[loop[j]]
			var ni := corner[loop[i]].normalized()
			var nj := corner[loop[j]].normalized()
			_tri(out, pi, inner[j], pj, ni, normal, nj, worn, face, worn)
			_tri(out, pi, inner[i], inner[j], ni, normal, normal, worn, face, face)
			if i > 0 and i < count - 1:
				_tri(out, inner[0], inner[j], inner[i], normal, normal, normal, face, face, face)


static func _tri(out: Build, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	out.v.append_array([a, b, c])
	out.n.append_array([na, nb, nc])
	out.c.append_array([ca, cb, cc])


## Fagulhas e luz quente saindo do coração.
static func hearth(seal: Node3D) -> void:
	var light := OmniLight3D.new()
	light.name = "HeartLight"
	light.light_color = Color("#ff9d3c")
	light.light_energy = 1.3
	light.omni_range = 2.6
	light.position = Vector3(0, 0, -0.5)
	seal.add_child(light)
	var sparks := CPUParticles3D.new()
	sparks.name = "HeartSparks"
	sparks.amount = 16
	sparks.lifetime = 1.1
	sparks.local_coords = false
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.24
	sparks.position = Vector3(0, 0, -0.2)
	sparks.direction = Vector3(0, 0.6, -1)
	sparks.spread = 60.0
	sparks.gravity = Vector3(0, 0.7, 0)
	sparks.initial_velocity_min = 0.25
	sparks.initial_velocity_max = 0.9
	sparks.angular_velocity_min = -300.0
	sparks.angular_velocity_max = 300.0
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.3))
	fade.add_point(Vector2(0.15, 1))
	fade.add_point(Vector2(1, 0))
	sparks.scale_amount_curve = fade
	var bit := BoxMesh.new()
	bit.size = Vector3(0.022, 0.05, 0.022)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(2.0, 1.15, 0.4)
	bit.material = mat
	sparks.mesh = bit
	seal.add_child(sparks)
