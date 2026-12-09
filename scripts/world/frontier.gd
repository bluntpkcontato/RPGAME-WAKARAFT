extends Node3D
## Hand-placed routes, resource deposits and cover. Stable names are shared by all peers.

const Data = preload("res://scripts/game/game_data.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const MeshBuilder = preload("res://scripts/world/woodland_meshes.gd")
const ResourceNode = preload("res://scripts/world/resource_node.gd")
const DirtTrail = preload("res://scripts/world/dirt_trail.gd")
const FOLIAGE = preload("res://shaders/foliage_fade.gdshader")
const TRAIL = preload("res://shaders/trail.gdshader")

var _random := RandomNumberGenerator.new()
var _rock := LowPoly.material("#606375")
var _rock_dark := LowPoly.material("#444551")
var _cave_rock := _fade_material(Color("#606375"))
var _cave_shadow := _fade_material(Color("#4b5060"))
var _bark := LowPoly.material("#614431")
var _moss := LowPoly.material("#626b4e")
var _gravel := LowPoly.material("#535362")
var _plot := LowPoly.material("#657747")
var _foliage := ShaderMaterial.new()
var _stone_mesh: Mesh
var _trees: Array[Mesh] = []


func _ready() -> void:
	_random.seed = 1245
	_foliage.shader = FOLIAGE
	var meshes := MeshBuilder.new()
	_stone_mesh = meshes.build(&"Stone", 713, Color("#687545"))
	_trees = [meshes.build(&"Oak", 112, Color("#648847")), meshes.build(&"PineHigh", 31, Color("#456e54")), meshes.build(&"PineShort", 18, Color("#678657"))]
	_trail(PackedVector3Array([Vector3(-13, 0.025, 4), Vector3(-24, 0.025, 7), Vector3(-35, 0.025, 5), Vector3(-45, 0.025, 4), Vector3(-58, 0.025, 7)]))
	_trail(PackedVector3Array([Vector3(3, 0.025, 16), Vector3(10, 0.025, 26), Vector3(8, 0.025, 38), Vector3(18, 0.025, 51)]))
	_trail(PackedVector3Array([Vector3(1, 0.025, -15), Vector3(12, 0.025, -20), Vector3(26, 0.025, -22), Vector3(39, 0.025, -24)]))
	_river()
	_cave()
	_grove()
	for i in 22:
		var z := -63.0 + float(i) * 6.0
		_rock_form(Vector3(67.0 + _random.randf_range(-1.0, 1.0), 0, z), Vector3(4, _random.randf_range(2.5, 5.2), 3.7), _rock)
		_rock_form(Vector3(z, 0, -67), Vector3(3.7, _random.randf_range(2.5, 5.2), 4), _rock_dark)
		_rock_form(Vector3(z, 0, 67), Vector3(3.6, _random.randf_range(2.0, 4.4), 4), _rock)
	_sign(Vector3(-12, 0, 2), "Ponte / Bridge")
	_sign(Vector3(6, 0, 17), "Bosque / Grove")
	_sign(Vector3(5, 0, -17), "Mina / Mine")
	_scatter_foliage(meshes)


func _trail(points: PackedVector3Array) -> void:
	var trail := DirtTrail.new()
	trail.centerline = points
	var widths := PackedFloat32Array()
	for i in points.size():
		widths.append(1.6 + 0.25 * sin(i * 1.3))
	trail.half_widths = widths
	var mat := ShaderMaterial.new()
	mat.shader = TRAIL
	trail.material_override = mat
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)


func _river() -> void:
	var water := LowPoly.material("#34687a", 0.12, 0.12)
	var shallows := LowPoly.material("#527d7d", 0.05, 0.06)
	var glint := LowPoly.material("#6294a0", 0.05, 0.15)
	LowPoly.box(self, water, Vector3(8.0, 0.036, 142), Vector3(-45, 0.011, 0))
	for x in [-49.0, -41.0]:
		LowPoly.box(self, shallows, Vector3(1.9, 0.046, 141), Vector3(x, 0.010, 0))
	for i in 45:
		var p := Vector3(_random.randf_range(-48.4, -41.6), 0.039, _random.randf_range(-69, 69))
		LowPoly.box(self, glint, Vector3(0.035, 0.006, _random.randf_range(0.2, 2.0)), p)
	# Solid river sections leave the two bridge crossings clear.
	for span: Vector2 in [Vector2(-70, 2), Vector2(6, 30), Vector2(34, 70)]:
		_collision(Vector3(-45, 0.75, (span.x + span.y) * 0.5), Vector3(8, 1.5, span.y - span.x))
	for bridge_z: float in [4.0, 32.0]:
		for i in 16:
			LowPoly.box(self, _bark, Vector3(0.65, 0.12, 3.45), Vector3(-50.2 + float(i) * 0.69, 0.018, bridge_z))
		for z in [bridge_z - 1.7, bridge_z + 1.7]:
			LowPoly.box(self, _bark, Vector3(11.3, 0.18, 0.16), Vector3(-45, 0.74, z))
			_collision(Vector3(-45, 0.44, z), Vector3(11.3, 0.9, 0.16))
			for x in [-50.0, -46.7, -43.3, -40.0]:
				LowPoly.box(self, _bark, Vector3(0.25, 1.0, 0.25), Vector3(x, 0.48, z))
	for i in 13:
		var z := -53.0 + float(i) * 8.7
		_rock_form(Vector3(-50.5, 0, z), Vector3(1.2, 0.68, 1.2), _rock)
		_tree(Vector3(-54.0 - 6.0 * (i % 2), 0, z + 2.5), i % 3, "RiverTree%d" % i)
	for i in 14:
		var z := -43.0 + float(i) * 7.0
		_reeds(Vector3(-39.1 + _random.randf_range(-0.6, 0.6), 0, z), i)
	_plot_patch(Vector3(-33, 0.027, -7), Vector3(8.5, 0.03, 6.8))
	_plot_patch(Vector3(-58, 0.027, 16), Vector3(8.0, 0.03, 6.5))


func _cave() -> void:
	# Cutaway cliff; the camera can see the galleries and both entrances.
	for i in 10:
		var z := -27.0 - float(i) * 2.23
		_rock_form(Vector3(30.1 + _random.randf_range(-0.55, 0.55), 0, z), Vector3(3.5, _random.randf_range(1.8, 4.2), 3.0), _cave_rock if i % 2 == 0 else _cave_shadow, true)
		if i < 6 or i > 7:
			_rock_form(Vector3(47.8, 0, z), Vector3(3.5, _random.randf_range(1.2, 2.5), 3.0), _cave_shadow, true)
		_rock_form(Vector3(28.6, 0, z - 0.6), Vector3(2.4, _random.randf_range(1.3, 3.6), 3.18), _rock_dark)
		_rock_form(Vector3(30.8, 0, z - 0.5), Vector3(1.5, _random.randf_range(0.35, 0.9), 1.9), _rock)
	for i in 7:
		_rock_form(Vector3(30.2 + float(i) * 2.9, 0, -48.0), Vector3(3.5, _random.randf_range(2.0, 4.7), 2.6), _rock, true)
	for x: float in [34.4, 43.6]:
		_rock_form(Vector3(x, 0, -25), Vector3(2.4, 4.2, 1.8), _cave_rock, true)
	LowPoly.limb(self, _cave_rock, Vector3(34.5, 3.4, -25), Vector3(39.1, 4.41, -25.2), 0.76, 0.87, 6)
	LowPoly.limb(self, _cave_shadow, Vector3(38.9, 4.39, -25.2), Vector3(43.8, 3.43, -25), 0.83, 0.74, 6)
	_rock_form(Vector3(40, 0, -36), Vector3(3.5, 1.7, 2.6), _rock, true)
	_lantern(Vector3(36, 0, -27))
	_lantern(Vector3(36.8, 0, -34.7))
	_lantern(Vector3(45, 0, -41))
	for p: Vector3 in [Vector3(35, 0, -29.5), Vector3(43.2, 0, -29.5), Vector3(34.8, 0, -43.3), Vector3(43.4, 0, -43.3)]:
		LowPoly.box(self, _bark, Vector3(0.25, 2.65, 0.26), p + Vector3(0, 1.3, 0), Vector3(0, 0, -5 if p.x < 39 else 5))
		LowPoly.box(self, _rock, Vector3(0.42, 0.22, 0.44), p + Vector3(0, 0.1, 0))
	for i in 26:
		var at := Vector3(_random.randf_range(31.8, 46.3), 0.02, _random.randf_range(-46.8, -26.3))
		var size := _random.randf_range(0.13, 0.47)
		_rock_form(at, Vector3(size, size * 0.42, size * 0.9), _gravel)
	for i in 12:
		var at := Vector3(22.0 + float(i % 4) * 6.3, 0, -27 - float(i / 4) * 9.3)
		_rock_form(at, Vector3(2.2, 1.9, 1.6), _moss)
	for i in 5:
		_deposit("copper", Vector3(21 + float(i) * 2.3, 0, -24 - float(i % 2) * 3.2), i)
	for i in 6:
		_deposit("iron", Vector3(33.4 + float(i % 2) * 10.6, 0, -32.5 - float(i / 2) * 4.6), i)
	for i in 2:
		_deposit("crystal", Vector3(36.5 + float(i) * 4.5, 0, -45.0), i)
	_plot_patch(Vector3(22, 0.027, -14), Vector3(8.7, 0.03, 7.6))
	_sign(Vector3(35.1, 0, -23.8), "Caverna do Ferro / Iron Cave")


func _grove() -> void:
	_plot_patch(Vector3(13.2, 0.027, 33.7), Vector3(8.5, 0.03, 7.9))
	for i in 26:
		var edge := -1.0 if i % 2 == 0 else 1.0
		var pos := Vector3(edge * _random.randf_range(7.0, 29.0), 0, 21 + (i / 2) * 3.2)
		if pos.distance_to(Vector3(13.2, 0, 33.7)) > 7.7:
			_tree(pos, i % 3, "GroveTree%d" % i)
	for i in 15:
		_tree(Vector3(-17.5 - _random.randf_range(0.0, 16.0), 0, -49.0 + float(i) * 3.2), i % 3, "Oakwood%d" % i)
	for i in 12:
		_tree(Vector3(18.0 + float(i % 3) * 7.0, 0, -9.0 + float(i / 3) * 7.0), i % 3, "EastPine%d" % i)
	for i in 8:
		_deposit("stone", Vector3(-20 + float(i % 4) * 11.8, 0, 29 + float(i / 4) * 18.5), i)


func _tree(at: Vector3, variant: int, node_name: String) -> void:
	var tree := ResourceNode.new()
	tree.name = node_name
	tree.position = at
	tree.rotation.y = _random.randf_range(-PI, PI)
	add_child(tree)
	var shape := CylinderShape3D.new()
	shape.height = 1.7
	shape.radius = 0.31
	tree.setup("wood", _trees[variant], _foliage, shape, Vector3(0, 0.85, 0), 4)


func _reeds(at: Vector3, index: int) -> void:
	var patch := ResourceNode.new()
	patch.name = "Reeds_%02d" % index
	patch.position = at
	add_child(patch)
	var shape := CylinderShape3D.new()
	shape.radius = 0.1
	shape.height = 0.1
	patch.setup("fiber", null, null, shape, Vector3(0, 0.05, 0), 2)
	var visual := patch.get_node("Visual") as Node3D
	var blade := LowPoly.material("#82934b")
	for i in 8:
		var tip := Vector3(cos(i * 2.12) * 0.23, _random.randf_range(0.32, 0.72), sin(i * 2.12) * 0.23)
		LowPoly.limb(visual, blade, tip * Vector3(0.4, 0, 0.4), tip, 0.044, 0.005, 3)
		if i % 3 == 0:
			LowPoly.limb(visual, _bark, tip * 0.73, tip + Vector3.UP * 0.09, 0.027, 0.024, 5)


func _deposit(resource: String, at: Vector3, index: int) -> void:
	var node := ResourceNode.new()
	node.name = "%s_%02d" % [resource.capitalize(), index]
	node.position = at
	add_child(node)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.4, 0.66, 1.05)
	node.setup(resource, _stone_mesh, _foliage, shape, Vector3(0, 0.33, 0), 5)
	if resource == "stone":
		return
	var visual := node.get_node("Visual") as Node3D
	var ore := LowPoly.material(Data.RESOURCES[resource]["color"], 0.18, 0.28 if resource == "crystal" else 0.06)
	for i in 5:
		var x := cos(i * 2.4) * 0.54
		var z := sin(i * 2.4) * 0.34
		var height := _random.randf_range(0.40, 0.72) if resource == "crystal" else _random.randf_range(0.16, 0.28)
		var bead := LowPoly.loft(visual, ore, [Vector4(0, 0.14, 0.12, 0), Vector4(height * 0.7, 0.17, 0.14, 0), Vector4(height, 0.015, 0.015, 0)], 5)
		bead.position = Vector3(x, 0.36, z)
		bead.rotation.z = x * 0.5


func _rock_form(at: Vector3, dimensions: Vector3, mat: Material, solid := false) -> void:
	var mesh := LowPoly.loft(self, mat, [Vector4(0, 0.88, 0.88, 0), Vector4(0.34, 1, 1, 0), Vector4(0.82, 0.77, 0.69, 0.07), Vector4(1.0, 0.3, 0.46, 0.13)], 6, _random.randf_range(-PI, PI))
	mesh.position = at
	mesh.scale = dimensions * Vector3(0.5, 1.0, 0.5)
	if solid:
		_collision(at + Vector3(0, 1.0, 0), Vector3(dimensions.x * 0.89, 2.0, dimensions.z * 0.94))


func _fade_material(color: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FOLIAGE
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("fade_radius", 2.45)
	mat.set_shader_parameter("fade_strength", 1.0)
	return mat


func _collision(at: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.collision_mask = 0
	body.position = at
	body.add_child(collision)
	add_child(body)


func _plot_patch(at: Vector3, dimensions: Vector3) -> void:
	var patch := LowPoly.loft(self, _plot, [Vector4(0, 1.0, 1.0, 0), Vector4(0.006, 1.0, 1.0, 0)], 9, 0.19)
	patch.position = at
	patch.scale = dimensions * Vector3(0.5, 1.0, 0.5)


func _lantern(at: Vector3) -> void:
	LowPoly.box(self, _bark, Vector3(0.13, 1.4, 0.13), at + Vector3(0, 0.7, 0))
	LowPoly.box(self, LowPoly.material("#ffbc66", 0.0, 0.9), Vector3(0.23, 0.28, 0.23), at + Vector3(0, 1.4, 0))
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, 1.45, 0)
	light.light_color = Color("#ffad6a")
	light.light_energy = 1.65
	light.omni_range = 6.8
	add_child(light)


func _sign(at: Vector3, title: String) -> void:
	LowPoly.box(self, _bark, Vector3(0.15, 1.1, 0.16), at + Vector3(0, 0.55, 0))
	LowPoly.box(self, _bark, Vector3(1.36, 0.34, 0.12), at + Vector3(0, 1.02, 0))
	var label := Label3D.new()
	label.text = title
	label.position = at + Vector3(0, 1.38, 0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0034
	label.font_size = 32
	label.modulate = Color("#f5d99d")
	add_child(label)


## Batched MultiMesh ground cover across the open frontier (no collisions, 4 draw calls).
func _scatter_foliage(meshes: MeshBuilder) -> void:
	var tufts: Array[Transform3D] = []
	var ferns: Array[Transform3D] = []
	var flowers: Array[Transform3D] = []
	var shrubs: Array[Transform3D] = []
	var plots: Array[Vector3] = [
		Vector3(-33, 0, -7), Vector3(-58, 0, 16), Vector3(22, 0, -14), Vector3(13.2, 0, 33.7),
	]
	var step := 3.4
	var x := -60.0
	while x <= 60.0:
		var z := -60.0
		while z <= 60.0:
			var px := x + _random.randf_range(-1.4, 1.4)
			var pz := z + _random.randf_range(-1.4, 1.4)
			z += step
			# Keep clearing, river bed, and rocky cave interior clear.
			if maxf(absf(px), absf(pz)) < 17.5:
				continue
			if px > -51.5 and px < -38.5:
				continue
			if px > 27.5 and px < 50.5 and pz > -50.5 and pz < -23.0:
				continue
			var on_plot := false
			for plot in plots:
				if absf(px - plot.x) < 4.6 and absf(pz - plot.z) < 4.2:
					on_plot = true
					break
			if on_plot:
				continue
			var roll := _random.randf()
			if roll < 0.42:
				for k in _random.randi_range(2, 5):
					var s := _random.randf_range(0.85, 1.45)
					var spot := Vector3(px + _random.randf_range(-0.9, 0.9), 0.0, pz + _random.randf_range(-0.9, 0.9))
					tufts.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(s, s * _random.randf_range(0.85, 1.3), s)), spot))
				if _random.randf() < 0.35:
					var fs := _random.randf_range(0.9, 1.35)
					flowers.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * fs), Vector3(px, 0.0, pz)))
			elif roll < 0.64:
				for k in _random.randi_range(1, 2):
					var s := _random.randf_range(0.85, 1.4)
					var spot := Vector3(px + _random.randf_range(-0.6, 0.6), 0.0, pz + _random.randf_range(-0.6, 0.6))
					ferns.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * s), spot))
			elif roll < 0.74:
				var s := _random.randf_range(0.68, 1.22)
				shrubs.append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * s), Vector3(px, 0.0, pz)))
		x += step

	var veg_mat := StandardMaterial3D.new()
	veg_mat.vertex_color_use_as_albedo = true
	veg_mat.roughness = 1.0
	veg_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	veg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_add_multimesh("FrontierGrass", _make_grass_mesh(), tufts, veg_mat, false)
	_add_multimesh("FrontierFerns", _make_fern_mesh(), ferns, veg_mat, false)
	_add_multimesh("FrontierFlowers", _make_flower_mesh(), flowers, veg_mat, false)
	var shrub_mat := StandardMaterial3D.new()
	shrub_mat.vertex_color_use_as_albedo = true
	shrub_mat.roughness = 1.0
	shrub_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_add_multimesh("FrontierShrubs", meshes.build(&"Shrub", 9123, Color("#466e36")), shrubs, shrub_mat, true)


func _add_multimesh(node_name: String, mesh: Mesh, frames: Array[Transform3D], mat: Material, shadows: bool) -> void:
	if frames.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = frames.size()
	for i in frames.size():
		mm.set_instance_transform(i, frames[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _make_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_col := Color("#3d682b")
	var tip_col := Color("#9bb356")
	for i in 5:
		var a := TAU * i / 5.0 + 0.35
		var lean := Vector3(sin(a), 0, cos(a)) * 0.14
		var side := Vector3(cos(a), 0, -sin(a)) * 0.05
		var h := 0.36 + 0.11 * float(i % 3)
		st.set_normal(Vector3.UP)
		st.set_color(base_col)
		st.add_vertex(lean * 0.28 - side)
		st.set_color(base_col)
		st.add_vertex(lean * 0.28 + side)
		st.set_color(tip_col)
		st.add_vertex(lean + Vector3(0, h, 0))
	return st.commit()


func _make_fern_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_a := Color("#345c26")
	var col_b := Color("#669444")
	for i in 6:
		var a := TAU * i / 6.0
		var dir := Vector3(sin(a), 0, cos(a))
		var side := Vector3(cos(a), 0, -sin(a))
		var mid := dir * 0.32 + Vector3(0, 0.34, 0)
		var tip := dir * 0.62 + Vector3(0, 0.16, 0)
		for tri: Array in [
			[Vector3.ZERO, col_a, mid - side * 0.10, col_b, mid + side * 0.10, col_b],
			[mid - side * 0.10, col_b, tip, col_b.lightened(0.15), mid + side * 0.10, col_b],
		]:
			st.set_normal(Vector3.UP)
			st.set_color(tri[1]); st.add_vertex(tri[0])
			st.set_color(tri[3]); st.add_vertex(tri[2])
			st.set_color(tri[5]); st.add_vertex(tri[4])
	return st.commit()


func _make_flower_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stem := Color("#467532")
	var petal := Color("#f3d262")
	st.set_normal(Vector3.UP)
	for v: Vector3 in [Vector3(-0.018, 0, 0), Vector3(0.018, 0, 0), Vector3(0, 0.32, 0)]:
		st.set_color(stem); st.add_vertex(v)
	var c := Vector3(0, 0.32, 0)
	for i in 5:
		var a0 := TAU * i / 5.0
		var a1 := a0 + TAU / 10.0
		var a2 := a0 + TAU / 5.0
		for v: Vector3 in [c, c + Vector3(sin(a0), 0, cos(a0)) * 0.04, c + Vector3(sin(a1), 0.012, cos(a1)) * 0.095]:
			st.set_color(petal); st.add_vertex(v)
		for v: Vector3 in [c, c + Vector3(sin(a1), 0.012, cos(a1)) * 0.095, c + Vector3(sin(a2), 0, cos(a2)) * 0.04]:
			st.set_color(petal); st.add_vertex(v)
	return st.commit()
