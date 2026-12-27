extends Node3D
## O que se vê através da água: pedras, algas e 4 espécies de corais (modelados no Blender)
## no fundo do rio, do lago e do mar raso, e cardumes de peixes esculpidos perto da câmera.
## Só visual, nada em rede; semente própria e fixa.

const Stylized = preload("res://scripts/world/stylized_nature.gd")
const SHADER = preload("res://shaders/water_life.gdshader")
const WATER = preload("res://shaders/frontier_water.gdshader")
const MARINE_DIR := "res://assets/world/marine/"
const CHUNK := 32.0
const SEE := 62.0
const TOP := -0.95          # nada passa daqui para cima: quem nada não atravessa pedra
const SCHOOLS := 7
const PER_SCHOOL := 8
const NEAR := 26.0
const FISH_COLORS := ["#ff8a3c", "#dcebf0", "#3cc2cc", "#ffd24a", "#f07294"]
const REEF_HUES := [0.0, 0.08, 0.52, 0.86, 0.45]   # giro de matiz por cardume de recife
const CORAL_KINDS := ["coral_staghorn", "coral_tube", "coral_table", "coral_fan"]
const CORAL_PALETTE := [
	"#ef6d5b", "#e38cd1", "#f0b44e", "#5498de", "#f28c6b", "#9b7be6", "#4cc4a8",
]

var _rng := RandomNumberGenerator.new()
var _batches := {}
var _fish_river: MultiMesh
var _fish_reef: MultiMesh
var _schools: Array[Dictionary] = []
var _waters: Array[ShaderMaterial] = []
var _night := -1.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.seed = 90417
	_dress_floor()
	_flush()
	_build_fish()
	for node: Node in get_parent().find_children("*", "MeshInstance3D", true, false):
		var mat := (node as MeshInstance3D).material_override as ShaderMaterial
		if mat != null and mat.shader == WATER:
			_waters.append(mat)
	add_to_group("night_lights")     # day_night_lighting avisa o quanto é noite


func set_night(amount: float) -> void:
	if absf(amount - _night) < 0.004:
		return
	_night = amount
	for mat in _waters:
		mat.set_shader_parameter("night", amount)


static func _load_glb_mesh(file_name: String) -> Mesh:
	var path := MARINE_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	var found := inst.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	inst.free()
	return mesh


## Material de cardume; se o peixe veio com textura (marine_fish.py), usa ela no shader do nado.
static func fish_material(mesh: Mesh) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("fish", true)
	var own := mesh.surface_get_material(0) as BaseMaterial3D if mesh != null else null
	if own != null and own.albedo_texture != null:
		mat.set_shader_parameter("painted", true)
		mat.set_shader_parameter("skin", own.albedo_texture)
	return mat


func _dress_floor() -> void:
	var z := -176.0
	while z < 326.0:
		var half := WorldTerrain.river_radius(z) - 0.5
		for i in ceili(half / 4.0):
			_patch(Vector3(-45.0 + _rng.randf_range(-half, half), 0, z + _rng.randf_range(-1.0, 1.0)), false)
		z += 1.9
	for i in 26:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf())
		_patch(Vector3(105.0 + cos(a) * r * 6.6, 0, 52.0 + sin(a) * r * 6.1), false)
	for i in 1200:
		var x := _rng.randf_range(-232.0, 152.0)
		_patch(Vector3(x, 0, WorldTerrain.coast_z(x) + 3.0 + _rng.randf() * _rng.randf() * 90.0), true)


## Um canteiro: uma ou duas pedras e plantas/corais variados em volta, com vazio de areia entre canteiros.
func _patch(at: Vector3, sea: bool) -> void:
	if _rng.randf() < 0.55:
		_put("rock%d" % _rng.randi_range(0, 2), at, _rng.randf_range(0.5, 1.5) * (1.5 if sea else 1.0), Color.WHITE)
	for i in _rng.randi_range(1, 4):
		var spot := at + Vector3(_rng.randf_range(-1.4, 1.4), 0, _rng.randf_range(-1.4, 1.4))
		if sea and _rng.randf() < 0.48:
			var kind: String = CORAL_KINDS[_rng.randi() % CORAL_KINDS.size()]
			var col := Color(CORAL_PALETTE[_rng.randi() % CORAL_PALETTE.size()])
			_put(kind, spot, _rng.randf_range(0.85, 1.75), col)
		else:
			_put("weed", spot, _rng.randf_range(0.6, 1.25), Color(["#3f9a4a", "#6fb84a", "#2f8a68"][_rng.randi() % 3]))


func _put(kind: String, at: Vector3, size: float, color: Color) -> void:
	at.y = WorldTerrain.height_at(at.x, at.z)
	var room := TOP - at.y
	if room < 0.25 or is_nan(WorldTerrain.water_surface_at(at)):
		return
	var tall: float = {"weed": 0.95, "coral_staghorn": 0.65, "coral_tube": 0.68, "coral_table": 0.56, "coral_fan": 0.68}.get(kind, 0.62)
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, minf(size, room / tall), size))
	var chunk := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	var key := [kind, chunk]
	if not _batches.has(key):
		_batches[key] = []
	(_batches[key] as Array).append([Transform3D(basis, at - Vector3(0, 0.06, 0)), color * _rng.randf_range(0.86, 1.12)])


func _flush() -> void:
	var weed_mat := ShaderMaterial.new()
	weed_mat.shader = SHADER
	weed_mat.set_shader_parameter("sway", 0.22)

	var fan_mat := ShaderMaterial.new()
	fan_mat.shader = SHADER
	fan_mat.set_shader_parameter("sway", 0.08)

	var coral_mat := ShaderMaterial.new()
	coral_mat.shader = SHADER
	coral_mat.set_shader_parameter("sway", 0.0)

	var fallback_coral := _coral_fallback_mesh()
	var meshes := {"weed": _weed_mesh()}
	for kind: String in CORAL_KINDS:
		var loaded := _load_glb_mesh(kind + ".glb")
		meshes[kind] = loaded if loaded != null else fallback_coral
	for i in 3:
		meshes["rock%d" % i] = Stylized.rock(i, Vector3(1.25, 0.62, 1.0), false, Color("#e6e6cf"))

	for key: Array in _batches:
		var kind: String = key[0]
		var mesh: Mesh = meshes.get(kind)
		if mesh == null:
			continue
		var rows: Array = _batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = rows.size()
		var center := Vector3((key[1].x + 0.5) * CHUNK, 0, (key[1].y + 0.5) * CHUNK)
		for i in rows.size():
			var frame: Transform3D = rows[i][0]
			frame.origin -= center
			mm.set_instance_transform(i, frame)
			mm.set_instance_color(i, rows[i][1])
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.position = center
		if kind == "weed":
			inst.material_override = weed_mat
		elif kind == "coral_fan":
			inst.material_override = fan_mat
		elif kind.begins_with("coral_"):
			inst.material_override = coral_mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_end = SEE + CHUNK * 0.7
		add_child(inst)
	_batches.clear()


func _weed_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		var out := Vector3(sin(a), 0, cos(a))
		var side := Vector3(cos(a), 0, -sin(a)) * 0.07
		var h := 0.5 + 0.15 * float(i % 4)
		var foot := out * 0.07
		var mid := out * 0.16 + Vector3(0, h * 0.55, 0)
		var tip := out * 0.32 + Vector3(0, h, 0)
		for v: Array in [[foot - side * 0.6, 0.55], [foot + side * 0.6, 0.55], [mid + side, 0.85],
				[foot - side * 0.6, 0.55], [mid + side, 0.85], [mid - side, 0.85], [mid - side, 0.85], [mid + side, 0.85], [tip, 1.25]]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(v[1], v[1], v[1] * 0.9))
			st.add_vertex(v[0])
	return st.commit()


func _coral_fallback_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in 7:
		var a := TAU * i / 7.0
		var lean := Vector3(sin(a), 0, cos(a)) * (0.0 if i == 0 else 0.26)
		var h := 0.6 if i == 0 else 0.32 + 0.07 * float(i % 3)
		for k in 5:
			var b0 := Vector3(sin(TAU * k / 5.0), 0, cos(TAU * k / 5.0))
			var b1 := Vector3(sin(TAU * (k + 1) / 5.0), 0, cos(TAU * (k + 1) / 5.0))
			var up := lean + Vector3(0, h, 0)
			var foot := lean * 0.3
			for v: Array in [[foot + b0 * 0.06, 0.5], [foot + b1 * 0.06, 0.5], [up + b1 * 0.085, 1.0],
					[foot + b0 * 0.06, 0.5], [up + b1 * 0.085, 1.0], [up + b0 * 0.085, 1.0],
					[up + b0 * 0.085, 1.0], [up + b1 * 0.085, 1.0], [up + Vector3(0, 0.06, 0), 1.3]]:
				st.set_color(Color(v[1], v[1], v[1]))
				st.add_vertex(v[0])
	st.generate_normals()
	return st.commit()


func _fish_fallback_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0, 0, -0.5)
	var peduncle := Vector3(0, 0, 0.32)
	var ribs := [Vector3(0.15, 0, -0.14), Vector3(0, 0.15, -0.1), Vector3(-0.15, 0, -0.14), Vector3(0, -0.13, -0.1)]
	for i in 4:
		var a: Vector3 = ribs[i]
		var b: Vector3 = ribs[(i + 1) % 4]
		var shade := 1.0 if i < 2 else 0.8
		for v: Vector3 in [nose, a, b, peduncle, b, a]:
			st.set_normal(Vector3(a.x + b.x, 0.2, 0).normalized() if i > 1 else Vector3.UP)
			st.set_color(Color(shade, shade, shade))
			st.add_vertex(v)
	return st.commit()


func _make_fish_mm(node_name: String, mesh: Mesh, count: int, mat: ShaderMaterial) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -200, 0)))
		mm.set_instance_custom_data(i, Color(_rng.randf(), 0, 0))
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = AABB(Vector3(-900, -20, -400), Vector3(1700, 40, 2000))
	add_child(inst)
	return mm


func _build_fish() -> void:
	var fallback := _fish_fallback_mesh()
	var river_mesh := _load_glb_mesh("fish_river.glb")
	var reef_mesh := _load_glb_mesh("fish_reef.glb")
	if river_mesh == null:
		river_mesh = fallback
	if reef_mesh == null:
		reef_mesh = river_mesh

	# Cardumes pares usam peixes tropicais de recife (mais vibrantes); ímpares usam peixes fusiformes.
	var river_schools := 0
	var reef_schools := 0
	for s in SCHOOLS:
		if s % 2 == 0:
			reef_schools += 1
		else:
			river_schools += 1
	_fish_reef = _make_fish_mm("FishReef", reef_mesh, reef_schools * PER_SCHOOL, fish_material(reef_mesh))
	_fish_river = _make_fish_mm("FishRiver", river_mesh, river_schools * PER_SCHOOL, fish_material(river_mesh))

	var r_idx := 0
	var f_idx := 0
	for s in SCHOOLS:
		var is_reef := s % 2 == 0
		var mm := _fish_reef if is_reef else _fish_river
		var base_i := (f_idx if is_reef else r_idx) * PER_SCHOOL
		if is_reef:
			f_idx += 1
		else:
			r_idx += 1
		var col := Color(FISH_COLORS[s % FISH_COLORS.size()])
		var mates: Array[Vector3] = []
		for i in PER_SCHOOL:
			mm.set_instance_color(base_i + i, col * _rng.randf_range(0.86, 1.12))
			mm.set_instance_custom_data(base_i + i, Color(_rng.randf(), REEF_HUES[s % REEF_HUES.size()] if is_reef else 0.0, 0.0))
			mates.append(Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-0.14, 0.14), i * 0.30 + _rng.randf_range(-0.2, 0.2)))
		_schools.append({
			"mm": mm, "base": base_i, "at": Vector3(0, -200, 0), "yaw": 0.0,
			"speed": 0.85, "wait": s * 0.15, "mates": mates, "live": false,
			"phase": _rng.randf() * TAU, "size": 0.62 if is_reef else 0.56,
		})


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var forward := -camera.global_basis.z
	var focus := camera.global_position
	if forward.y < -0.05:
		focus += forward * (focus.y / -forward.y)
	var hero := get_tree().get_first_node_in_group("players") as Node3D
	for s in SCHOOLS:
		var school := _schools[s]
		var mm: MultiMesh = school["mm"]
		var base_i: int = school["base"]
		var at: Vector3 = school["at"]
		if not school["live"] or Vector2(at.x - focus.x, at.z - focus.z).length() > NEAR + 6.0:
			school["live"] = false
			school["wait"] -= delta
			if school["wait"] <= 0.0:
				school["wait"] = 0.4
				var a := _rng.randf() * TAU
				var tryp := focus + Vector3(sin(a), 0, cos(a)) * _rng.randf_range(4.0, NEAR)
				tryp.y = 0.0
				if WorldTerrain.is_deep_water(tryp, 1.3):
					school["at"] = tryp
					school["yaw"] = _rng.randf() * TAU
					school["live"] = true
			if not school["live"]:
				if at.y > -100.0:
					school["at"] = Vector3(at.x, -200, at.z)
					for i in PER_SCHOOL:
						mm.set_instance_transform(base_i + i, Transform3D(Basis.IDENTITY, Vector3(0, -200, 0)))
				continue
			at = school["at"]
		var yaw: float = school["yaw"]
		school["phase"] += delta
		var pace := 0.90
		yaw += sin(float(school["phase"]) * 0.6) * 0.35 * delta
		# foge de quem nada ou passa perto
		if hero != null:
			var away := Vector3(at.x - hero.global_position.x, 0, at.z - hero.global_position.z)
			if away.length() < 3.4 and hero.global_position.y < 0.3:
				yaw = lerp_angle(yaw, atan2(-away.x, -away.z), 1.0 - exp(-6.0 * delta))
				pace = 3.6
		var speed := lerpf(school["speed"], pace, 1.0 - exp(-3.0 * delta))
		school["speed"] = speed
		var dir := Vector3(-sin(yaw), 0, -cos(yaw))
		if not WorldTerrain.is_deep_water(at + dir * 2.0, 1.2):
			# margem ou obstáculo à frente: procura o primeiro rumo livre com água funda
			var turn_dir := 1.0
			var found_turn := false
			for off: float in [0.7, -0.7, 1.4, -1.4, 2.3, -2.3]:
				var probe := dir.rotated(Vector3.UP, off)
				if WorldTerrain.is_deep_water(at + probe * 2.0, 1.2):
					turn_dir = signf(off)
					found_turn = true
					break
			yaw += turn_dir * (3.8 if found_turn else 5.2) * delta
			dir = Vector3(-sin(yaw), 0, -cos(yaw))
			if WorldTerrain.is_deep_water(at + dir * 0.65, 1.15):
				at += dir * speed * 0.55 * delta
		else:
			at += dir * speed * delta
		at.y = 0.0
		school["at"] = at
		school["yaw"] = yaw
		var basis := Basis(Vector3.UP, yaw)
		var size: float = school["size"]
		for i in PER_SCHOOL:
			var mate: Vector3 = (school["mates"] as Array[Vector3])[i]
			var spot := at + basis * mate
			var bed := WorldTerrain.height_at(spot.x, spot.z)
			spot.y = maxf(bed + 0.24, -0.60 + mate.y)
			var shown := size if bed < -0.95 else 0.0001
			mm.set_instance_transform(base_i + i, Transform3D(
				Basis(Vector3.UP, yaw + sin(float(school["phase"]) * 1.7 + i) * 0.16).scaled(Vector3.ONE * shown), spot))
