extends RefCounted
## Franja alta: o cabelo esculpido pousa sobre a sobrancelha e, na câmera do jogo (olhando de
## cima), cobre os olhos desenhados. Aqui a borda da franja sobe e recua alguns centímetros
## (só vértices da frente, no espaço de repouso), e o rosto aparece.

const LIFT := 0.018
const BACK := 0.012
static var _cache := {}


static func apply(mi: MeshInstance3D) -> void:
	var source := mi.mesh as ArrayMesh
	if source == null:
		return
	if not _cache.has(source):
		# o cabelo médio já tem franja desenhada: sobe só um pouco, sem recortar a borda
		_cache[source] = _lift(source, 0.4 if str(mi.name).contains("medio") else 1.0)
	mi.mesh = _cache[source]


static func _lift(source: ArrayMesh, strength: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		out.add_blend_shape(source.get_blend_shape_name(i))
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			var p := points[i]
			if p.z < 0.03 or absf(p.x) > 0.115 or p.y < 1.60 or p.y > 1.86:
				continue
			var f := 1.0 - smoothstep(1.72, 1.84, p.y)
			f *= smoothstep(0.03, 0.07, p.z) * (1.0 - smoothstep(0.06, 0.115, absf(p.x))) * strength
			points[i] = p + Vector3(0.0, LIFT * f, -BACK * f)
		arrays[Mesh.ARRAY_VERTEX] = points
		var flags := source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays,
				source.surface_get_blend_shape_arrays(s), {}, flags)
		out.surface_set_material(s, source.surface_get_material(s))
		out.surface_set_name(s, source.surface_get_name(s))
	return out


## Penteados derivados dos dois cabelos esculpidos (mesma malha, vértices deslocados):
## id -> [peça de origem, função]. Registrados no criador em hero_appearance.gd.
const STYLES := {
	"atras": "hair__undercut_topete",
	"espetado": "hair__undercut_topete",
	"chanel": "hair__medio_ombro",
}


static func styled(source: ArrayMesh, style: String) -> ArrayMesh:
	var key := "%d:%s" % [source.get_rid().get_id(), style]
	if _cache.has(key):
		return _cache[key]
	var out := ArrayMesh.new()
	out.blend_shape_mode = source.blend_shape_mode
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i] = _style_point(style, points[i])
		arrays[Mesh.ARRAY_VERTEX] = points
		var flags := source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays, [], {}, flags)
		out.surface_set_material(s, source.surface_get_material(s))
		out.surface_set_name(s, source.surface_get_name(s))
	_cache[key] = out
	return out


static func _style_point(style: String, p: Vector3) -> Vector3:
	match style:
		"atras":
			# franja varrida para trás e para cima: testa toda à mostra
			var f := smoothstep(0.0, 0.09, p.z) * (1.0 - smoothstep(1.78, 1.90, p.y)) * smoothstep(1.60, 1.70, p.y)
			return p + Vector3(0.0, 0.018 * f, -0.07 * f)
		"espetado":
			# mechas em pontas: cada fatia angular da copa estica para fora e para cima
			var rel := Vector3(p.x, 0.0, p.z + 0.03)
			var crown := smoothstep(1.70, 1.80, p.y)
			if crown <= 0.0:
				return p
			var ang := atan2(p.x, rel.z)
			var tip := pow(maxf(0.0, sin(ang * 7.0 + p.y * 16.0)), 3.0) * crown
			var out := rel.normalized() if rel.length() > 0.001 else Vector3.ZERO
			return p + out * 0.045 * tip + Vector3(0.0, 0.045 * tip, 0.0)
		"chanel":
			# medio ombro cortado na altura do queixo, mais cheio nas laterais
			var q := p
			if q.y < 1.63:
				q.y = 1.63 + (q.y - 1.63) * 0.03
				q.x *= 0.98
			return q
	return p
