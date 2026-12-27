extends "res://scripts/world/far_place.gd"
## Passagem Gélida: portão monumental no extremo norte da Terra, encravado na
## cordilheira entre a Cachoeira da Nascente e a Torre dos Cristais. Fica selado
## pelo fogo do Dragão Vermelho até o fim do Capítulo I; depois abre o caminho
## para as Terras Nevadas (Capítulo II), espelhando o Portão do Degelo.

const SnowKit = preload("res://scripts/world/snow_kit.gd")
const SealShader = preload("res://shaders/cave_seal.gdshader")
const MistShader = preload("res://shaders/far_mist.gdshader")
const BannerShader = preload("res://shaders/waystone_banner.gdshader")
const InlayShader = preload("res://shaders/waystone_inlay.gdshader")

const RUIN_STONES := ["#8c96a6", "#7a8596", "#9aa4b2", "#6e798a"]
const SNOW_HEX := "#edf6ff"

var _fog_mats: Array[ShaderMaterial] = []
var _flakes: GPUParticles3D
var _pass_center := Vector3.ZERO


func _build() -> void:
	add_to_group("night_lights")
	var c := FarMap.PASS
	var floor_y := FarMap.PASS_H
	_pass_center = Vector3(c.x, floor_y, c.y)

	_approach_and_stairs(c, floor_y)
	await WorldBuild.breathe()
	_courtyard(c, floor_y)
	await WorldBuild.breathe()
	_gatehouse(c, floor_y)
	await WorldBuild.breathe()
	_ruin_wings(c, floor_y)
	await WorldBuild.breathe()
	_banners(c, floor_y)
	await WorldBuild.breathe()
	_frost_surroundings(c, floor_y)
	await WorldBuild.breathe()
	_mist_layers(c, floor_y)
	await WorldBuild.breathe()
	_snowfall(c, floor_y)
	await WorldBuild.breathe()

	var gate := NorthPassGate.new()
	gate.name = "NorthPassGate"
	gate.position = Vector3(c.x, floor_y, c.y - 5.2)
	add_child(gate)

	_title(Vector3(c.x, floor_y + 8.6, c.y - 4.8), "Passagem Gélida / Frost Pass")
	await WorldBuild.breathe()


func set_night(amount: float) -> void:
	for m in _fog_mats:
		m.set_shader_parameter("night", amount)


func _process(delta: float) -> void:
	super(delta)
	if _flakes == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var near := Vector2(camera.global_position.x - _pass_center.x, camera.global_position.z - _pass_center.z).length() < 62.0
	_flakes.visible = near
	_flakes.emitting = near


# --- Materiais e auxiliares nevados ----------------------------------------------

func _snow_stone(snow := 0.82) -> Material:
	return SnowKit.mat(RUIN_STONES[_rng.randi() % RUIN_STONES.size()], snow)


func _mesh_at(root: Node3D, mesh: Mesh, material: Material, at: Vector3, yaw := 0.0, size := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * size
	root.add_child(mi)
	return mi


func _pillar_col(root: Node3D, at: Vector3, r: float, h: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	var col := CollisionShape3D.new()
	col.shape = shape
	body.position = at + Vector3(0, h * 0.5, 0)
	body.add_child(col)
	root.add_child(body)


func _drift(root: Node3D, at: Vector3, size: Vector3) -> void:
	Craft.ball(root, SnowKit.mat(SNOW_HEX, 1.0), at, 1.0, size)


# --- Escadaria e chegada ---------------------------------------------------------

func _approach_and_stairs(c: Vector2, floor_y: float) -> void:
	var root := _part("StairsAndApproach")
	# Escadaria esculpida com neve depositada pelo shader SnowKit no topo dos degraus.
	var z_top := c.y + 11.5
	var z_low := c.y + 18.5
	var half := 3.4
	var low := 1.4
	var count := ceili((floor_y - low) / 0.22)
	var run := (z_low - z_top) / float(count)
	for i in count:
		var y := floor_y - (i + 0.5) * (floor_y - low) / float(count)
		var x := -half
		while x < half - 0.1:
			var w := snappedf(_rng.randf_range(1.0, 1.85), 0.1)
			if half - x - w < 0.6:
				w = snappedf(half - x, 0.05)
			Craft.block(root, _snow_stone(0.55), Vector3(w - 0.03, 0.5, run + 0.14),
					Vector3(c.x + x + w * 0.5, y - 0.18 + _rng.randf_range(-0.015, 0.015), z_top + (i + 0.5) * run),
					Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-1.0, 1.0), 0), 0.06)
			x += w
	# Rampa física suave idêntica à escada.
	var slope := Craft.node(root, Vector3(c.x, (floor_y + low) * 0.5, (z_top + z_low) * 0.5))
	slope.rotation.x = atan2(floor_y - low, z_low - z_top)
	Craft.solid(slope, Vector3(0, -0.12, 0), Vector3(half * 2.0, 0.4, Vector2(z_low - z_top, floor_y - low).length() + 0.35))
	# Parapeitos escalonados com capuz de neve e pedestais nos pés da escada.
	for side: float in [-1.0, 1.0]:
		var edge := c.x + side * (half + 0.42)
		for i in 5:
			var t := (i + 0.5) / 5.0
			Craft.block(root, _snow_stone(0.9), Vector3(0.82, 1.15, (z_low - z_top) / 5.0 - 0.04),
					Vector3(edge, lerpf(floor_y, low, t) + 0.12, lerpf(z_top, z_low, t)),
					Vector3(rad_to_deg(slope.rotation.x), 0, 0), 0.09)
		Craft.solid(slope, Vector3(side * (half + 0.42), 0.35, 0), Vector3(0.82, 1.3, z_low - z_top))
		# Pedestais fortes na base e no topo da escada com braseiros.
		for end_spec: Array in [[z_low + 0.85, low, 1.75], [z_top - 0.9, floor_y, 2.05]]:
			var ez: float = float(end_spec[0])
			var ey: float = float(end_spec[1])
			var eh: float = float(end_spec[2])
			var bx := c.x + side * (half + 1.1)
			Craft.block(root, _snow_stone(0.85), Vector3(1.45, 0.55, 1.45), Vector3(bx, ey + 0.22, ez), Vector3.ZERO, 0.08)
			_drift(root, Vector3(bx + side * 0.55, ey + 0.08, ez + 0.35), Vector3(1.2, 0.32, 1.1))
			_torch(root, Vector3(bx, ey + 0.45, ez), eh, true)
	# Lajes soltas nevadas guiando da trilha até o primeiro degrau (sem invadir a escada).
	for i in 12:
		var t := float(i) / 11.0
		var z := lerpf(z_low + 1.4, c.y + 30.5, t)
		var x := c.x + sin(float(i) * 1.65) * 1.15 + _rng.randf_range(-0.35, 0.35)
		var at := _g(x, z, 0.03)
		var r := _rng.randf_range(0.62, 1.05)
		var slab := Craft.lathe(root, _snow_stone(0.62), [Vector2(0.0, -0.24), Vector2(r, -0.24), Vector2(r, 0.03), Vector2(r - 0.08, 0.09), Vector2(0.0, 0.10)], at, 7)
		slab.basis = Basis(Quaternion(Vector3.UP, WorldTerrain.normal_at(x, z))) * Basis(Vector3.UP, _rng.randf() * TAU)
	Craft.bake(root)


# --- Pátio circular limpo com calçada encaixada e sigilo rúnico ------------------

func _courtyard(c: Vector2, floor_y: float) -> void:
	var root := _part("Courtyard")
	var center_z := c.y + 3.0
	# Passarela sul (da escada até a borda do anel central, sem sobrepor!).
	for k in 3:
		var z := c.y + 10.6 - float(k) * 1.55
		Craft.block(root, _snow_stone(0.45), Vector3(3.6, 0.15, 1.38),
				Vector3(c.x, floor_y + 0.02, z), Vector3(0, _rng.randf_range(-1.2, 1.2), 0), 0.05)
	# Passarela norte (do anel central até o limiar do portão, sem sobrepor!).
	for k in 2:
		var z := c.y - 2.3 - float(k) * 1.55
		Craft.block(root, _snow_stone(0.42), Vector3(3.8, 0.15, 1.38),
				Vector3(c.x, floor_y + 0.02, z), Vector3(0, _rng.randf_range(-1.0, 1.0), 0), 0.05)
	# Disco central rebaixado de pedra ardósia escura sob o sigilo rúnico.
	Craft.lathe(root, SnowKit.mat("#586578", 0.30),
			[Vector2(0.0, -0.10), Vector2(3.55, -0.10), Vector2(3.55, 0.06), Vector2(3.38, 0.10), Vector2(0.0, 0.10)],
			Vector3(c.x, floor_y, center_z), 24)
	# Anel externo de lajes trabalhadas contornando o disco (raio 4.5 m, sem colidir com passarelas).
	var ring_n := 20
	for i in ring_n:
		var a := TAU * float(i) / float(ring_n)
		# Abre folga para as passarelas sul (cos ~ +1) e norte (cos ~ -1).
		if absf(sin(a)) < 0.34:
			continue
		Craft.block(root, _snow_stone(0.65), Vector3(1.28, 0.15, 1.08),
				Vector3(c.x + sin(a) * 4.55, floor_y + 0.03, center_z + cos(a) * 4.55),
				Vector3(0, rad_to_deg(a) + _rng.randf_range(-3.0, 3.0), 0), 0.05)
	# 4 obeliscos baixos de marco nos cantos diagonais do círculo (visual forte, fora do caminho).
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var ox := c.x + sx * 5.65
			var oz := center_z + sz * 4.35
			var tall := 1.55 if sz < 0.0 else 1.25
			Craft.block(root, _snow_stone(0.88), Vector3(0.95, 0.35, 0.95), Vector3(ox, floor_y + 0.14, oz), Vector3(0, sx * sz * 22.0, 0), 0.06)
			Craft.block(root, _snow_stone(0.82), Vector3(0.62, tall, 0.62), Vector3(ox, floor_y + 0.30 + tall * 0.5, oz), Vector3(0, sx * sz * 22.0, 0), 0.07)
			_drift(root, Vector3(ox + sx * 0.35, floor_y + 0.10, oz), Vector3(0.95, 0.30, 0.85))
			Craft.solid(root, Vector3(ox, floor_y + tall * 0.5, oz), Vector3(0.85, tall + 0.3, 0.85))
	Craft.bake(root)


# --- Portão Monumental (gêmeo do Portão do Degelo nas Terras Nevadas) -----------

func _gatehouse(c: Vector2, floor_y: float) -> void:
	var root := _part("Gatehouse")
	var gate_z := c.y - 5.5
	# Dois grandes pilares escalonados em fiadas de pedra antiga com neve no topo.
	for side: float in [-1.0, 1.0]:
		var px := c.x + side * 3.75
		# Base larga do pilar.
		Craft.block(root, _snow_stone(0.9), Vector3(2.8, 0.85, 2.9), Vector3(px, floor_y + 0.38, gate_z), Vector3.ZERO, 0.10)
		# 7 fiadas irregulares subindo em leve afunilamento.
		for row in 7:
			var shrink := float(row) * 0.06
			var w := 2.25 - shrink
			var d := 2.35 - shrink
			Craft.block(root, _snow_stone(0.82), Vector3(w, 0.90, d),
					Vector3(px + _rng.randf_range(-0.04, 0.04), floor_y + 1.15 + float(row) * 0.88, gate_z + _rng.randf_range(-0.04, 0.04)),
					Vector3(0, _rng.randf_range(-2.8, 2.8), 0), 0.11)
		# Capitel saliente e coroa de neve.
		Craft.block(root, _snow_stone(0.95), Vector3(2.55, 0.55, 2.65), Vector3(px, floor_y + 7.25, gate_z), Vector3.ZERO, 0.09)
		_drift(root, Vector3(px, floor_y + 7.62, gate_z), Vector3(1.45, 0.38, 1.45))
		# Contraforte traseiro fundindo o pilar com a encosta da montanha.
		Craft.block(root, _snow_stone(0.92), Vector3(2.2, 4.4, 3.2), Vector3(px + side * 1.1, floor_y + 2.1, gate_z - 1.7), Vector3(0, side * -10.0, 0), 0.14)
		# Acúmulo de neve fofa no pé do pilar.
		_drift(root, Vector3(px + side * 0.65, floor_y + 0.25, gate_z + 1.35), Vector3(2.3, 0.68, 1.85))
		Craft.solid(root, Vector3(px, floor_y + 3.6, gate_z), Vector3(2.4, 7.4, 2.5))

	# Arco duplo em aduelas grossas com capuz de neve (como o Portão do Degelo).
	_snow_voussoirs(root, Vector3(c.x, floor_y + 3.65, gate_z), 2.85, 2.2, 0.0, PI, 0.92)
	_snow_voussoirs(root, Vector3(c.x, floor_y + 3.65, gate_z + 0.15), 3.65, 1.55, 0.18, PI - 0.18, 0.62)
	# Pedra-chave esculpida no topo do arco com neve por cima.
	Craft.block(root, _snow_stone(0.95), Vector3(1.25, 1.45, 2.45), Vector3(c.x, floor_y + 7.15, gate_z + 0.05), Vector3.ZERO, 0.09)
	_drift(root, Vector3(c.x, floor_y + 7.95, gate_z + 0.05), Vector3(1.6, 0.36, 1.2))
	# Banco de neve macio atravessando o fundo do arco (transição para a neve).
	_drift(root, Vector3(c.x, floor_y + 0.18, gate_z - 2.3), Vector3(4.2, 0.55, 2.4))
	Craft.bake(root)


func _snow_voussoirs(root: Node3D, at: Vector3, radius: float, thick: float, from: float, to: float, wide := 0.9) -> void:
	var count := maxi(6, int((to - from) * radius / 0.85))
	for i in count:
		var a := lerpf(from, to, (float(i) + 0.5) / float(count))
		Craft.block(root, _snow_stone(0.9),
				Vector3(wide, (to - from) * (radius + wide * 0.5) / float(count) - 0.04, thick),
				at + Vector3(cos(a), sin(a), 0) * (radius + wide * 0.5),
				Vector3(0, 0, rad_to_deg(a)), 0.09)


# --- Alas laterais em ruína escalonada e colunas quebradas ----------------------

func _ruin_wings(c: Vector2, floor_y: float) -> void:
	var root := _part("RuinWings")
	var gate_z := c.y - 5.5
	for side: float in [-1.0, 1.0]:
		# Muro em ruína que sai dos pilares e abraça o pátio em curva aberta.
		var w1_pos := Vector3(c.x + side * 7.6, floor_y - 0.15, gate_z + 1.8)
		var wall_n := Craft.node(root, w1_pos, side * -0.42)
		for row in 6:
			for col_i in 5:
				var u := (float(col_i) - 2.0) * 1.35
				var max_h := lerpf(4.6, 1.6, clampf((float(col_i) if side > 0.0 else float(4 - col_i)) / 4.0, 0.0, 1.0))
				var y := 0.35 + float(row) * 0.68
				if y > max_h + _rng.randf_range(-0.35, 0.35):
					continue
				Craft.block(wall_n, _snow_stone(0.88), Vector3(1.32, 0.66, 1.25),
						Vector3(u + (0.3 if row % 2 == 1 else 0.0), y, _rng.randf_range(-0.06, 0.06)),
						Vector3(0, _rng.randf_range(-3.0, 3.0), 0), 0.10)
		Craft.solid(wall_n, Vector3(0, 1.8, 0), Vector3(6.8, 3.8, 1.35))
		_drift(wall_n, Vector3(0.0, 0.25, 0.95), Vector3(3.4, 0.58, 1.45))

		# Coluna antiga quebrada + blocos tombados na neve nas laterais do pátio.
		var col_at := Vector3(c.x + side * 9.8, floor_y, c.y + 4.8)
		var col_h := 3.4 if side < 0.0 else 2.5
		Craft.block(root, _snow_stone(0.9), Vector3(1.45, 0.45, 1.45), col_at + Vector3(0, 0.2, 0), Vector3.ZERO, 0.08)
		Craft.lathe(root, _snow_stone(0.84),
				[Vector2(0.58, 0.4), Vector2(0.48, 0.65), Vector2(0.45, col_h - 0.2), Vector2(0.52, col_h), Vector2(0.0, col_h + 0.02)],
				col_at, 14)
		_drift(root, col_at + Vector3(0, col_h + 0.05, 0), Vector3(0.6, 0.22, 0.6))
		_drift(root, col_at + Vector3(side * 0.5, 0.15, 0.4), Vector3(1.4, 0.42, 1.3))
		Craft.solid(root, col_at + Vector3(0, col_h * 0.5, 0), Vector3(1.15, col_h, 1.15))

		# Entulho esculpido meio enterrado na neve.
		Craft.block(root, _snow_stone(0.92), Vector3(1.35, 0.72, 0.95),
				Vector3(c.x + side * 8.4, floor_y + 0.24, c.y + 7.6),
				Vector3(side * 12.0, side * 34.0, -8.0), 0.10)
	Craft.bake(root)


# --- Estandartes de inverno balançando ao vento ----------------------------------

func _banners(c: Vector2, floor_y: float) -> void:
	var root := _part("Banners")
	var gate_z := c.y - 5.5
	var iron := Craft.mat("iron", "#3d4652")
	var mat := ShaderMaterial.new()
	mat.shader = BannerShader
	mat.set_shader_parameter("cloth", Color("#1d4e78"))
	mat.set_shader_parameter("thread", Color("#a9e6ff"))
	for side: float in [-1.0, 1.0]:
		var px := c.x + side * 3.75
		var bar_z := gate_z + 1.35
		# Barra de ferro saindo da frente de cada pilar principal.
		Craft.tube(root, iron, [Vector3(px, floor_y + 5.75, gate_z + 0.95), Vector3(px, floor_y + 5.75, bar_z + 0.12)], 0.06, 6)
		Craft.tube(root, iron, [Vector3(px - 0.78, floor_y + 5.75, bar_z), Vector3(px + 0.78, floor_y + 5.75, bar_z)], 0.055, 6)
		var plane := PlaneMesh.new()
		plane.size = Vector2(1.32, 3.15)
		plane.subdivide_width = 6
		plane.subdivide_depth = 14
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = mat
		mi.position = Vector3(px, floor_y + 4.15, bar_z)
		mi.rotation_degrees.x = 90.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	Craft.bake(root)


# --- Rochas nevadas, gelo facetado e floresta de transição (SnowKit) -------------

func _frost_surroundings(c: Vector2, floor_y: float) -> void:
	var rocks := _part("SnowRocks")
	var rock_mat := SnowKit.mat("#ffffff", 0.92)
	var rock_spots: Array = [
		# Paredão de rochas nevadas emoldurando atrás e nas laterais do portão.
		[-12.2, -7.2, 2.7, 5, 1.35], [12.2, -7.2, 2.7, 5, 1.35],
		[-16.8, -4.5, 2.4, 4, 1.25], [16.8, -4.5, 2.4, 4, 1.25],
		[-14.5, 2.5, 1.9, 4, 1.05], [14.5, 2.5, 1.9, 4, 1.05],
		[-11.8, 9.2, 1.55, 4, 0.95], [11.8, 9.2, 1.55, 4, 0.95],
		[-9.4, 15.2, 1.35, 3, 0.85], [9.4, 15.2, 1.35, 3, 0.85],
		[-7.2, -10.8, 3.1, 5, 1.55], [7.2, -10.8, 3.1, 5, 1.55],
	]
	for s: Array in rock_spots:
		var rx := c.x + float(s[0])
		var rz := c.y + float(s[1])
		var sz := float(s[2])
		var at := _g(rx, rz, -0.2)
		_mesh_at(rocks, SnowKit.rocks(_rng.randi() % 9000, sz, int(s[3]), float(s[4])), rock_mat, at, _rng.randf() * TAU)
		_pillar_col(rocks, at - Vector3(0, 0.4, 0), sz * 0.85, sz * 1.2 * float(s[4]) + 0.5)
	Craft.bake(rocks)

	# Lascas de gelo facetadas com brilho interno saindo dos flancos e da encosta.
	var ice_root := _part("IceShards")
	var ice_mat := SnowKit.mat("#ffffff", 0.65, 1.0, 0.22)
	var ice_spots: Array = [
		[-6.4, -2.6, 2.2, 5, true], [6.4, -2.6, 2.2, 5, true],
		[-10.4, 1.2, 1.85, 5, false], [10.4, 1.2, 1.85, 5, false],
		[-7.4, 10.6, 1.45, 4, true], [7.4, 10.6, 1.45, 4, false],
		[-6.6, 19.6, 1.35, 4, false], [6.6, 19.6, 1.35, 4, false],
	]
	for g: Array in ice_spots:
		var gx := c.x + float(g[0])
		var gz := c.y + float(g[1])
		var sz := float(g[2])
		var at := Vector3(gx, floor_y - 0.1, gz) if absf(float(g[1])) < 10.8 else _g(gx, gz, -0.1)
		_mesh_at(ice_root, SnowKit.shards(_rng.randi() % 9000, sz, int(g[3])), ice_mat, at, _rng.randf() * TAU)
		_pillar_col(ice_root, at - Vector3(0, 0.3, 0), sz * 0.36, sz * 0.85)
		if bool(g[4]):
			_glow(at + Vector3(0, sz * 0.75, 0.3), "#5fd8ff", 1.8, 7.5)
	Craft.bake(ice_root)

	# Bosque nevado abraçando a Passagem (sem tampar a câmera isométrica do sudeste!).
	var trees := _part("FrostWoods")
	var tree_mat := SnowKit.mat("#ffffff", 0.25, 0.0, 0.0, 0.12)
	var bare_mat := SnowKit.mat("#ffffff", 0.9, 0.0, 0.0, 0.06)
	var tree_specs: Array = [
		# Pinheiros carregados de neve atrás e a oeste/leste (fora da linha de visão sudeste).
		["pine", -17.5, -11.5, 1.25], ["pine", -22.5, -4.0, 1.15], ["pine", -19.0, 4.5, 1.05],
		["pine", -15.5, 14.5, 1.0], ["pine", -11.5, 22.0, 0.92],
		["pine", 17.5, -11.5, 1.22], ["pine", 22.0, -5.5, 1.12], ["pine", 19.5, 2.5, 1.0],
		["pine", 15.5, 15.0, 0.92], ["pine", 12.5, 23.5, 0.88],
		# Árvores de geada choronas azul-brancas (assinatura visual do inverno!).
		["frost", -14.2, -1.5, 1.05], ["frost", 14.2, -1.5, 1.05],
		["frost", -11.5, 17.5, 0.90], ["frost", 11.2, 18.0, 0.88],
		# Árvores secas congeladas na borda da transição com a mata da Terra.
		["bare", -8.8, 26.5, 0.95], ["bare", 9.5, 27.5, 0.92], ["bare", -18.5, 19.0, 1.0],
	]
	for t: Array in tree_specs:
		var tx := c.x + float(t[1])
		var tz := c.y + float(t[2])
		var sc := float(t[3])
		var at := _g(tx, tz, -0.15)
		var mesh: Mesh
		var mat: Material = tree_mat
		match str(t[0]):
			"pine":
				mesh = SnowKit.pine(_rng.randi() % 9000, 7.6 * sc, 2.5 * sc, 6)
			"frost":
				mesh = SnowKit.frost_tree(_rng.randi() % 9000, 6.2 * sc)
			_:
				mesh = SnowKit.bare_tree(_rng.randi() % 9000, 5.4 * sc)
				mat = bare_mat
		_mesh_at(trees, mesh, mat, at, _rng.randf() * TAU)
		_pillar_col(trees, at, 0.42 * sc, 3.0)
	Craft.bake(trees)

	# Moitas nevadas e tufos de capim gelado com flores lilases ao longo da chegada.
	var flora := _part("FrostFlora")
	var bush_mat := SnowKit.mat("#ffffff", 0.35, 0.0, 0.0, 0.07)
	var grass_mat := SnowKit.mat("#ffffff", 0.15, 0.0, 0.0, 0.04)
	var bush_mesh := SnowKit.bush(4101)
	var grass_mesh := SnowKit.frost_grass(4102, false)
	var flower_mesh := SnowKit.frost_grass(4103, true)
	for b: Array in [
		[-8.2, 13.5, 1.05], [8.2, 13.5, 1.05], [-6.8, 22.4, 0.95], [6.8, 22.4, 0.95],
		[-12.2, 6.5, 1.1], [12.2, 6.5, 1.1], [-10.8, -0.8, 0.95], [10.8, -0.8, 0.95],
		[-4.5, 27.0, 0.85], [5.4, 26.2, 0.90],
	]:
		_mesh_at(flora, bush_mesh, bush_mat, _g(c.x + float(b[0]), c.y + float(b[1]), -0.05), _rng.randf() * TAU, float(b[2]))
	for i in 44:
		var side := -1.0 if i % 2 == 0 else 1.0
		var gz := c.y + _rng.randf_range(-4.0, 31.0)
		var min_x := 4.4 if gz > c.y + 10.5 else 6.2
		var gx := c.x + side * _rng.randf_range(min_x, 14.5)
		var at := _g(gx, gz, -0.02)
		var mi := _mesh_at(flora, flower_mesh if i % 3 == 0 else grass_mesh, grass_mat, at, _rng.randf() * TAU, _rng.randf_range(0.85, 1.35))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Craft.bake(flora)


# --- Névoa rasteira gelada + queda suave de flocos de neve -----------------------

func _mist_layers(c: Vector2, floor_y: float) -> void:
	for spec: Array in [
		[Vector3(c.x, floor_y + 0.55, c.y - 3.0), Vector2(18.0, 14.0), 0.36],
		[Vector3(c.x, floor_y + 0.35, c.y + 5.5), Vector2(22.0, 16.0), 0.24],
		[Vector3(c.x, 1.95, c.y + 20.0), Vector2(24.0, 16.0), 0.20],
	]:
		var mesh := PlaneMesh.new()
		mesh.size = spec[1]
		var mat := ShaderMaterial.new()
		mat.shader = MistShader
		mat.set_shader_parameter("tone", Color("#a8dcf5"))
		mat.set_shader_parameter("strength", float(spec[2]))
		_fog_mats.append(mat)
		var mi := MeshInstance3D.new()
		mi.name = "FrostMist"
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = spec[0]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _snowfall(c: Vector2, floor_y: float) -> void:
	_flakes = GPUParticles3D.new()
	_flakes.name = "PassSnowfall"
	_flakes.amount = 220
	_flakes.lifetime = 6.5
	_flakes.preprocess = 6.5
	_flakes.position = Vector3(c.x, floor_y + 9.5, c.y + 4.0)
	_flakes.visibility_aabb = AABB(Vector3(-28, -14, -22), Vector3(56, 26, 48))
	_flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 5, 20)
	pm.direction = Vector3(0.35, -1.0, 0.45)
	pm.spread = 16.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 1.8
	pm.gravity = Vector3(0.08, -0.08, 0.10)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.45
	pm.turbulence_noise_scale = 4.5
	pm.turbulence_influence_min = 0.03
	pm.turbulence_influence_max = 0.08
	pm.scale_min = 0.55
	pm.scale_max = 1.25
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.85, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(0.92, 0.97, 1.0, 0.82), Color(0.92, 0.97, 1.0, 0.82), Color(1, 1, 1, 0)])
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	_flakes.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var fm := StandardMaterial3D.new()
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fm.billboard_keep_scale = true
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.vertex_color_use_as_albedo = true
	fm.albedo_color = Color("#eef7ff")
	quad.material = fm
	_flakes.draw_pass_1 = quad
	add_child(_flakes)


# --- Portão interativo: selo dracônico <-> portal de gelo + galhadas + sigilo ---

class NorthPassGate extends Node3D:
	var _sealed_veil: MeshInstance3D
	var _open_veil: MeshInstance3D
	var _sealed_antlers: Node3D
	var _open_antlers: Node3D
	var _inlay_mat: ShaderMaterial
	var _block_shape: CollisionShape3D
	var _light: OmniLight3D
	var _status: Label3D
	var _is_open := false
	var _clock := 0.0
	var _checked := false

	func _ready() -> void:
		add_to_group("interactable")
		add_to_group("north_pass_gate")
		# Barreira sólida enquanto selada (impede atravessar o arco antes de matar o dragão).
		var body := StaticBody3D.new()
		body.name = "SealBlock"
		_block_shape = CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(5.8, 5.8, 1.2)
		_block_shape.shape = box
		_block_shape.position = Vector3(0, 2.9, 0)
		body.add_child(_block_shape)
		add_child(body)

		var quad := QuadMesh.new()
		quad.size = Vector2(5.7, 6.1)

		_sealed_veil = MeshInstance3D.new()
		_sealed_veil.mesh = quad
		_sealed_veil.position = Vector3(0, 3.05, -0.3)
		_sealed_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var seal_mat := ShaderMaterial.new()
		seal_mat.shader = SealShader
		if seal_mat.shader != null:
			seal_mat.set_shader_parameter("tint", Color("#ff5a20"))
			seal_mat.set_shader_parameter("strength", 1.55)
		_sealed_veil.material_override = seal_mat
		add_child(_sealed_veil)

		_open_veil = MeshInstance3D.new()
		_open_veil.mesh = quad
		_open_veil.position = Vector3(0, 3.05, -0.3)
		_open_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var open_mat := ShaderMaterial.new()
		open_mat.shader = SealShader
		if open_mat.shader != null:
			open_mat.set_shader_parameter("tint", Color("#6be0ff"))
			open_mat.set_shader_parameter("strength", 1.15)
		_open_veil.material_override = open_mat
		_open_veil.visible = false
		add_child(_open_veil)

		# Galhadas cristalinas coroando os dois pilares (espelham a Vila Galhada nas Terras Nevadas!).
		_sealed_antlers = _build_antlers(SnowKit.mat("#ff7d40", 0.0, 0.5, 0.95))
		_open_antlers = _build_antlers(SnowKit.mat("#58d4ff", 0.0, 0.65, 1.15))
		_open_antlers.visible = false

		# Sigilo rúnico gravado no disco central do pátio (z = c.y + 3.0 -> local +8.2).
		var inlay_quad := PlaneMesh.new()
		inlay_quad.size = Vector2(6.4, 6.4)
		_inlay_mat = ShaderMaterial.new()
		_inlay_mat.shader = InlayShader
		_inlay_mat.set_shader_parameter("charge", 0.15)
		var inlay := MeshInstance3D.new()
		inlay.mesh = inlay_quad
		inlay.material_override = _inlay_mat
		inlay.position = Vector3(0.0, 0.12, 8.2)
		inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inlay)

		_light = OmniLight3D.new()
		_light.position = Vector3(0, 3.3, 1.5)
		_light.light_color = Color("#ff6a36")
		_light.light_energy = 2.6
		_light.omni_range = 13.0
		_light.distance_fade_enabled = true
		_light.distance_fade_begin = 46.0
		_light.distance_fade_length = 14.0
		add_child(_light)

		_status = Label3D.new()
		_status.position = Vector3(0, 7.6, 0.8)
		_status.font_size = 34
		_status.outline_size = 10
		_status.pixel_size = 0.0085
		_status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_status.visibility_range_end = 44.0
		add_child(_status)
		_apply_visual(false)

	func _build_antlers(mat: Material) -> Node3D:
		var holder := Node3D.new()
		add_child(holder)
		var size := 1.75
		for side: float in [-1.0, 1.0]:
			var n := Craft.node(holder, Vector3(side * 3.75, 7.55, -0.3))
			var main := [Vector3(0.08 * side, 0, 0), Vector3(0.45 * side, 0.35, 0), Vector3(0.72 * side, 0.85, 0.05), Vector3(0.62 * side, 1.45, 0.1)]
			for i in main.size():
				main[i] *= size
			Craft.tube(n, mat, main, [0.095 * size, 0.08 * size, 0.06 * size, 0.014], 6)
			for fork: Array in [[1, Vector3(0.75, 0.35, 0.1), 0.52], [2, Vector3(0.7, 0.75, 0.0), 0.58], [2, Vector3(-0.4, 0.9, 0.1), 0.44], [1, Vector3(-0.2, 1.0, 0.3), 0.36]]:
				var base: Vector3 = main[fork[0]]
				var way: Vector3 = fork[1]
				way = Vector3(way.x * side, way.y, way.z).normalized()
				Craft.tube(n, mat, [base, base + way * size * float(fork[2]) * 0.6, base + (way + Vector3(0, 0.25, 0)) * size * float(fork[2])],
						[0.062 * size, 0.045 * size, 0.012], 5)
		Craft.bake(holder)
		return holder

	func _director() -> Node:
		return get_tree().get_first_node_in_group("director")

	func is_open() -> bool:
		var d := _director()
		if d == null:
			return false
		if bool(d.call("is_north_pass_open")):
			return true
		return multiplayer.has_multiplayer_peer() and bool(d.call("is_gm_account", multiplayer.get_unique_id()))

	func _process(delta: float) -> void:
		_clock -= delta
		if _clock > 0.0:
			return
		_clock = 0.4
		var now := is_open()
		if not _checked or now != _is_open:
			_checked = true
			_apply_visual(now)

	func _apply_visual(open_now: bool) -> void:
		_is_open = open_now
		_sealed_veil.visible = not open_now
		_open_veil.visible = open_now
		_sealed_antlers.visible = not open_now
		_open_antlers.visible = open_now
		if _inlay_mat != null:
			_inlay_mat.set_shader_parameter("charge", 1.0 if open_now else 0.15)
		_block_shape.set_deferred("disabled", open_now)
		_light.light_color = Color("#74e4ff") if open_now else Color("#ff6a36")
		_status.modulate = Color("#9eeeff") if open_now else Color("#ffb27a")
		_status.text = "Aberta · Terras Nevadas / Open · Snowlands" if open_now else "Selada pelo Dragão / Sealed by the Dragon"

	func distance_to(at: Vector3) -> float:
		return Vector2(at.x - global_position.x, at.z - global_position.z).length()

	func interaction_radius() -> float:
		return 4.4

	func interaction_info(player: Node) -> Dictionary:
		var d := _director()
		var peer := int(player.call("peer_id")) if player != null and player.has_method("peer_id") else 0
		if is_open() or (d != null and peer > 0 and bool(d.call("is_gm_account", peer))):
			return {"kind": "north_pass", "priority": 4, "hold": 0.45, "ok": true,
				"text": "Atravessar · Terras Nevadas / Cross · Snowlands"}
		return {"kind": "north_pass", "priority": 3, "hold": 0.45, "ok": true,
			"text": "Examinar Selo · Passagem Gélida / Examine Seal · Frost Pass"}

	@rpc("any_peer", "call_local", "reliable")
	func request_use() -> void:
		if not multiplayer.is_server():
			return
		var d := _director()
		if d == null or not bool(d.call("is_running")):
			return
		var peer := maxi(multiplayer.get_remote_sender_id(), 1)
		var player: Node3D = d.call("player_for_peer", peer)
		if player == null or distance_to(player.global_position) > 6.2:
			return
		if bool(d.call("is_north_pass_open")) or bool(d.call("is_gm_account", peer)):
			get_tree().get_first_node_in_group("fast_travel").call("carry", player, peer, WorldTerrain.SnowMap.arrival())
			d.rpc_id(peer, "_rpc_event", "campaign", "Terras Nevadas / Snowlands")
		else:
			d.rpc_id(peer, "_rpc_event", "warning",
				"O selo arde com fogo dracônico. Derrote o Dragão Vermelho na Baixada do Sul. / The seal burns with dragonfire. Slay the Red Dragon in the South Lowlands.")
