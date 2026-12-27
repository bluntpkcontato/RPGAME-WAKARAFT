extends SceneTree
## Assa as formas do corpo (scripts/player/body_sculpt.gd) e a faixa de peito.
##   godot --headless --path . --script res://tools/bake_body_sculpt.gd
const Sculpt = preload("res://scripts/player/body_sculpt.gd")
const MODEL := "res://assets/characters/hero/SK_Hero_Modular.glb"
const SMOOTH_PASSES := 40


func _initialize() -> void:
	var model := (load(MODEL) as PackedScene).instantiate()
	var body := model.find_child("Body", true, false) as MeshInstance3D
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var mesh := body.mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var limbs := Sculpt.limb_weights(arrays, body.skin, skeleton)
	limbs[0] = _soft_weights(limbs[0], points, arrays[Mesh.ARRAY_INDEX])
	var soft := _smoothed(points, arrays[Mesh.ARRAY_INDEX], limbs[0], limbs[1])
	var shapes := Sculpt.deltas(arrays, Sculpt.FEM + Sculpt.NOSES + Sculpt.EARS, limbs[0], limbs[1], soft)
	for shape: String in shapes:
		var top := 0.0
		for d: Vector3 in shapes[shape][0]:
			top = maxf(top, d.length())
		print("%s: até %.1f mm" % [shape, top * 1000.0])
	var baked := Resource.new()
	baked.set_meta("vertices", points.size())
	baked.set_meta("shapes", shapes)
	print("corpo: ", error_string(ResourceSaver.save(baked, Sculpt.BAKED, ResourceSaver.FLAG_COMPRESS)))
	var band := _band(_dressed(mesh, shapes))
	print("faixa: ", error_string(ResourceSaver.save(band, Sculpt.BAND, ResourceSaver.FLAG_COMPRESS)))
	_bake_garments(model, skeleton)
	model.free()
	quit(0)


## O corpo já feminino (é nele que a faixa é cortada), com as formas partindo dele.
func _dressed(mesh: ArrayMesh, shapes: Dictionary) -> ArrayMesh:
	var full := Sculpt.with_shapes(mesh, [shapes])
	var arrays := full.surface_get_arrays(0)
	var all: Array = full.surface_get_blend_shape_arrays(0)
	var frame: Array = shapes["fem_frame"]
	var normalized := full.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	# o pano estica por cima do relevo: a faixa parte de uma pele bem mais lisa
	var skin_points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	for i in skin_points.size():
		skin_points[i] += frame[0][i]
	var none := PackedFloat32Array()
	none.resize(skin_points.size())
	var cloth := _smoothed(skin_points, arrays[Mesh.ARRAY_INDEX], none, none)
	var weld := Sculpt._weld(skin_points)
	var bent := Sculpt._normals(cloth, arrays[Mesh.ARRAY_INDEX], weld)
	var plain := Sculpt._normals(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX], weld)
	for i in cloth.size():
		var push := cloth[i] - skin_points[i]
		push -= bent[i] * minf(0.0, push.dot(bent[i]) + 0.004)   # nunca entra na pele
		cloth[i] = push
	var shift := PackedVector3Array(frame[0])
	var turn := PackedVector3Array(frame[1])
	for i in cloth.size():
		shift[i] += cloth[i]
		turn[i] = bent[i] - plain[i]
	frame = [shift, turn]
	for set_of: Array in [arrays] + (all if normalized else []):
		var points: PackedVector3Array = set_of[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = set_of[Mesh.ARRAY_NORMAL]
		for i in points.size():
			points[i] += frame[0][i]
			normals[i] = (normals[i] + frame[1][i]).normalized()
		set_of[Mesh.ARRAY_VERTEX] = points
		set_of[Mesh.ARRAY_NORMAL] = normals
	var out := ArrayMesh.new()
	out.blend_shape_mode = full.blend_shape_mode
	for i in full.get_blend_shape_count():
		out.add_blend_shape(full.get_blend_shape_name(i))
		if full.get_blend_shape_name(i) == &"fem_frame":   # já está na malha
			all[i][Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
			all[i][Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, all, {}, full.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	return out


## Peças pesadas (pano e roupa da base) ficam prontas: vestir não dá mais travadinha.
func _bake_garments(model: Node, skeleton: Skeleton3D) -> void:
	var folder := Sculpt.GARMENTS.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	for old: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(old)))
	(load("res://scripts/player/fitted_wardrobe.gd") as GDScript).call("install", model)
	var pieces: Array = model.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool:
		return str(n.name).get_slice("__", 0) in ["top", "bottom", "feet"])
	var scenes := []
	for path: String in load("res://scripts/player/created_hero_visual.gd").OUTFITS:
		var scene := (load(path) as PackedScene).instantiate()
		scenes.append(scene)
		pieces.append_array(scene.find_children("*", "MeshInstance3D", true, false))
	var count := 0
	for mi: MeshInstance3D in pieces:
		var mesh := mi.mesh as ArrayMesh
		if mesh == null or mi.skin == null or mesh.surface_get_array_len(0) < 3000:
			continue
		var ready := Resource.new()
		ready.set_meta("surfaces", Sculpt.finish(mesh, Sculpt.garment_deltas(mesh, mi.skin, skeleton)))
		ResourceSaver.save(ready, Sculpt.GARMENTS % Sculpt.fingerprint(mesh), ResourceSaver.FLAG_COMPRESS)
		count += 1
	print("roupas prontas: ", count)
	for scene: Node in scenes:
		scene.free()


## O peso do braço muda aos saltos na axila; sem suavizar, a pele cria pontas ali.
func _soft_weights(arm: PackedFloat32Array, points: PackedVector3Array, indices: PackedInt32Array) -> PackedFloat32Array:
	var weld := Sculpt._weld(points)
	var now := arm.duplicate()
	for _pass in 12:
		var sum := PackedFloat32Array()
		var count := PackedFloat32Array()
		sum.resize(now.size())
		count.resize(now.size())
		for t in range(0, indices.size(), 3):
			var mean := (now[weld[indices[t]]] + now[weld[indices[t + 1]]] + now[weld[indices[t + 2]]]) / 3.0
			for k in 3:
				sum[weld[indices[t + k]]] += mean
				count[weld[indices[t + k]]] += 1.0
		for i in now.size():
			now[i] = sum[weld[i]] / maxf(count[weld[i]], 1.0)
	return now


## Alisa a musculatura marcada do tronco, dos braços e das pernas; rosto, mãos e pés ficam.
func _smoothed(points: PackedVector3Array, indices: PackedInt32Array, arm: PackedFloat32Array, head: PackedFloat32Array) -> PackedVector3Array:
	var weld := Sculpt._weld(points)
	var near := {}
	for t in range(0, indices.size(), 3):
		for k in 3:
			var a := weld[indices[t + k]]
			var b := weld[indices[t + (k + 1) % 3]]
			if a == b:
				continue
			if not near.has(a):
				near[a] = {}
			if not near.has(b):
				near[b] = {}
			near[a][b] = true
			near[b][a] = true
	var now := points.duplicate()
	for _pass in SMOOTH_PASSES:
		var next := now.duplicate()
		for v: int in near:
			var p := points[v]
			var w := (1.0 - head[v]) * smoothstep(0.12, 0.30, p.y)
			w *= 1.0 - arm[v] * (1.0 - smoothstep(0.80, 0.92, p.y))
			if w <= 0.01:
				continue
			var mean := Vector3.ZERO
			for o: int in near[v]:
				mean += now[o]
			next[v] = now[v].lerp(mean / near[v].size(), 0.6 * w)
		now = next
	for i in now.size():
		now[i] = points[i] + (now[weld[i]] - points[i]).limit_length(0.012)
	return now


## > 0 dentro da faixa: barra reta embaixo, decote reto e duas alças.
func _inside(p: Vector3) -> float:
	var x := absf(p.x)
	var strap := 0.015 - absf(x - 0.088)
	var top := maxf(1.330 - p.y, strap)
	return minf(minf(p.y - 1.150, top), lerpf(0.152, 0.112, smoothstep(1.24, 1.36, p.y)) - x)


func _band(body: ArrayMesh) -> ArrayMesh:
	var arrays := body.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var per := int((arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).size() / points.size())
	var g := PackedFloat32Array()
	for i in points.size():
		g.append(_inside(points[i]) if points[i].y > 1.0 and points[i].y < 1.46 else -1.0)
	# cada vértice novo = [a, b, t]: mistura de dois vértices do corpo (corte limpo na borda)
	var made: Array = []
	var ids := {}
	var tris := PackedInt32Array()
	var vert := func(a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not ids.has(key):
			ids[key] = made.size()
			made.append([key.x, key.y, 0.0 if a == b else g[key.x] / (g[key.x] - g[key.y])])
		return ids[key]
	for t in range(0, indices.size(), 3):
		var poly := PackedInt32Array()
		for k in 3:
			var a := indices[t + k]
			var b := indices[t + (k + 1) % 3]
			if g[a] > 0.0:
				poly.append(vert.call(a, a))
			if (g[a] > 0.0) != (g[b] > 0.0):
				poly.append(vert.call(a, b))
		for k in range(1, poly.size() - 1):
			tris.append_array([poly[0], poly[k], poly[k + 1]])
	var out := ArrayMesh.new()
	out.blend_shape_mode = body.blend_shape_mode
	for i in body.get_blend_shape_count():
		out.add_blend_shape(body.get_blend_shape_name(i))
	var absolute := body.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED
	var made_arrays := _cut(arrays, made, true)
	made_arrays[Mesh.ARRAY_INDEX] = tris
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for v: Array in made:
		var sum := {}
		for k in per:
			for e: Array in [[v[0], 1.0 - v[2]], [v[1], v[2]]]:
				var bone: int = arrays[Mesh.ARRAY_BONES][int(e[0]) * per + k]
				sum[bone] = float(sum.get(bone, 0.0)) + float(arrays[Mesh.ARRAY_WEIGHTS][int(e[0]) * per + k]) * float(e[1])
		var order := sum.keys()
		order.sort_custom(func(a: int, b: int) -> bool: return sum[a] > sum[b])
		var total := 0.0
		for k in mini(per, order.size()):
			total += sum[order[k]]
		for k in per:
			bones.append(order[k] if k < order.size() else 0)
			weights.append(sum[order[k]] / total if k < order.size() else 0.0)
	made_arrays[Mesh.ARRAY_BONES] = bones
	made_arrays[Mesh.ARRAY_WEIGHTS] = weights
	var shapes := []
	for shape: Array in body.surface_get_blend_shape_arrays(0):
		shapes.append(_cut(shape, made, absolute))
	var flags := body.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made_arrays, shapes, {}, flags)
	var tag := StandardMaterial3D.new()
	tag.resource_name = "Mat_Cloth"
	out.surface_set_material(0, tag)
	print("faixa: %d vértices" % made.size())
	return out


func _cut(arrays: Array, made: Array, lift: bool) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var place := PackedVector3Array()
	var turn := PackedVector3Array()
	for v: Array in made:
		var n := normals[v[0]].lerp(normals[v[1]], v[2])
		if lift:
			n = n.normalized()
		place.append(points[v[0]].lerp(points[v[1]], v[2]) + (n * 0.010 if lift else Vector3.ZERO))
		turn.append(n)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = place
	out[Mesh.ARRAY_NORMAL] = turn
	return out
