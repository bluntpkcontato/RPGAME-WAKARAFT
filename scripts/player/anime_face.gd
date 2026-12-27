extends RefCounted
## Rosto de anime do herói: copia os triângulos da frente da cabeça (com ossos, pesos e
## formatos de rosto) um milímetro para fora e desenha neles os olhos, sobrancelhas e boca
## (shaders/anime_face.gdshader). As íris são as geradas em assets/characters/hero/iris.

const SHADER := preload("res://shaders/anime_face.gdshader")
const IRIS := {
	"castanho": "01_castanho", "escuro": "06_escuro", "mel": "05_ambar", "ambar": "05_ambar",
	"verde": "02_avela", "azul": "03_azul_gelo", "cinza": "04_cinza", "violeta": "07_violeta",
}
const OFFSET := 0.0011
const LIFT := 0.013      # o máximo que a membrana dos olhos sai da pele

static var _cache := {}


static func iris(color_id: String) -> Texture2D:
	return load("res://assets/characters/hero/iris/T_Iris_%s.png" % IRIS.get(color_id, "01_castanho"))


## Textura (e máscara) do olhar desenhado de número `n` (1 a 8), ou null.
static func look_texture(n: int, mask := false) -> Texture2D:
	if n < 1 or n > 8:
		return null
	return load("res://assets/characters/hero/olhares/T_Olhar_%02d%s.png" % [n, "_mask" if mask else ""])


## Cria a malha do rosto ao lado do corpo. Devolve null se o corpo não for o esperado.
static func build(model: Node3D) -> MeshInstance3D:
	for body: MeshInstance3D in model.find_children("Body", "MeshInstance3D", true, false):
		var mesh := _face_mesh(body.mesh as ArrayMesh)
		if mesh == null:
			return null
		var face := MeshInstance3D.new()
		face.name = "face_features"
		face.mesh = mesh
		face.skin = body.skin
		face.transform = body.transform
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		face.lod_bias = 128.0
		body.get_parent().add_child(face)
		face.skeleton = body.skeleton
		return face
	return null


static func _face_mesh(source: ArrayMesh) -> ArrayMesh:
	if source == null:
		return null
	if _cache.has(source):
		return _cache[source]
	var surface := -1
	for i in source.get_surface_count():
		var mat := source.surface_get_material(i)
		if mat != null and mat.resource_name.begins_with("Mat_Skin"):
			surface = i
	if surface < 0:
		return null
	var arrays := source.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# triângulos da frente da cabeça
	var map := {}
	var order := PackedInt32Array()
	var triangles := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		var keep := true
		for k in 3:
			var v := indices[t + k]
			var p := points[v]
			if p.y < 1.49 or p.y > 1.71 or absf(p.x) > 0.1 or p.z < 0.045 or (normals[v].z < 0.15 and _eye_reach(p) > 1.0):
				keep = false
				break
		if not keep:
			continue
		for k in 3:
			var v := indices[t + k]
			if not map.has(v):
				map[v] = order.size()
				order.append(v)
			triangles.append(map[v])
	if triangles.is_empty():
		return null

	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var place := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var shift := _smooth_sockets(points, normals, order, triangles)
	for i in order.size():
		var v := order[i]
		place.append(points[v] + shift[i])
		uv2.append(Vector2(points[v].x, points[v].y))
	out[Mesh.ARRAY_VERTEX] = place
	out[Mesh.ARRAY_NORMAL] = _pick_vectors(normals, order)
	out[Mesh.ARRAY_TEX_UV2] = uv2
	out[Mesh.ARRAY_INDEX] = triangles
	if arrays[Mesh.ARRAY_TANGENT] != null:
		out[Mesh.ARRAY_TANGENT] = _pick_stride(arrays[Mesh.ARRAY_TANGENT], order, 4)
	var bones: Variant = arrays[Mesh.ARRAY_BONES]
	if bones != null:
		var per := int(bones.size() / points.size())
		out[Mesh.ARRAY_BONES] = _pick_stride(bones, order, per)
		out[Mesh.ARRAY_WEIGHTS] = _pick_stride(arrays[Mesh.ARRAY_WEIGHTS], order, per)

	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		mesh.add_blend_shape(source.get_blend_shape_name(i))
	var shapes: Array = []
	for shape: Array in source.surface_get_blend_shape_arrays(surface):
		var copy := []
		copy.resize(Mesh.ARRAY_MAX)
		var vertex := _pick_vectors(shape[Mesh.ARRAY_VERTEX], order)
		if source.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
			for i in vertex.size():
				vertex[i] += shift[i]
		copy[Mesh.ARRAY_VERTEX] = vertex
		copy[Mesh.ARRAY_NORMAL] = _pick_vectors(shape[Mesh.ARRAY_NORMAL], order)
		if out[Mesh.ARRAY_TANGENT] != null:
			copy[Mesh.ARRAY_TANGENT] = _pick_stride(shape[Mesh.ARRAY_TANGENT], order, 4)
		shapes.append(copy)
	var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, shapes, {}, flags)
	var tag := StandardMaterial3D.new()
	tag.resource_name = "Mat_Face"
	mesh.surface_set_material(0, tag)
	_cache[source] = mesh
	return mesh


## Distância ao olho mais perto, em "tamanhos de órbita" (1 = borda).
static func _eye_reach(p: Vector3) -> float:
	return Vector2((absf(p.x) - 0.050) / 0.042, (p.y - 1.6425) / 0.024).length()


## Quanto cada ponto da folha sai da pele. Em volta dos olhos ela vira uma membrana esticada por
## cima da órbita: o olho desenhado é plano e, dobrado no degrau da pálpebra esculpida, aparecia
## quebrado de lado. Só vai para a frente, então a pele nunca fura o desenho.
static func _smooth_sockets(points: PackedVector3Array, normals: PackedVector3Array, order: PackedInt32Array, triangles: PackedInt32Array) -> PackedVector3Array:
	var spots := {}      # vértices repetidos nas emendas contam como um ponto só
	var weld := PackedInt32Array()
	var depth := PackedFloat32Array()
	var near := []
	var limit := PackedFloat32Array()
	var loose := PackedInt32Array()
	for v in order:
		var key := points[v].snapped(Vector3.ONE * 0.00005)
		if not spots.has(key):
			spots[key] = depth.size()
			if _eye_reach(points[v]) < 1.0:
				loose.append(depth.size())
			depth.append(points[v].z)
			# perto da têmpora quase nada: senão o olho de longe passa do contorno do rosto
			limit.append(points[v].z + LIFT * (1.0 - smoothstep(0.052, 0.076, absf(points[v].x)) * 0.9))
			near.append({})
		weld.append(spots[key])
	for t in range(0, triangles.size(), 3):
		for k in 3:
			var a := weld[triangles[t + k]]
			var b := weld[triangles[t + (k + 1) % 3]]
			if a != b:
				var p := points[order[triangles[t + k]]]
				var q := points[order[triangles[t + (k + 1) % 3]]]
				var pull := 1.0 / maxf(Vector2(p.x - q.x, p.y - q.y).length(), 0.0005)      # vizinho perto puxa mais
				near[a][b] = pull
				near[b][a] = pull
	for turn in 160:
		for s in loose:
			var sum := 0.0
			var total := 0.0
			for other: int in near[s]:
				sum += depth[other] * float(near[s][other])
				total += float(near[s][other])
			if total > 0.0:
				depth[s] = maxf(depth[s], minf(sum / total, limit[s]))
	var shift := PackedVector3Array()
	for i in order.size():
		var v := order[i]
		shift.append(normals[v] * OFFSET + Vector3(0.0, 0.0, depth[weld[i]] - points[v].z))
	return shift


static func _pick_vectors(values: PackedVector3Array, order: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(order.size())
	for i in order.size():
		out[i] = values[order[i]]
	return out


static func _pick_stride(values: Variant, order: PackedInt32Array, stride: int) -> Variant:
	var out: Variant = values.duplicate()
	out.resize(order.size() * stride)
	for i in order.size():
		for k in stride:
			out[i * stride + k] = values[order[i] * stride + k]
	return out
