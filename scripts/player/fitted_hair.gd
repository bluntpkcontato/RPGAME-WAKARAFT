extends RefCounted
## Original hairstyles fitted offline to the same skinned cranium as the hero.
## Mesh and Skin resources are shared by every player and creator preview.
const PATH := "res://assets/characters/hero/fitted_hair.glb"
const PARTS := ["undercut_topete", "medio_ombro", "atras", "espetado", "chanel", "coque",
	"raspado", "curto", "lateral", "cortina", "heroi", "moicano", "longo", "ondulado", "rabo",
	"samurai", "marias", "tranca", "black", "cachos", "dreads", "nago"]
static var _resources: Dictionary = {}
static var _trimmed: Dictionary = {}


static func install(model: Node3D) -> bool:
	if _resources.is_empty():
		var packed := load(PATH) as PackedScene
		if packed == null:
			return false
		var source := packed.instantiate()
		for node: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
			var key := str(node.name).trim_suffix("_fitted")
			if key.begins_with("hair__") and node.mesh != null and node.skin != null:
				_resources[key] = [node.mesh, node.skin]
		source.free()
	# Keep the original hair as a fallback if the asset is incomplete.
	for part: String in PARTS:
		if not _resources.has("hair__" + part):
			_resources.clear()
			return false
	var original := model.find_children("hair__*", "MeshInstance3D", true, false)
	if original.is_empty():
		return false
	var template := original[0] as MeshInstance3D
	var parent := template.get_parent()
	var skeleton_path := template.skeleton
	var offset := template.transform
	for old: Node in original:
		old.get_parent().remove_child(old)
		old.free()
	for part: String in PARTS:
		var key := "hair__" + part
		var mi := MeshInstance3D.new()
		mi.name = key
		mi.mesh = _resources[key][0]
		mi.skin = _resources[key][1]
		mi.transform = offset
		parent.add_child(mi)
		mi.skeleton = skeleton_path
	return true


## Cabelo debaixo de chapéu: a mesma malha sem as mechas que passariam da aba (altura `line`, em
## metros na pose de repouso). A touca fina fica: é ela que cobre a pele logo abaixo do chapéu. Cada combinação é feita uma vez e dividida entre todos os heróis.
static func under_hat(source: ArrayMesh, line: float, drop := 0.6) -> ArrayMesh:
	var key := [source, line, drop]
	if _trimmed.has(key):
		return _trimmed[key]
	var out := _blank(source)
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var old: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var strand: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var kept := PackedInt32Array()
		# longe da cabeça a aba desce (`drop`): o limite desce junto
		var below := PackedByteArray()
		for p in points:
			below.append(int(p.y <= line - drop * maxf(0.0, Vector2(p.x, p.z + 0.0375).length() - 0.15)))
		for t in range(0, old.size(), 3):
			if is_skullcap(strand, old[t]) or below[old[t]] + below[old[t + 1]] + below[old[t + 2]] == 3:
				kept.append_array([old[t], old[t + 1], old[t + 2]])
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		_add(out, source, s, arrays)
	_trimmed[key] = out
	return out


static func _blank(source: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		out.add_blend_shape(source.get_blend_shape_name(i))
	return out


static func _add(out: ArrayMesh, source: ArrayMesh, s: int, arrays: Array, shapes: Array = []) -> void:
	var flags := source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	out.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays,
			shapes if not shapes.is_empty() else source.surface_get_blend_shape_arrays(s), {}, flags)
	out.surface_set_material(out.get_surface_count() - 1, source.surface_get_material(s))
	out.surface_set_name(out.get_surface_count() - 1, source.surface_get_name(s))


const AROUND := 48        # fatias em volta do pescoço
const RING := 0.02        # altura de cada anel, em metros
const RINGS := 36         # de TOP para baixo
const TOP := 1.70
const NECK := Vector2(0.0, -0.05)
const NAPE := 1.50        # cabelo que acaba acima disto não chega na roupa

## Cabelo comprido cai por cima da roupa: mede até onde a peça vestida chega em volta do pescoço
## e nas costas e afasta as mechas só onde elas entrariam nela. `id` identifica a roupa no cache.
static func over_clothes(source: ArrayMesh, clothes: Array, id: String) -> ArrayMesh:
	var key := [source, id]
	if _trimmed.has(key):
		return _trimmed[key]
	var cloth := PackedFloat32Array()
	cloth.resize(AROUND * RINGS)
	for mi: MeshInstance3D in clothes.filter(func(m: MeshInstance3D) -> bool: return m.mesh != null):
		for s in mi.mesh.get_surface_count():
			for p: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var c := _cell(p)
				if c >= 0:
					cloth[c] = maxf(cloth[c], Vector2(p.x, p.z).distance_to(NECK))
	var hair := PackedFloat32Array()
	hair.resize(AROUND * RINGS)
	hair.fill(INF)
	var lowest := INF
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var strand: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in points.size():
			var c := _cell(points[i])
			if not is_skullcap(strand, i):
				lowest = minf(lowest, points[i].y)
			if c >= 0 and not is_skullcap(strand, i):
				hair[c] = minf(hair[c], Vector2(points[i].x, points[i].z).distance_to(NECK))
	var push := PackedFloat32Array()
	push.resize(AROUND * RINGS)
	var most := 0.0
	for a in AROUND:
		var back := 0.5 - 0.5 * cos(TAU * (a + 0.5) / AROUND)       # 0 na frente, 1 nas costas
		var limit := lerpf(0.0, 0.10, smoothstep(0.45, 0.90, back))
		for r in RINGS:
			var c := r * AROUND + a
			var reach := cloth[c]
			# o ombro não é obstáculo: a mecha do lado descansa em cima dele
			if hair[c] == INF or reach == 0.0 or reach > lerpf(0.20, 0.34, smoothstep(0.5, 0.95, back)):
				continue
			push[c] = clampf(reach + 0.006 - hair[c], 0.0, limit)
			most = maxf(most, push[c])
	if most < 0.004 or lowest > NAPE:
		_trimmed[key] = source
		return source
	push = _drape(push)
	_trimmed[key] = _moved(source, func(p: Vector3) -> Vector3:
		if p.y >= TOP:
			return Vector3.ZERO
		var away := (Vector2(p.x, p.z) - NECK).normalized() * _sample(push, p)
		return Vector3(away.x, 0.0, away.y))
	return _trimmed[key]


const HEAD_Z := -0.0375

## Diadema aperta o cabelo como uma faixa. `ring`: base, topo, meia largura e meio comprimento do aro.
static func under_band(source: ArrayMesh, ring: Array) -> ArrayMesh:
	var key := [source, ring]
	if not _trimmed.has(key):
		_trimmed[key] = _moved(source, func(p: Vector3) -> Vector3:
			var rho := Vector2(p.x / ring[2], (p.z - HEAD_Z) / ring[3]).length()
			var far := maxf(ring[0] - p.y, p.y - ring[1])
			var hold := (1.0 - smoothstep(0.0, 0.035, far)) * (1.0 - smoothstep(1.35, 1.6, rho))
			if rho <= 0.93 or hold <= 0.0:
				return Vector3.ZERO
			var pull := (0.93 / rho - 1.0) * hold
			return Vector3(p.x * pull, 0.0, (p.z - HEAD_Z) * pull))
	return _trimmed[key]


## Rabo preso no alto: com chapéu ele sai rente à nuca, logo abaixo da aba. O coquinho samurai
## (`tuck`) fica inteiro dentro da copa.
static func low_tail(source: ArrayMesh, line: float, tuck: bool) -> ArrayMesh:
	var key := [source, "rabo", line, tuck]
	if not _trimmed.has(key):
		_trimmed[key] = _moved(source, func(p: Vector3) -> Vector3:
			if p.z > -0.195 or p.y > line + 0.02:
				return Vector3.ZERO
			if tuck:
				return Vector3(0.0, 0.0, -0.12 - p.z) if absf(p.x) < 0.05 and p.y > (1.59 if p.z < -0.23 else 1.66) else Vector3.ZERO
			return Vector3(0.0, 0.0, 0.055 * smoothstep(line - 0.22, line - 0.03, p.y)))
	return _trimmed[key]


## Cópia da malha com as mechas deslocadas por `shift(ponto)`; a touca fica onde está.
static func _moved(source: ArrayMesh, shift: Callable) -> ArrayMesh:
	var out := _blank(source)
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var shapes := source.surface_get_blend_shape_arrays(s)
		# no modo normalizado cada forma do corpo guarda a posição final, não a diferença
		var shaped: Array[PackedVector3Array] = []
		if source.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
			for shape: Array in shapes:
				shaped.append(shape[Mesh.ARRAY_VERTEX])
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var strand: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in points.size():
			if is_skullcap(strand, i):
				continue
			var step: Vector3 = shift.call(points[i])
			if step == Vector3.ZERO:
				continue
			points[i] += step
			for k in shaped.size():
				shaped[k][i] += step
		arrays[Mesh.ARRAY_VERTEX] = points
		for k in shaped.size():
			shapes[k][Mesh.ARRAY_VERTEX] = shaped[k]
		_add(out, source, s, arrays, shapes)
	return out


static func _cell(p: Vector3) -> int:
	var r := floori((TOP - p.y) / RING)
	if r < 0 or r >= RINGS:
		return -1
	return r * AROUND + posmod(floori(atan2(p.x, p.z - NECK.y) / TAU * AROUND), AROUND)


## Uma mecha afastada em cima continua afastada embaixo, e as vizinhas acompanham.
static func _drape(push: PackedFloat32Array) -> PackedFloat32Array:
	for r in range(1, RINGS):
		for a in AROUND:
			var c := r * AROUND + a
			push[c] = maxf(push[c], push[c - AROUND] - 0.004)
	# e começa a abrir antes de encostar, sem quina no ombro
	for r in range(RINGS - 2, -1, -1):
		for a in AROUND:
			var c := r * AROUND + a
			push[c] = maxf(push[c], push[c + AROUND] - 0.010)
	for turn in AROUND / 4:
		for r in RINGS:
			for a in AROUND:
				var c := r * AROUND + a
				push[c] = maxf(push[c], maxf(push[r * AROUND + posmod(a + 1, AROUND)], push[r * AROUND + posmod(a - 1, AROUND)]) - 0.012)
	var wide := push.duplicate()
	for r in RINGS:
		for a in AROUND:
			for dr in [-1, 0, 1]:
				for da in [-1, 0, 1]:
					wide[r * AROUND + a] = maxf(wide[r * AROUND + a], push[clampi(r + dr, 0, RINGS - 1) * AROUND + posmod(a + da, AROUND)])
	for turn in 2:
		var soft := wide.duplicate()
		for r in RINGS:
			for a in AROUND:
				var total := 0.0
				for dr in [-1, 0, 1]:
					for da in [-1, 0, 1]:
						total += wide[clampi(r + dr, 0, RINGS - 1) * AROUND + posmod(a + da, AROUND)]
				soft[r * AROUND + a] = total / 9.0
		wide = soft
	return wide


static func _sample(push: PackedFloat32Array, p: Vector3) -> float:
	var r := clampf((TOP - p.y) / RING - 0.5, 0.0, RINGS - 1.001)
	var a := fposmod(atan2(p.x, p.z - NECK.y) / TAU * AROUND - 0.5, AROUND)
	var r0 := int(r)
	var a0 := int(a) % AROUND
	var a1 := (a0 + 1) % AROUND
	var v := lerpf(lerpf(push[r0 * AROUND + a0], push[r0 * AROUND + a1], a - int(a)),
			lerpf(push[(r0 + 1) * AROUND + a0], push[(r0 + 1) * AROUND + a1], a - int(a)), r - r0)
	return v * (1.0 - smoothstep(TOP - 0.06, TOP, p.y))


## Touca rente ao crânio (número de mecha 0 ou BUZZ em tools/blender/build_fitted_hair.py).
static func is_skullcap(strand: PackedColorArray, vertex: int) -> bool:
	return not strand.is_empty() and strand[vertex].b < 0.029
