extends RefCounted
## Olhos e boca de anime nos monstros (shaders/mob_face.gdshader): copia os triângulos da
## cara (com ossos e pesos) 2 mm para fora e desenha neles o rosto. Cada monstro tem a sua
## receita em FACES, em metros do modelo (o GLB olha para +Z).

const SHADER := preload("res://shaders/mob_face.gdshader")
const IRIS := "res://assets/characters/hero/iris/T_Iris_%s.png"
const OFFSET := 0.003

## rect = onde procurar a cara (x, y, largura, altura); zmax = ignora o que está mais à
## frente (aba do chapéu); zmin = o que está atrás (dorso do lobo); o resto vai direto ao shader.
const FACES := {
	"goblin": {"rect": Rect2(-0.2, 0.84, 0.4, 0.32), "eye_at": Vector2(0.075, 1.04), "eye_size": Vector2(0.037, 0.026),
			"iris": "05_ambar", "iris_size": 1.2, "sclera": Color(0.95, 0.85, 0.5), "tilt": 0.42, "lid": 0.42, "brows": true,
			"mouth_at": Vector2(0.0, 0.925), "mouth_w": 0.07, "mouth_curve": -0.4, "fangs": 2, "fang_h": 0.026},
	"mecawolf": {"rect": Rect2(-0.34, 1.62, 0.68, 0.5), "eye_at": Vector2(0.13, 1.93), "eye_size": Vector2(0.062, 0.036),
			"iris": "08_teal_fenda", "iris_size": 1.2, "slit": true, "glow": 0.9, "sclera": Color(0.15, 0.3, 0.35), "tilt": 0.4, "lid": 0.4, "brows": true,
			"mouth_at": Vector2(0.0, 1.72), "mouth_w": 0.17, "mouth_curve": -0.3, "fangs": 4, "fang_h": 0.045},
	"scorpion_fox": {"rect": Rect2(-0.25, 0.5, 0.5, 0.4), "eye_at": Vector2(0.115, 0.79), "eye_size": Vector2(0.042, 0.03),
			"iris": "05_ambar", "iris_size": 1.2, "slit": true, "sclera": Color(0.9, 0.75, 0.4), "tilt": 0.38, "lid": 0.38, "brows": true,
			"mouth_at": Vector2(0.0, 0.575), "mouth_w": 0.075, "mouth_curve": -0.25, "fangs": 2, "fang_h": 0.024},
	"skeleton_mage": {"rect": Rect2(-0.2, 1.36, 0.4, 0.26), "eye_at": Vector2(0.07, 1.47), "eye_size": Vector2(0.036, 0.028),
			"zmax": 0.3, "iris": "07_violeta", "iris_size": 1.25, "glow": 1.0, "sclera": Color(0.08, 0.04, 0.14), "tilt": 0.3, "lid": 0.3,
			"mouth_at": Vector2(0.0, 1.36), "mouth_w": 0.075, "mouth_curve": -0.2, "fangs": 0},
	"troll": {"rect": Rect2(-0.55, 2.6, 1.1, 0.75), "eye_at": Vector2(0.2, 3.1), "eye_size": Vector2(0.075, 0.048),
			"iris": "05_ambar", "iris_size": 1.2, "iris_tint": Color(1.0, 0.5, 0.35), "sclera": Color(0.9, 0.7, 0.5), "tilt": 0.42, "lid": 0.45, "brows": true,
			"mouth_at": Vector2(0.0, 2.8), "mouth_w": 0.3, "mouth_curve": -0.4, "mouth_depth": 0.12, "mouth_th": 0.012, "fangs": 2, "fang_h": 0.1},
	"wolf": {"rect": Rect2(-0.22, 0.62, 0.44, 0.42), "zmin": 0.7, "eye_at": Vector2(0.1, 0.93), "eye_size": Vector2(0.042, 0.026),
			"iris": "05_ambar", "iris_size": 1.2, "slit": true, "glow": 0.5, "sclera": Color(0.85, 0.7, 0.35), "tilt": 0.42, "lid": 0.4,
			"mouth_at": Vector2(0.0, 0.72), "mouth_w": 0.1, "mouth_curve": -0.3, "fangs": 2, "fang_h": 0.04},
	"frost_wolf": {"rect": Rect2(-0.22, 0.62, 0.44, 0.42), "zmin": 0.7, "eye_at": Vector2(0.1, 0.93), "eye_size": Vector2(0.042, 0.026),
			"iris": "03_azul_gelo", "iris_size": 1.2, "slit": true, "glow": 0.7, "sclera": Color(0.62, 0.82, 0.95), "tilt": 0.42, "lid": 0.4,
			"mouth_at": Vector2(0.0, 0.72), "mouth_w": 0.1, "mouth_curve": -0.3, "fangs": 2, "fang_h": 0.04},
}

static var _meshes := {}


static func has_face(kind: String) -> bool:
	return FACES.has(kind)


## Monta a cara de `kind` ao lado da malha do corpo. Devolve o nó (ou null).
static func build(body: MeshInstance3D, kind: String) -> MeshInstance3D:
	if not FACES.has(kind) or body.mesh == null:
		return null
	var key := "%s:%d" % [kind, body.mesh.get_instance_id()]
	if not _meshes.has(key):
		_meshes[key] = _patch(body.mesh as ArrayMesh, FACES[kind]["rect"], float(FACES[kind].get("zmax", 99.0)), float(FACES[kind].get("zmin", -99.0)))
	var mesh: ArrayMesh = _meshes[key]
	if mesh == null:
		push_warning("Monstro %s: nenhum triângulo na região da cara" % kind)
		return null
	var patch := MeshInstance3D.new()
	patch.name = "face_patch"
	patch.mesh = mesh
	patch.skin = body.skin
	patch.transform = body.transform
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.get_parent().add_child(patch)
	patch.skeleton = body.skeleton
	patch.material_override = material(kind)
	return patch


static func material(kind: String) -> ShaderMaterial:
	var spec: Dictionary = FACES[kind]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("iris_tex", load(IRIS % spec["iris"]))
	for name: String in ["eye_at", "eye_size", "tilt", "lid", "slit", "brows", "glow", "eye_light", "iris_tint",
			"mouth_at", "mouth_w", "mouth_curve", "mouth_depth", "mouth_th", "fangs", "fang_h", "sclera", "iris_size", "shine"]:
		if spec.has(name):
			var value: Variant = spec[name]
			m.set_shader_parameter(name, float(value) if name == "fangs" else value)
	m.set_shader_parameter("mouth_on", 1.0 if spec.get("mouth_on", true) else 0.0)
	return m


static func _patch(source: ArrayMesh, rect: Rect2, zmax: float, zmin := -99.0) -> ArrayMesh:
	if source == null:
		return null
	var arrays := source.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices = PackedInt32Array(range(points.size()))
	var map := {}
	var order := PackedInt32Array()
	var triangles := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		var a := indices[t]
		var b := indices[t + 1]
		var c := indices[t + 2]
		var middle := (points[a] + points[b] + points[c]) / 3.0
		var normal := (normals[a] + normals[b] + normals[c]).normalized()
		if not rect.has_point(Vector2(middle.x, middle.y)) or normal.z < 0.12 or middle.z > zmax or middle.z < zmin:
			continue
		for v in [a, b, c]:
			if not map.has(v):
				map[v] = order.size()
				order.append(v)
			triangles.append(map[v])
	if triangles.is_empty():
		return null
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var place := PackedVector3Array()
	var normal_out := PackedVector3Array()
	var uv2 := PackedVector2Array()
	for v in order:
		place.append(points[v] + normals[v] * OFFSET)
		normal_out.append(normals[v])
		uv2.append(Vector2(points[v].x, points[v].y))
	out[Mesh.ARRAY_VERTEX] = place
	out[Mesh.ARRAY_NORMAL] = normal_out
	out[Mesh.ARRAY_TEX_UV2] = uv2
	out[Mesh.ARRAY_INDEX] = triangles
	var bones: Variant = arrays[Mesh.ARRAY_BONES]
	if bones != null:
		var per := int(bones.size() / points.size())
		out[Mesh.ARRAY_BONES] = _pick_stride(bones, order, per)
		out[Mesh.ARRAY_WEIGHTS] = _pick_stride(arrays[Mesh.ARRAY_WEIGHTS], order, per)
	var mesh := ArrayMesh.new()
	var flags := source.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, flags)
	return mesh


static func _pick_stride(values: Variant, order: PackedInt32Array, stride: int) -> Variant:
	var out: Variant = values.duplicate()
	out.resize(order.size() * stride)
	for i in order.size():
		for k in stride:
			out[i * stride + k] = values[order[i] * stride + k]
	return out
