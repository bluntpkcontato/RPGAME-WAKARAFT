extends RefCounted
## Formas do corpo e do rosto acrescentadas à malha do herói sem mexer no esqueleto:
## corpo feminino, orelhas e narizes. Cada forma é um deslocamento medido na pose de
## descanso, então a MESMA conta serve para a pele, a roupa e a armadura que vão por cima.
##
## As do corpo são assadas por tools/bake_body_sculpt.gd (lá a musculatura também é
## alisada); as das roupas são calculadas na hora em que uma personagem feminina as veste.
## Mudou um número aqui? Rode de novo:
##   godot --headless --path . --script res://tools/bake_body_sculpt.gd

const BAKED := "res://assets/characters/hero/body_sculpt.res"
const BAND := "res://assets/characters/hero/top_faixa.res"
## Roupas pesadas já calculadas, uma por arquivo; o nome é a impressão digital da malha, então
## peça alterada não acha o arquivo e volta a ser calculada na hora.
const GARMENTS := "res://assets/characters/hero/sculpt/%s.res"
const FEM := ["fem_frame", "fem_bust", "fem_hips"]
const NOSES := ["nose_narigao", "nose_aquilino", "nose_arrebitado", "nose_batata", "nose_pontudo", "nose_big", "nose_small"]
const EARS := ["ear_elfa", "ear_elfa_longa", "ear_caida", "ear_grande", "ear_pequena"]

## altura -> [escala na largura, escala na profundidade, centro em z]
const TORSO := [
	[0.60, 1.00, 1.00, -0.040], [0.72, 1.03, 1.00, -0.030], [0.85, 1.06, 1.02, -0.025],
	[0.93, 1.05, 1.02, -0.020], [1.02, 0.95, 0.95, -0.005], [1.10, 0.85, 0.88, 0.005],
	[1.20, 0.86, 0.90, -0.020], [1.30, 0.88, 0.90, -0.045], [1.40, 0.88, 0.88, -0.065],
	[1.47, 0.85, 0.86, -0.065], [1.56, 0.88, 0.90, -0.060],
]
const SHOULDER := Vector3(0.170, 1.346, -0.005)
const ELBOW := Vector3(0.270, 1.083, -0.027)
const HAND := Vector3(0.372, 0.776, -0.029)
const HIP := Vector3(0.092, 0.90, 0.0)
const KNEE := Vector3(0.159, 0.49, -0.09)
const ANKLE := Vector3(0.206, 0.10, -0.146)
const ARM_IN := 0.020       # quanto o ombro recolhe (some até o pulso, onde encaixa a arma)

static var _cache := {}
static var _baked: Resource


# --- Deslocamentos ------------------------------------------------------------------

static func offset(shape: String, p: Vector3, arm: float, head: float) -> Vector3:
	var side := -1.0 if p.x < 0.0 else 1.0
	var q := Vector3(absf(p.x), p.y, p.z)       # tudo é calculado do lado esquerdo e espelhado
	var d := Vector3.ZERO
	if shape.begins_with("fem_"):
		d = _fem(shape, q, arm, head)
	elif head > 0.0:
		d = (_nose(shape, q) if shape.begins_with("nose_") else _ear(shape, q)) * head
	return Vector3(d.x * side, d.y, d.z)


static func _fem(shape: String, p: Vector3, arm: float, head: float) -> Vector3:
	var trunk := maxf(0.0, 1.0 - arm - head)
	match shape:
		"fem_frame":
			var d := (_torso(p) + _leg(p) + _bust(p) * 0.040 + _seat(p) * 0.014) * trunk
			if arm > 0.0:
				d += _arm(p) * arm
			if head > 0.0:
				d += _delicate_face(p) * head
			return d
		"fem_bust":
			return _bust(p) * 0.034 * trunk
		"fem_hips":
			var wide := smoothstep(0.62, 0.86, p.y) * (1.0 - smoothstep(0.93, 1.06, p.y))
			return (Vector3(p.x * 0.10 * wide, 0.0, 0.0) + _seat(p) * 0.030) * trunk
	return Vector3.ZERO


static func _torso(p: Vector3) -> Vector3:
	if p.y <= TORSO[0][0]:
		return Vector3.ZERO
	var row: Array = TORSO[-1]
	var next: Array = row
	var t := 0.0
	for i in TORSO.size() - 1:
		if p.y < TORSO[i + 1][0]:
			row = TORSO[i]
			next = TORSO[i + 1]
			t = smoothstep(row[0], next[0], p.y)
			break
	return Vector3(p.x * (lerpf(row[1], next[1], t) - 1.0), 0.0,
			(p.z - lerpf(row[3], next[3], t)) * (lerpf(row[2], next[2], t) - 1.0))


static func _on_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	return clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)


static func _arm(p: Vector3) -> Vector3:
	var t := _on_segment(p, SHOULDER, ELBOW)
	var at := SHOULDER.lerp(ELBOW, t)
	var along := t * 0.46
	var u := _on_segment(p, ELBOW, HAND)
	var low := ELBOW.lerp(HAND, u)
	if p.distance_squared_to(low) < p.distance_squared_to(at):
		at = low
		along = 0.46 + u * 0.54
	var slim := 0.22 * (1.0 - smoothstep(0.72, 1.0, along))
	return (at - p) * slim + Vector3(-ARM_IN * (1.0 - smoothstep(0.35, 0.95, along)), 0.0, 0.0)


static func _leg(p: Vector3) -> Vector3:
	if p.y > 0.80:
		return Vector3.ZERO
	var at := HIP.lerp(KNEE, inverse_lerp(HIP.y, KNEE.y, p.y)) if p.y > KNEE.y \
			else KNEE.lerp(ANKLE, clampf(inverse_lerp(KNEE.y, ANKLE.y, p.y), 0.0, 1.0))
	var slim := 0.10 * smoothstep(0.10, 0.24, p.y) * (1.0 - smoothstep(0.50, 0.80, p.y))
	return Vector3((at.x - p.x) * slim, 0.0, (at.z - p.z) * slim)


## Dois volumes suaves na frente do peito: mais cheios embaixo, rampa comprida em cima.
static func _bust(p: Vector3) -> Vector3:
	var y := (p.y - 1.262) / (0.105 if p.y > 1.262 else 0.066)
	var x := (p.x - 0.083) / (0.074 if p.x < 0.083 else 0.080)
	var r := x * x + y * y
	if r >= 1.0:
		return Vector3.ZERO
	var f := pow(1.0 - r, 1.25) * smoothstep(-0.03, 0.05, p.z)
	return Vector3(0.10, -0.12, 1.0) * f


static func _seat(p: Vector3) -> Vector3:
	var y := (p.y - 0.895) / (0.120 if p.y > 0.895 else 0.105)
	var x := (p.x - 0.080) / (0.082 if p.x < 0.080 else 0.095)
	var r := x * x + y * y
	if r >= 1.0:
		return Vector3.ZERO
	var f := pow(1.0 - r, 1.2) * smoothstep(0.02, -0.07, p.z)
	return Vector3(0.12, 0.10, -1.0) * f


## Mandíbula mais fina, queixo menor, nariz e orelha um pouco menores.
static func _delicate_face(p: Vector3) -> Vector3:
	var jaw := smoothstep(1.46, 1.53, p.y) * (1.0 - smoothstep(1.535, 1.625, p.y))
	var d := Vector3(-p.x * 0.09 * jaw, 0.0, 0.0)
	# bochecha cheia no lugar da cova, longe do nariz e da boca
	var hollow := (p - Vector3(0.068, 1.575, 0.045)) / Vector3(0.036, 0.036, 0.055)
	d += Vector3(0.6, 0.0, 0.8) * 0.009 * exp(-hollow.length_squared() * 1.6) * smoothstep(0.022, 0.045, p.x)
	var chin := (1.0 - smoothstep(1.505, 1.545, p.y)) * smoothstep(0.02, 0.09, p.z)
	d += Vector3(-p.x * 0.08, 0.009, -0.005) * chin
	return d + _nose("nose_small", p) * 0.55 + _ear("ear_pequena", p) * 0.5


# --- Nariz ----------------------------------------------------------------------------

## Peso do nariz inteiro: 1 na ponta e nas asas, some na bochecha, no lábio e entre os olhos.
static func _nose_mask(p: Vector3) -> float:
	var half := lerpf(0.034, 0.018, smoothstep(1.585, 1.645, p.y))
	return (1.0 - smoothstep(half * 0.45, half, p.x)) * smoothstep(1.557, 1.570, p.y) \
			* (1.0 - smoothstep(1.600, 1.660, p.y)) * smoothstep(0.080, 0.098, p.z)


static func _nose(shape: String, p: Vector3) -> Vector3:
	var m := _nose_mask(p)
	if m <= 0.0:
		return Vector3.ZERO
	var tip := 1.0 - smoothstep(0.0, 0.034, Vector2(p.x, p.y - 1.584).length())
	var bridge := exp(-pow((p.y - 1.618) / 0.015, 2.0)) * (1.0 - smoothstep(0.004, 0.020, p.x))
	match shape:
		"nose_narigao":
			return Vector3(p.x * 0.60, -0.006 * tip, 0.016 + 0.018 * tip) * m
		"nose_aquilino":
			return Vector3(p.x * 0.08, -0.010 * tip, 0.004 + 0.006 * tip) * m + Vector3(0, 0, 0.013) * bridge
		"nose_arrebitado":
			return Vector3(-p.x * 0.12, 0.012 * tip, -0.004) * m - Vector3(0, 0, 0.005) * bridge * m
		"nose_batata":
			return Vector3(p.x * 0.75, 0.0, 0.010 * tip - 0.002) * m
		"nose_pontudo":
			return Vector3(-p.x * 0.25 * tip, -0.005 * tip, 0.008 + 0.034 * tip * tip) * m
		"nose_big":
			return Vector3(p.x * 0.35, -0.002 * tip, 0.014) * m
		"nose_small":
			return Vector3(-p.x * 0.22, 0.002 * tip, -0.010) * m
	return Vector3.ZERO


# --- Orelhas ---------------------------------------------------------------------------

const EAR_TIP := Vector3(0.137, 1.683, -0.070)
const EAR_ROOT := Vector3(0.112, 1.640, -0.045)


## 0 na cabeça, 1 na aba da orelha.
static func _ear_mask(p: Vector3) -> float:
	if p.x < 0.10 or p.z > 0.0 or p.z < -0.115 or p.y < 1.575 or p.y > 1.70:
		return 0.0
	var skull := lerpf(0.100, 0.114, smoothstep(1.59, 1.65, p.y))
	return smoothstep(skull, skull + 0.013, p.x) * (1.0 - smoothstep(-0.022, -0.004, p.z))


static func _ear(shape: String, p: Vector3) -> Vector3:
	var m := _ear_mask(p)
	if m <= 0.0:
		return Vector3.ZERO
	var point := pow(maxf(0.0, 1.0 - p.distance_to(EAR_TIP) / 0.066), 1.5)
	var upper := smoothstep(1.615, 1.685, p.y)
	match shape:
		"ear_elfa":
			return (Vector3(0.022, 0.042, -0.030) * point + Vector3(0.004, 0.006, -0.004) * upper) * m
		"ear_elfa_longa":
			return (Vector3(0.085, 0.050, -0.060) * point + Vector3(0.012, 0.004, -0.010) * upper) * m
		"ear_caida":
			return (Vector3(0.095, -0.030, -0.035) * point + Vector3(0.012, -0.006, -0.006) * upper) * m
		"ear_grande":
			return ((p - EAR_ROOT) * Vector3(0.75, 0.38, 0.38) + Vector3(0.006, 0.0, 0.0)) * m
		"ear_pequena":
			return (EAR_ROOT - p) * Vector3(0.35, 0.26, 0.26) * m
	return Vector3.ZERO


# --- Malhas ------------------------------------------------------------------------------

static func _has_shapes(mesh: ArrayMesh) -> bool:
	for i in mesh.get_blend_shape_count():
		if mesh.get_blend_shape_name(i) == &"fem_frame":
			return true
	return false


## O corpo com todas as formas (assadas). A malha já alterada fica guardada: é a mesma
## para todos os heróis.
static func body(source: ArrayMesh) -> ArrayMesh:
	if source == null or _cache.has(source):
		return _cache.get(source)
	if _baked == null and ResourceLoader.exists(BAKED):
		_baked = load(BAKED)
	if _baked == null or _has_shapes(source):
		return source
	var count := (source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	if int(_baked.get_meta("vertices")) != count:
		push_warning("body_sculpt.res não é deste corpo: rode tools/bake_body_sculpt.gd")
		return source
	_cache[source] = with_shapes(source, [_baked.get_meta("shapes")])
	return _cache[source]


## Roupa, armadura ou calçado com as três formas do corpo feminino.
static func garment(source: ArrayMesh, skin: Skin, skeleton: Skeleton3D) -> ArrayMesh:
	if source == null or skin == null or _has_shapes(source):
		return source
	if not _cache.has(source):
		var path := GARMENTS % fingerprint(source)
		if ResourceLoader.exists(path):
			_cache[source] = with_shapes(source, load(path).get_meta("surfaces"), true)
		else:
			_cache[source] = with_shapes(source, garment_deltas(source, skin, skeleton))
	return _cache[source]


static func garment_deltas(source: ArrayMesh, skin: Skin, skeleton: Skeleton3D) -> Array:
	var out := []
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var w := limb_weights(arrays, skin, skeleton)
		out.append(deltas(arrays, FEM, w[0], w[1], arrays[Mesh.ARRAY_VERTEX]))
	return out


static func fingerprint(source: ArrayMesh) -> String:
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_MD5)
	for s in source.get_surface_count():
		sum.update((source.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).to_byte_array())
	return sum.finish().hex_encode()


## Diferenças -> posições e normais finais, como a malha guarda.
static func finish(source: ArrayMesh, per_surface: Array) -> Array:
	var out := []
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var done := {}
		for shape: String in per_surface[s]:
			var place: PackedVector3Array = per_surface[s][shape][0].duplicate()
			var turn: PackedVector3Array = per_surface[s][shape][1].duplicate()
			if source.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
				for i in points.size():
					place[i] += points[i]
					turn[i] = (normals[i] + turn[i]).normalized()
			done[shape] = [place, turn]
		out.append(done)
	return out


## Quanto cada vértice segue o braço e a cabeça (o resto é tronco e pernas).
static func limb_weights(arrays: Array, skin: Skin, skeleton: Skeleton3D) -> Array:
	var kinds := PackedByteArray()
	for i in skin.get_bind_count():
		var bone := str(skin.get_bind_name(i))
		if bone.is_empty() and skin.get_bind_bone(i) >= 0:
			bone = skeleton.get_bone_name(skin.get_bind_bone(i))
		var kind := 0
		if bone == "head":
			kind = 2
		elif bone.get_extension() in ["l", "r"] and not bone.get_slice(".", 0) in ["shoulder", "upperleg", "lowerleg", "foot", "toes"]:
			kind = 1
		kinds.append(kind)
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var arm := PackedFloat32Array()
	var head := PackedFloat32Array()
	arm.resize(count)
	head.resize(count)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := int(weights.size() / count)
	for i in weights.size():
		if weights[i] <= 0.0:
			continue
		var kind := kinds[bones[i]]
		if kind == 1:
			arm[i / per] += weights[i]
		elif kind == 2:
			head[i / per] += weights[i]
	return [arm, head]


## nome -> [posições deslocadas menos as originais, diferença das normais]. `start` são os
## pontos de partida (os originais, ou a pele já alisada no corpo assado).
static func deltas(arrays: Array, names: Array, arm: PackedFloat32Array, head: PackedFloat32Array, start: PackedVector3Array) -> Dictionary:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var weld := _weld(points)
	var before := _normals(points, indices, weld)
	var out := {}
	for shape: String in names:
		var from := start if shape == "fem_frame" else points
		var moved := PackedVector3Array()
		moved.resize(points.size())
		for i in points.size():
			moved[i] = from[i] + offset(shape, points[i], arm[i], head[i])
		var after := _normals(moved, indices, weld)
		for i in points.size():
			moved[i] -= points[i]
			after[i] -= before[i]
		out[shape] = [moved, after]
	return out


## Vértices repetidos no mesmo ponto (quinas de UV e de cor) contam como um só.
static func _weld(points: PackedVector3Array) -> PackedInt32Array:
	var first := {}
	var out := PackedInt32Array()
	out.resize(points.size())
	for i in points.size():
		var key := Vector3i(points[i] * 20000.0)
		if not first.has(key):
			first[key] = i
		out[i] = first[key]
	return out


static func _normals(points: PackedVector3Array, indices: PackedInt32Array, weld: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(points.size())
	for t in range(0, indices.size(), 3):
		var a := indices[t]
		var b := indices[t + 1]
		var c := indices[t + 2]
		var n := (points[c] - points[a]).cross(points[b] - points[a])
		out[weld[a]] += n
		out[weld[b]] += n
		out[weld[c]] += n
	for i in points.size():
		if weld[i] == i:
			out[i] = out[i].normalized()
	for i in points.size():
		out[i] = out[weld[i]]
	return out


## Cópia da malha com as formas novas no fim da lista; as que já existiam continuam.
static func with_shapes(source: ArrayMesh, per_surface: Array, finished := false) -> ArrayMesh:
	if not finished:
		per_surface = finish(source, per_surface)
	var out := ArrayMesh.new()
	out.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		out.add_blend_shape(source.get_blend_shape_name(i))
	var names: Array = per_surface[0].keys()
	for shape: String in names:
		out.add_blend_shape(shape)
	for s in source.get_surface_count():
		var arrays := source.surface_get_arrays(s)
		var shapes: Array = source.surface_get_blend_shape_arrays(s)
		for shape: String in names:
			var copy := []
			copy.resize(Mesh.ARRAY_MAX)
			copy[Mesh.ARRAY_VERTEX] = per_surface[s][shape][0]
			copy[Mesh.ARRAY_NORMAL] = per_surface[s][shape][1]
			if arrays[Mesh.ARRAY_TANGENT] != null:
				copy[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
			shapes.append(copy)
		var flags := source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(source.surface_get_primitive_type(s), arrays, shapes, {}, flags)
		out.surface_set_material(s, source.surface_get_material(s))
		out.surface_set_name(s, source.surface_get_name(s))
	return out


## Faixa de peito: a peça que a personagem feminina usa quando está sem parte de cima.
static func add_band(model: Node3D) -> void:
	var skin_body := model.find_child("Body", true, false) as MeshInstance3D
	if skin_body == null or not ResourceLoader.exists(BAND):
		return
	var band := MeshInstance3D.new()
	band.name = "top__faixa"
	band.mesh = load(BAND)
	band.skin = skin_body.skin
	band.transform = skin_body.transform
	skin_body.get_parent().add_child(band)
	band.skeleton = skin_body.skeleton
