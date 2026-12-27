extends RefCounted
## Deixa a armadura mais rígida ao animar: os pesos das peças vêm da pele logo abaixo
## (macios, espalhados por vários ossos), o que faz a placa esticar como massinha no
## cotovelo, no ombro e no joelho. Aqui cada vértice passa a seguir quase só o osso
## dominante (peso^POWER, renormalizado), então a placa gira inteira e a dobra fica na junta.

const POWER := 2.5
static var _cache := {}


static func apply(mi: MeshInstance3D, outfit_id: String = "") -> void:
	var source := mi.mesh as ArrayMesh
	if source == null or "_pele" in String(mi.name).to_lower():
		return
	# Preserve movement in leather, fabric, and at the articulation of rigid plates.
	var strength := 1.3 if "__couro" in outfit_id or "__pelagem" in outfit_id else (3.5 if outfit_id.begins_with("helm__") else POWER)
	var key := [source, strength]
	if not _cache.has(key):
		_cache[key] = _harden(source, strength)
	mi.mesh = _cache[key]


static func _harden(source: ArrayMesh, strength: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		out.add_blend_shape(source.get_blend_shape_name(i))
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var bones: Variant = arrays[Mesh.ARRAY_BONES]
		var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
		if bones != null and weights != null:
			var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var per := int(weights.size() / count)
			var w: PackedFloat32Array = weights
			for v in count:
				# At the joint two bones contribute significantly. Keep that transition
				# gradual instead of pulling adjacent vertices to opposite bones.
				var dominant := 0.0
				for k in per:
					dominant = maxf(dominant, w[v * per + k])
				var power := lerpf(1.0, strength, smoothstep(0.48, 0.88, dominant))
				var total := 0.0
				for k in per:
					var x := pow(w[v * per + k], power)
					w[v * per + k] = x
					total += x
				if total > 0.0:
					for k in per:
						w[v * per + k] /= total
			arrays[Mesh.ARRAY_WEIGHTS] = w
		var shapes := source.surface_get_blend_shape_arrays(s)
		var flags := source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays, shapes, {}, flags)
		out.surface_set_material(s, source.surface_get_material(s))
		out.surface_set_name(s, source.surface_get_name(s))
	return out
