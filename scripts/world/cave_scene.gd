extends RefCounted
## Cenário das cavernas, montado em código a partir de CaveMaps: a galeria lá
## embaixo (rochas, chão, água, pontes, luzes) e a boca na superfície.
##
## A câmera olha do sudeste para o noroeste, então a rocha que fica entre ela e
## o chão é baixa (um rebordo) e a do fundo é alta.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Maps = preload("res://scripts/world/cave_maps.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const FloorShader = preload("res://shaders/cave_floor.gdshader")
const WaterShader = preload("res://shaders/cave_water.gdshader")
const RockShader = preload("res://shaders/cave_rock.gdshader")
const ToxicShader = preload("res://shaders/cave_toxic.gdshader")
const PH := "res://assets/third_party/poly-haven/"

const CELL := Maps.CELL
## Célula que o herói não atravessa: braseiro, cristal, estalagmite, sarcófago.
const BLOCKING := "fgpab"
const TRIAL_MARKS := "^v><1234D"


static func _rock_mat(cave: Dictionary, dark_variant := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = RockShader
	mat.set_meta("bakeable", true)  # usa posição do mundo, pode fundir
	var base := Color(cave["rock_dark"]) if dark_variant else Color(cave["rock"])
	var deep := Color(cave["rock_dark"]).darkened(0.24 if dark_variant else 0.14)
	var accent := Color(cave["glow"]).lerp(base, 0.55)
	var strength := 0.18
	if not bool(cave["carved"]) and Color(cave["floor_a"]).g > Color(cave["floor_a"]).r:
		# Toca do Brejo: musgo úmido no topo das pedras.
		accent = Color("#4d6e41")
		strength = 0.42
	elif bool(cave["carved"]):
		accent = Color("#8184a6")
		strength = 0.24
	mat.set_shader_parameter("rock_color", base)
	mat.set_shader_parameter("dark_color", deep)
	mat.set_shader_parameter("accent_color", accent)
	mat.set_shader_parameter("accent_strength", strength)
	mat.set_shader_parameter("carved", 1.0 if bool(cave["carved"]) else 0.0)
	# Cripta: alvenaria de lajes; nas outras, pedra irregular. As duas são CC0 do Poly Haven.
	if bool(cave["carved"]):
		mat.set_shader_parameter("detail_tex", load(PH + "castle_wall_slates_diff_1k.jpg"))
		mat.set_shader_parameter("detail_nor", load(PH + "castle_wall_slates_nor_gl_1k.jpg"))
		mat.set_shader_parameter("detail_scale", 0.28)
	else:
		mat.set_shader_parameter("detail_tex", load(PH + "medieval_blocks_02_diff_1k.jpg"))
		mat.set_shader_parameter("detail_nor", load(PH + "medieval_blocks_02_nor_gl_1k.jpg"))
		mat.set_shader_parameter("detail_scale", 0.2)
	return mat


static func build_underground(parent: Node3D, id: String) -> Node3D:
	var cave: Dictionary = Maps.CAVES[id]
	if cave.get("ice", false):
		return await load("res://scripts/world/cave_ice.gd").build(parent, id)
	if cave.has("builder"):
		return await load(cave["builder"]).build(parent, id)
	var root := Node3D.new()
	root.name = "Gallery_%s" % id
	parent.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var stone := Node3D.new()   # tudo que é estático vai aqui e é fundido no fim
	stone.name = "Stone"
	root.add_child(stone)
	var rock_light := _rock_mat(cave, false)
	var rock_dark := _rock_mat(cave, true)
	_floor(root, id)
	await WorldBuild.breathe()
	_colliders(root, id)
	await WorldBuild.breathe()
	_walls(stone, id, rng, rock_light, rock_dark)
	await WorldBuild.breathe()
	_water(root, id)
	await WorldBuild.breathe()
	_shore_stones(stone, id, rng, rock_dark)
	await WorldBuild.breathe()
	for row in Maps.rows(id):
		await WorldBuild.breathe()
		for col in Maps.cols(id):
			var at := Maps.to_world(id, col, row)
			match Maps.tile(id, col, row):
				"=": _bridge(stone, at, rng)
				"f": _brazier(root, stone, at, cave)
				"g": _crystals(root, stone, at, cave, rng, rock_dark)
				"p": _stalagmites(stone, at, cave, rng, rock_light)
				"o": _bones(stone, at, rng)
				"y": _web(stone, at, rng)
				"a": _sarcophagus(stone, at, cave, rng)
				"U": _stairs(root, stone, at, cave)
				"C": _hoard(stone, at, rng)
				".": _rubble(stone, id, col, row, at, rng, rock_dark)
	Craft.bake(stone)
	await WorldBuild.breathe()
	return root


# --- Chão, colisão e paredes -----------------------------------------------------

static func _is_floor(mark: String) -> bool:
	return mark != "#" and mark != "~"


static func _floor(root: Node3D, id: String) -> void:
	var cave: Dictionary = Maps.CAVES[id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			var mark := Maps.tile(id, col, row)
			# O chão também passa por baixo das rochas encostadas nele (sem frestas).
			if mark == "~" or mark == "=" or (mark == "#" and not _touches(id, col, row, false)):
				continue
			var c := Maps.to_world(id, col, row)
			var h := CELL * 0.5
			var quad := [Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h)]
			for v: Vector3 in quad:
				st.set_normal(Vector3.UP)
				st.add_vertex(c + v)
	var mesh := MeshInstance3D.new()
	mesh.name = "Floor"
	mesh.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = FloorShader
	mat.set_shader_parameter("color_a", cave["floor_a"])
	mat.set_shader_parameter("color_b", cave["floor_b"])
	mat.set_shader_parameter("slabs", 1.0 if cave["carved"] else 0.0)
	if bool(cave["carved"]):
		mat.set_shader_parameter("detail_tex", load(PH + "cobblestone_floor_08_diff_1k.jpg"))
		mat.set_shader_parameter("detail_nor", load(PH + "cobblestone_floor_08_nor_gl_1k.jpg"))
		mat.set_shader_parameter("use_normal", 1.0)
		mat.set_shader_parameter("detail_scale", 0.16)
	else:
		mat.set_shader_parameter("detail_tex", load(PH + "stony_dirt_path_diff_1k.jpg"))
		mat.set_shader_parameter("detail_scale", 0.22)
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)


## Vizinho (8 direções) que é chão; `water_too` conta a água como beirada.
static func _touches(id: String, col: int, row: int, water_too: bool) -> bool:
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			if dc == 0 and dr == 0:
				continue
			var mark := Maps.tile(id, col + dc, row + dr)
			if _is_floor(mark) or (water_too and mark == "~"):
				return true
	return false


## Faixas de células seguidas viram uma caixa só: o chão (topo em y = 0) e as
## barreiras de rocha e água.
static func _colliders(root: Node3D, id: String) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	for row in Maps.rows(id):
		var runs := {"floor": -1, "wall": -1}
		for col in Maps.cols(id) + 1:
			var mark := Maps.tile(id, col, row) if col < Maps.cols(id) else " "
			var is_floor := col < Maps.cols(id) and _is_floor(mark)
			var is_wall := col < Maps.cols(id) and (mark == "~" or (mark == "#" and _touches(id, col, row, false)))
			for entry: Array in [["floor", is_floor], ["wall", is_wall]]:
				var key: String = entry[0]
				if entry[1]:
					if runs[key] < 0:
						runs[key] = col
				elif runs[key] >= 0:
					var first := Maps.to_world(id, runs[key], row)
					var length: float = float(col - int(runs[key])) * CELL
					var shape := CollisionShape3D.new()
					var box := BoxShape3D.new()
					var tall := key == "wall"
					box.size = Vector3(length, 3.0 if tall else 1.0, CELL)
					shape.shape = box
					shape.position = first + Vector3((length - CELL) * 0.5, 1.5 if tall else -0.5, 0)
					body.add_child(shape)
					runs[key] = -1
		for col in Maps.cols(id):
			var mark := Maps.tile(id, col, row)
			if BLOCKING.contains(mark):
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(1.9, 1.6, 0.9) if mark == "a" else Vector3(0.9, 1.6, 0.9)
				shape.shape = box
				shape.position = Maps.to_world(id, col, row) + Vector3(0, 0.8, 0)
				body.add_child(shape)


## True quando há chão logo atrás (noroeste) desta rocha: ela taparia a visão.
static func _in_front(id: String, col: int, row: int) -> bool:
	for step: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-2, 0), Vector2i(0, -2), Vector2i(-2, -2), Vector2i(-2, -1), Vector2i(-1, -2)]:
		if _is_floor(Maps.tile(id, col + step.x, row + step.y)):
			return true
	return false


static func _walls(stone: Node3D, id: String, rng: RandomNumberGenerator, light: Material, dark: Material) -> void:
	var cave: Dictionary = Maps.CAVES[id]
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			if Maps.tile(id, col, row) != "#" or not _touches(id, col, row, true):
				continue
			var c := Maps.to_world(id, col, row)
			var low := _in_front(id, col, row)
			if cave["carved"]:
				_masonry(stone, c, low, light, dark, rng)
				continue
			var height := rng.randf_range(0.45, 0.85) if low else rng.randf_range(2.0, 3.1)
			var mat := dark if rng.randf() < 0.45 else light
			var jitter := Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))
			rock(stone, mat, c + jitter, CELL * rng.randf_range(0.66, 0.8), height, rng)
			# Pedra menor no pé, para a parede não parecer uma fileira de colunas.
			var side := Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9))
			rock(stone, dark if mat == light else light, c + side, rng.randf_range(0.45, 0.8), height * rng.randf_range(0.3, 0.55), rng)


## Cripta: paredes de blocos talhados em fiadas.
static func _masonry(stone: Node3D, c: Vector3, low: bool, light: Material, dark: Material, rng: RandomNumberGenerator) -> void:
	var courses := 1 if low else 4
	for course in courses:
		var y := 0.33 + course * 0.66
		var offset := 0.5 if course % 2 == 1 else 0.0
		for i in 2:
			var shift := (float(i) - 0.5) * (CELL * 0.5) + offset * 0.12
			Craft.block(stone, light if rng.randf() < 0.6 else dark, Vector3(CELL * 0.49, 0.64, CELL * 0.98),
					c + Vector3(shift, y, 0), Vector3(0, rng.randf_range(-2.0, 2.0), 0), 0.07)
	if not low and rng.randf() < 0.35:
		Craft.block(stone, dark, Vector3(CELL * 1.04, 0.3, CELL * 1.04), c + Vector3(0, courses * 0.66 + 0.18, 0), Vector3.ZERO, 0.08)


## Pedra facetada: um prisma irregular de 7 lados, mais largo embaixo.
static func rock(parent: Node3D, material: Material, at: Vector3, radius: float, height: float, rng: RandomNumberGenerator) -> MeshInstance3D:
	const SIDES := 7
	var rings: Array[PackedVector3Array] = []
	var levels := [0.0, 0.58, 1.0]
	var widths := [1.08, 0.92, 0.55]
	var spin := rng.randf() * TAU
	for k in 3:
		var ring := PackedVector3Array()
		for i in SIDES:
			var a := spin + TAU * float(i) / SIDES + rng.randf_range(-0.18, 0.18)
			var r := radius * float(widths[k]) * rng.randf_range(0.82, 1.18)
			var y := height * float(levels[k]) * (rng.randf_range(0.85, 1.12) if k > 0 else 1.0)
			ring.append(Vector3(cos(a) * r, y - (0.05 if k == 0 else 0.0), sin(a) * r))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var top := Vector3(0, height * 1.08, 0)
	for i in SIDES:
		var j := (i + 1) % SIDES
		for k in 2:
			for v: Vector3 in [rings[k][i], rings[k][j], rings[k + 1][j], rings[k][i], rings[k + 1][j], rings[k + 1][i]]:
				st.add_vertex(v)
		for v: Vector3 in [rings[2][i], rings[2][j], top]:
			st.add_vertex(v)
	st.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	mesh.material_override = material
	mesh.position = at
	parent.add_child(mesh)
	return mesh


# --- Água, pontes e enfeites -----------------------------------------------------

static func _water(root: Node3D, id: String) -> void:
	var cave: Dictionary = Maps.CAVES[id]
	var toxic: bool = cave.get("toxic", false)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	const SUB := 2
	var step := CELL / float(SUB)
	var points := PackedVector3Array()
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			var mark := Maps.tile(id, col, row)
			if mark != "~" and mark != "=":
				continue
			any = true
			var base := Maps.to_world(id, col, row) + Vector3(-CELL * 0.5, -0.07, -CELL * 0.5)
			if mark == "~" and (col + row) % 3 == 0:
				points.append(Maps.to_world(id, col, row) + Vector3(0, 0.1, 0))
			for sz in SUB:
				for sx in SUB:
					var p0 := base + Vector3(sx * step, 0, sz * step)
					var p1 := p0 + Vector3(step, 0, 0)
					var p2 := p0 + Vector3(step, 0, step)
					var p3 := p0 + Vector3(0, 0, step)
					var corners := [[p0, sx, sz], [p1, sx + 1, sz], [p2, sx + 1, sz + 1], [p0, sx, sz], [p2, sx + 1, sz + 1], [p3, sx, sz + 1]]
					for corner: Array in corners:
						st.set_normal(Vector3.UP)
						st.set_color(Color(_bank_near(id, col, row, int(corner[1]), int(corner[2]), SUB), 0, 0))
						st.add_vertex(corner[0])
	if not any:
		return
	var mesh := MeshInstance3D.new()
	mesh.name = "Water"
	mesh.mesh = st.commit()
	var mat := ShaderMaterial.new()
	if toxic:
		mat.shader = ToxicShader
		mat.set_shader_parameter("deep", Color(cave["water"]).darkened(0.3))
		mat.set_shader_parameter("shine", Color(cave["glow"]))
	else:
		mat.shader = WaterShader
		mat.set_shader_parameter("deep", cave["water"])
		mat.set_shader_parameter("shine", Color(cave["glow"]))
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)
	if toxic and not points.is_empty():
		root.add_child(_vapor(points, Color(cave["glow"])))


## 1 quando o vértice (sx, sz, em passos dentro da célula) encosta em chão ou rocha.
static func _bank_near(id: String, col: int, row: int, sx: int, sz: int, sub: int) -> float:
	var us: Array[int] = [col]
	var vs: Array[int] = [row]
	if sx == 0:
		us.append(col - 1)
	elif sx == sub:
		us.append(col + 1)
	if sz == 0:
		vs.append(row - 1)
	elif sz == sub:
		vs.append(row + 1)
	for u: int in us:
		for v: int in vs:
			var mark := Maps.tile(id, u, v)
			if mark != "~" and mark != "=":
				return 1.0
	return 0.0


## Vapor verde subindo do lodo: poucas névoas grandes e fracas, só para dar ar à sala.
static func _vapor(points: PackedVector3Array, color: Color) -> CPUParticles3D:
	var fog := CPUParticles3D.new()
	fog.name = "ToxicVapor"
	fog.amount = 16
	fog.lifetime = 5.0
	fog.preprocess = 5.0
	fog.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	fog.emission_points = points
	fog.direction = Vector3.UP
	fog.spread = 14.0
	fog.initial_velocity_min = 0.14
	fog.initial_velocity_max = 0.3
	fog.gravity = Vector3.ZERO
	fog.scale_amount_min = 1.1
	fog.scale_amount_max = 1.9
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color, 0.0))
	ramp.set_color(1, Color(color, 0.0))
	ramp.add_point(0.3, Color(color, 0.1))
	ramp.add_point(0.7, Color(color, 0.06))
	fog.color_ramp = ramp
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	var soft := Gradient.new()
	soft.set_color(0, Color(1, 1, 1, 1))
	soft.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = soft
	puff.width = 64
	puff.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = puff
	mat.no_depth_test = false
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	quad.material = mat
	fog.mesh = quad
	fog.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return fog


## Pedras baixas na borda onde o chão encontra a água, quebrando o recorte reto.
static func _shore_stones(stone: Node3D, id: String, rng: RandomNumberGenerator, dark: Material) -> void:
	for row in Maps.rows(id):
		for col in Maps.cols(id):
			var mark := Maps.tile(id, col, row)
			if mark != ".":
				continue
			var c := Maps.to_world(id, col, row)
			for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if Maps.tile(id, col + dir.x, row + dir.y) != "~":
					continue
				if rng.randf() > 0.85:
					continue
				var edge := c + Vector3(dir.x * (CELL * 0.44), -0.04, dir.y * (CELL * 0.44))
				var tangent := Vector3(-dir.y, 0, dir.x) * rng.randf_range(-0.55, 0.55)
				rock(stone, dark, edge + tangent, rng.randf_range(0.18, 0.34), rng.randf_range(0.12, 0.24), rng)


static func _bridge(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var wood := Craft.mat("wood", "#8a6240")
	var dark := Craft.mat("wood", "#5e4029")
	for i in 5:
		Craft.block(stone, wood if rng.randf() < 0.6 else dark,
				Vector3(CELL * 0.98, 0.09, CELL * 0.17),
				at + Vector3(rng.randf_range(-0.05, 0.05), -0.05, -CELL * 0.4 + i * CELL * 0.2), Vector3(0, rng.randf_range(-3.0, 3.0), 0), 0.02)
	for side: float in [-0.5, 0.5]:
		Craft.block(stone, dark, Vector3(0.18, 0.16, CELL), at + Vector3(side * CELL, -0.14, 0), Vector3.ZERO, 0.02)


static func _brazier(root: Node3D, stone: Node3D, at: Vector3, cave: Dictionary) -> void:
	var iron := Craft.mat("iron", "#3c3a3e")
	for i in 3:
		var a := TAU * i / 3.0
		Craft.tube(stone, iron, PackedVector3Array([at + Vector3(cos(a) * 0.36, 0, sin(a) * 0.36), at + Vector3(cos(a) * 0.14, 0.75, sin(a) * 0.14)]), PackedFloat32Array([0.05, 0.04]), 5)
	Craft.lathe(stone, iron, PackedVector2Array([Vector2(0.08, 0.68), Vector2(0.3, 0.78), Vector2(0.38, 0.98), Vector2(0.32, 0.98), Vector2(0.22, 0.86)]), at, 10)
	var flame := Craft.mat("glow", cave["flame"], 2.6)
	Craft.lathe(stone, flame, PackedVector2Array([Vector2(0.01, 0.9), Vector2(0.22, 1.02), Vector2(0.13, 1.28), Vector2(0.03, 1.55)]), at, 7)
	_light(root, at + Vector3(0, 1.7, 0), Color(cave["flame"]), 2.3, 8.5)


static func _crystals(root: Node3D, stone: Node3D, at: Vector3, cave: Dictionary, rng: RandomNumberGenerator, base: Material) -> void:
	var glow := Craft.mat("glow", cave["glow"], 1.5)
	rock(stone, base, at, 0.55, 0.3, rng)
	for i in 5:
		var a := TAU * i / 5.0 + rng.randf()
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.08, 0.42)
		var height := rng.randf_range(0.5, 1.25)
		var foot := at + lean * 0.5 + Vector3(0, 0.15, 0)
		Craft.tube(stone, glow, PackedVector3Array([foot, foot + Vector3(lean.x * 0.7, height * 0.78, lean.z * 0.7), foot + Vector3(lean.x, height, lean.z)]),
				PackedFloat32Array([0.11, 0.13, 0.01]), 6)
	_light(root, at + Vector3(0, 1.4, 0), Color(cave["glow"]), 1.3, 6.5)


static func _stalagmites(stone: Node3D, at: Vector3, cave: Dictionary, rng: RandomNumberGenerator, mat: Material) -> void:
	if cave["carved"]:
		# Pilar talhado, quebrado em cima.
		Craft.block(stone, mat, Vector3(1.0, 0.28, 1.0), at + Vector3(0, 0.14, 0), Vector3.ZERO, 0.06)
		Craft.lathe(stone, mat, PackedVector2Array([Vector2(0.34, 0.26), Vector2(0.28, 0.5), Vector2(0.27, 1.9), Vector2(0.36, 2.05), Vector2(0.14, 2.2)]), at, 10)
		return
	for i in 3:
		var side := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35)) if i > 0 else Vector3.ZERO
		var height := rng.randf_range(1.5, 2.1) if i == 0 else rng.randf_range(0.5, 1.0)
		var r := 0.36 if i == 0 else 0.2
		Craft.lathe(stone, mat, PackedVector2Array([Vector2(r, 0), Vector2(r * 0.62, height * 0.35), Vector2(r * 0.45, height * 0.6), Vector2(0.03, height)]), at + side, 7)


static func _bones(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var bone := Craft.mat("", "#d9d2bd")
	for i in 7:
		var a := rng.randf() * TAU
		var from := at + Vector3(rng.randf_range(-0.6, 0.6), 0.05, rng.randf_range(-0.6, 0.6))
		var to := from + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.25, 0.55)
		Craft.tube(stone, bone, PackedVector3Array([from, to]), PackedFloat32Array([0.035, 0.035]), 5)
		Craft.ball(stone, bone, from, 0.055)
		Craft.ball(stone, bone, to, 0.055)
	for i in 2:
		var skull := at + Vector3(rng.randf_range(-0.5, 0.5), 0.13, rng.randf_range(-0.5, 0.5))
		Craft.ball(stone, bone, skull, 0.16, Vector3(1.0, 0.85, 1.0))
		for side: float in [-0.06, 0.06]:
			Craft.ball(stone, Craft.mat("", "#2a2622"), skull + Vector3(side, 0.03, 0.13), 0.035)


static func _web(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var silk := Craft.mat("", "#cfd6d2")
	var center := at + Vector3(0, 0.03, 0)
	var spokes := 9
	var turn := rng.randf()
	var ends := PackedVector3Array()
	for i in spokes:
		var a := turn + TAU * i / spokes
		ends.append(center + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.9, 1.3))
		Craft.tube(stone, silk, PackedVector3Array([center, ends[i]]), PackedFloat32Array([0.012, 0.006]), 4)
	for ring: float in [0.35, 0.62, 0.9]:
		for i in spokes:
			Craft.tube(stone, silk, PackedVector3Array([center.lerp(ends[i], ring), center.lerp(ends[(i + 1) % spokes], ring)]), PackedFloat32Array([0.007, 0.007]), 4)
	# Casulo ao lado.
	Craft.ball(stone, silk, at + Vector3(0.6, 0.22, -0.4), 0.26, Vector3(1.0, 1.25, 1.0))


static func _sarcophagus(stone: Node3D, at: Vector3, cave: Dictionary, rng: RandomNumberGenerator) -> void:
	var body := Craft.mat("stone", cave["rock_dark"])
	var lid := Craft.mat("stone", cave["rock"])
	Craft.block(stone, body, Vector3(1.9, 0.64, 0.9), at + Vector3(0, 0.32, 0), Vector3.ZERO, 0.06)
	var shift := Vector3(rng.randf_range(-0.14, 0.14), 0.74, rng.randf_range(-0.1, 0.1))
	Craft.block(stone, lid, Vector3(2.0, 0.2, 1.0), at + shift, Vector3(0, rng.randf_range(-7.0, 7.0), 0), 0.07)
	Craft.block(stone, body, Vector3(1.1, 0.08, 0.12), at + shift + Vector3(0, 0.13, 0), Vector3.ZERO, 0.02)
	Craft.block(stone, body, Vector3(0.12, 0.08, 0.55), at + shift + Vector3(-0.28, 0.13, 0), Vector3.ZERO, 0.02)


static func _near_trial(id: String, col: int, row: int) -> bool:
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			if TRIAL_MARKS.contains(Maps.tile(id, col + dc, row + dr)):
				return true
	return false


static func _rubble(stone: Node3D, id: String, col: int, row: int, at: Vector3, rng: RandomNumberGenerator, mat: Material) -> void:
	if rng.randf() > 0.1 or _near_trial(id, col, row):
		return
	for i in rng.randi_range(1, 3):
		var p := at + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))
		rock(stone, mat, p, rng.randf_range(0.08, 0.18), rng.randf_range(0.05, 0.12), rng)


## Escada de volta à superfície: degraus subindo para o sul, com a claridade de fora.
static func _stairs(root: Node3D, stone: Node3D, at: Vector3, cave: Dictionary) -> void:
	var step := Craft.mat("stone", cave["rock"])
	for i in 4:
		var height := 0.22 * (i + 1)
		Craft.block(stone, step, Vector3(2.4, height, 0.55), at + Vector3(0, height * 0.5, 0.75 + i * 0.55), Vector3.ZERO, 0.05)
	var iron := Craft.mat("iron", "#3c3a3e")
	for side: float in [-1.35, 1.35]:
		Craft.tube(stone, iron, PackedVector3Array([at + Vector3(side, 0, 0.6), at + Vector3(side, 1.0, 0.6), at + Vector3(side, 1.9, 2.9)]),
				PackedFloat32Array([0.06, 0.05, 0.05]), 6)
	_light(root, at + Vector3(0, 3.2, 1.8), Color("#dbe9ff"), 2.6, 8.0)
	var label := Label3D.new()
	label.text = "Saída"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.font_size = 44
	label.outline_size = 10
	label.modulate = Color("#e8f1ff")
	label.no_depth_test = true
	label.position = at + Vector3(0, 2.5, 0.9)
	root.add_child(label)


## Moedas e taças em volta do baú.
static func _hoard(stone: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	var gold := Craft.mat("solid_iron", "#e8b64a")
	for i in 90:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.75, 1.7)
		var p := at + Vector3(cos(a) * r, 0, sin(a) * r * 0.75)
		var high := maxf(0.0, 1.7 - r) * 0.22 * rng.randf()
		Craft.lathe(stone, gold, PackedVector2Array([Vector2(0.001, high), Vector2(0.1, high), Vector2(0.1, high + 0.035), Vector2(0.001, high + 0.04)]), p, 7)
	for side: Vector3 in [Vector3(-1.25, 0, 0.5), Vector3(1.3, 0, -0.2)]:
		Craft.lathe(stone, gold, PackedVector2Array([Vector2(0.16, 0), Vector2(0.05, 0.08), Vector2(0.04, 0.28), Vector2(0.17, 0.4), Vector2(0.2, 0.56)]), at + side, 9)


static func _light(root: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.light_specular = 0.2
	light.distance_fade_enabled = true
	light.distance_fade_begin = 55.0
	light.distance_fade_length = 10.0
	light.position = at
	root.add_child(light)


# --- Boca na superfície ----------------------------------------------------------

## Retângulo com o topo em meio círculo (a abertura escura da boca).
static func _arch(half_width: float, straight: float) -> ArrayMesh:
	var points := PackedVector2Array([Vector2(half_width, 0), Vector2(half_width, straight)])
	for i in range(1, 12):
		var a := PI * float(i) / 12.0
		points.append(Vector2(cos(a) * half_width, straight + sin(a) * half_width))
	points.append(Vector2(-half_width, straight))
	points.append(Vector2(-half_width, 0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0, straight * 0.5, 0)
	for i in points.size():
		var p := points[i]
		var q := points[(i + 1) % points.size()]
		for v: Vector3 in [center, Vector3(q.x, q.y, 0), Vector3(p.x, p.y, 0)]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(v)
	return st.commit()

## Morro de pedra com um arco escuro virado para a câmera e degraus descendo.
static func build_mouth(parent: Node3D, id: String) -> Node3D:
	var cave: Dictionary = Maps.CAVES[id]
	if cave.get("ice", false):
		return load("res://scripts/world/cave_ice.gd").build_mouth(parent, id)
	if cave.has("builder"):
		return load(cave["builder"]).build_mouth(parent, id)
	var root := Node3D.new()
	root.name = "Mouth_%s" % id
	parent.add_child(root)
	root.position = Maps.mouth_base(id)
	root.rotation.y = deg_to_rad(float(cave["mouth_yaw"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) + 7
	var stone := Node3D.new()
	stone.name = "Stone"
	root.add_child(stone)
	var light := _rock_mat(cave, false)
	var dark := _rock_mat(cave, true)
	# Ombreiras e costas do morro: [posição, raio, altura].
	for part: Array in [
			[Vector3(-2.7, 0, -0.5), 1.15, 3.2], [Vector3(2.7, 0, -0.5), 1.15, 3.0],
			[Vector3(-3.8, 0, -1.9), 1.6, 3.6], [Vector3(3.8, 0, -1.9), 1.5, 3.3],
			[Vector3(-2.2, 0, -3.7), 1.9, 4.6], [Vector3(1.9, 0, -3.9), 2.0, 4.9],
			[Vector3(0.0, 0, -5.4), 2.4, 4.2], [Vector3(-3.9, 0, -4.4), 1.7, 2.6],
			[Vector3(4.0, 0, -4.5), 1.8, 2.4], [Vector3(-4.5, 0, 0.3), 0.9, 1.3],
			[Vector3(4.6, 0, 0.1), 0.8, 1.1], [Vector3(-3.4, 0, 1.8), 0.5, 0.6],
			[Vector3(3.5, 0, 2.1), 0.6, 0.55]]:
		rock(stone, light if rng.randf() < 0.55 else dark, part[0], part[1], part[2], rng)
	# Verga: pedras atravessadas por cima do vão.
	for part: Array in [[Vector3(-1.1, 2.75, -0.45), 1.15, 1.0], [Vector3(0.45, 2.95, -0.55), 1.2, 1.15], [Vector3(1.6, 2.7, -0.4), 0.9, 0.85]]:
		rock(stone, dark, part[0], part[1], part[2], rng)
	# Vão escuro e degraus que somem nele.
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color("#07070a")
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	var hole := MeshInstance3D.new()
	hole.name = "Hole"
	hole.mesh = _arch(1.55, 1.35)
	hole.material_override = black
	hole.position = Vector3(0, 0, -0.55)
	root.add_child(hole)
	var shades := ["#5b524a", "#3d3732", "#26221f", "#131110"]
	for i in 4:
		Craft.block(stone, Craft.mat("", shades[i]), Vector3(2.6 - i * 0.18, 0.14, 0.42), Vector3(0, 0.1 - i * 0.012, 0.95 - i * 0.44), Vector3.ZERO, 0.03)
	var wood := Craft.mat("wood", "#6b4a31")
	for side: float in [-1.45, 1.45]:
		Craft.block(stone, wood, Vector3(0.24, 2.5, 0.24), Vector3(side, 1.25, 0.15), Vector3(0, 0, -side * 2.0), 0.04)
	Craft.block(stone, wood, Vector3(3.35, 0.26, 0.28), Vector3(0, 2.52, 0.15), Vector3.ZERO, 0.04)
	for side: float in [-2.15, 2.15]:
		var post := Vector3(side, 0, 1.15)
		Craft.block(stone, wood, Vector3(0.14, 1.2, 0.14), post + Vector3(0, 0.6, 0), Vector3.ZERO, 0.02)
		Craft.lathe(stone, Craft.mat("glow", cave["flame"], 2.4), PackedVector2Array([Vector2(0.01, 1.2), Vector2(0.14, 1.3), Vector2(0.08, 1.5), Vector2(0.02, 1.68)]), post, 7)
		_light(root, post + Vector3(0, 1.8, 0.2), Color(cave["flame"]), 1.2, 5.5)
	Craft.bake(stone)
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_mask = 0
	root.add_child(body)
	for part: Array in [[Vector3(-3.2, 1.5, -1.4), Vector3(2.6, 3.0, 3.2)], [Vector3(3.2, 1.5, -1.4), Vector3(2.6, 3.0, 3.2)], [Vector3(0, 1.5, -3.4), Vector3(7.6, 3.0, 4.4)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[1]
		shape.shape = box
		shape.position = part[0]
		body.add_child(shape)
	var label := Label3D.new()
	label.text = "%s · nível %d" % [cave["name"], int(cave["level"])]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.font_size = 46
	label.outline_size = 12
	label.modulate = Color("#f4e2bd")
	label.position = Vector3(0, 5.6, -0.5)
	root.add_child(label)
	return root
