extends "res://scripts/world/far_place.gd"
## Terras Nevadas: chão, lago de gelo, mata, vila de madeira e marcos do Capítulo II.
## Só o cenário, sem monstros nem moradores. O relevo e as posições vêm de snow_map.gd.
## A câmera olha do sudeste: o que importa fica virado para o sul ou para o leste.

const SnowMap = preload("res://scripts/world/snow_map.gd")
const Kit = preload("res://scripts/world/snow_kit.gd")
const Tent = preload("res://scripts/world/tent_model.gd")
const House = preload("res://scripts/world/snow_house.gd")
const Ice = preload("res://scripts/world/snow_ice.gd")
const Frost = preload("res://scripts/world/snow_frost.gd")
const Weather = preload("res://scripts/world/snow_weather.gd")
const Gate = preload("res://scripts/world/snow_gate.gd")
const NightGlow = preload("res://scripts/world/night_lamp.gd")
const AuroraShader = preload("res://shaders/aurora.gdshader")
const BannerShader = preload("res://shaders/waystone_banner.gdshader")
const InlayShader = preload("res://shaders/waystone_inlay.gdshader")
const MistShader = preload("res://shaders/far_mist.gdshader")
const SNOW := "#edf6ff"
const LOGS := ["#8a5a38", "#7a4e30", "#96653f"]
const RUIN_STONES := ["#8d95a3", "#7c8595", "#9ca3ae", "#868e9b"]

var _solid_spots: Array = []     # [lugar, raio]: mata nenhuma nasce em cima
var _aurora_mats: Array = []
var _aurora_lights: Array = []   # [OmniLight3D, energia_dia, energia_noite]
var _mist_mats: Array = []
var _floating_crystals: Array = []   # [Node3D, base_y, fase]
var _snow_clock := 0.0


func _build() -> void:
	add_to_group("night_lights")
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://shaders/snow_ground.gdshader")
	ground.set_shader_parameter("snow_crust", Kit.CRUST)
	SnowMap.build_ground(self, ground)
	await WorldBuild.breathe()
	var deep := preload("res://scripts/world/deep_snow.gd").new()
	deep.name = "DeepSnow"
	add_child(deep)
	await WorldBuild.breathe()
	_cove()
	await WorldBuild.breathe()
	_ice_harbor()
	await WorldBuild.breathe()
	_gate()
	await WorldBuild.breathe()
	_village()
	await WorldBuild.breathe()
	_stag_wall()
	await WorldBuild.breathe()
	_frozen_fall()
	await WorldBuild.breathe()
	_fallen_keep()
	await WorldBuild.breathe()
	_broken_arch()
	await WorldBuild.breathe()
	_lantern_tower()
	await WorldBuild.breathe()
	_ice_peaks()
	await WorldBuild.breathe()
	_buried_cabin()
	await WorldBuild.breathe()
	_aurora_sanctuary()
	await WorldBuild.breathe()
	_scout_camp()
	await WorldBuild.breathe()
	_lake_dressing()
	await WorldBuild.breathe()
	_auroras()
	await WorldBuild.breathe()
	_frost_mists()
	await WorldBuild.breathe()
	_wilds()
	await WorldBuild.breathe()
	Frost.scatter(self)
	preload("res://scripts/world/land_harvest.gd").snow(self, get_tree().get_first_node_in_group("wilds"))
	await WorldBuild.breathe()
	add_child(Weather.new())
	set_night(0.0)


func set_night(amount: float) -> void:
	for m: ShaderMaterial in _aurora_mats:
		m.set_shader_parameter("night", amount)
	for m: ShaderMaterial in _mist_mats:
		m.set_shader_parameter("night", amount)
	for entry: Array in _aurora_lights:
		var l := entry[0] as OmniLight3D
		if is_instance_valid(l):
			l.light_energy = lerpf(float(entry[1]), float(entry[2]), amount)


## A aurora fica vermelha da frase raspada até a conversa com o Rei Baltar (snow_story.gd).
var _warning := 0.0
var _warning_wait := 0.0
var _calm_lights := {}
var _director: Node


func _watch_aurora(delta: float) -> void:
	_warning_wait -= delta
	if _warning_wait > 0.0:
		return
	_warning_wait = 0.1 if _warning > 0.0 and _warning < 1.0 else 0.75
	if _director == null or not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	var director := _director
	if director == null or director.get("quests") == null:
		return
	var stages: Dictionary = director.get("quests").get("side_quest_stage")
	var want := 1.0 if int(stages.get("snow_wall", 0)) >= 3 and int(stages.get("snow_king", 0)) < 3 else 0.0
	if is_equal_approx(want, _warning):
		return
	_warning = move_toward(_warning, want, 0.05)
	_warning_wait = 0.1
	for m: ShaderMaterial in _aurora_mats:
		m.set_shader_parameter("warning", _warning)
	for entry: Array in _aurora_lights:
		var l := entry[0] as OmniLight3D
		if is_instance_valid(l):
			if not _calm_lights.has(l):
				_calm_lights[l] = l.light_color
			l.light_color = (_calm_lights[l] as Color).lerp(Color("#ff3a44"), _warning)


func _process(delta: float) -> void:
	super(delta)
	var cam := get_viewport().get_camera_3d()
	if cam != null and not SnowMap.holds(cam.global_position.z):
		return
	_watch_aurora(delta)
	_snow_clock += delta
	for fc: Array in _floating_crystals:
		var node := fc[0] as Node3D
		if is_instance_valid(node):
			var base_y: float = float(fc[1])
			var ph: float = float(fc[2])
			node.position.y = base_y + sin(_snow_clock * 1.65 + ph) * 0.24
			node.rotation.y = _snow_clock * 0.55 + ph


# --- Apoio ----------------------------------------------------------------------

func _w(x: float, z: float, up := 0.0) -> Vector3:
	return SnowMap.world(Vector2(x, z)) + Vector3(0, up, 0)


func _mesh(root: Node3D, mesh: Mesh, material: Material, at: Vector3, yaw := 0.0, size := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * size
	root.add_child(mi)
	return mi


func _pillar(root: Node3D, at: Vector3, r: float, h: float) -> void:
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


func _rock_at(root: Node3D, x: float, z: float, size: float, count := 4, flat := 1.0) -> void:
	_mesh(root, Kit.rocks(_rng.randi() % 9000, size, count, flat), Kit.mat("#ffffff", 0.9), _w(x, z, -0.15))
	_pillar(root, _w(x, z, -0.5), size * 0.95, size * 1.2 * flat + 0.5)
	_solid_spots.append([Vector2(x, z), size * 1.5])


func _ice_at(root: Node3D, x: float, z: float, size: float, count := 5) -> void:
	_mesh(root, Kit.shards(_rng.randi() % 9000, size, count), Kit.mat("#ffffff", 0.8, 1.0, 0.10), _w(x, z, -0.1))
	_pillar(root, _w(x, z, -0.5), size * 0.40, size * 0.8)
	_solid_spots.append([Vector2(x, z), size * 0.6 + 1.0])


## Monte de neve macio, sem colisão alta.
func _drift(root: Node3D, at: Vector3, size: Vector3) -> void:
	Craft.ball(root, Kit.mat(SNOW), at, 1.0, size)


func _night_light(at: Vector3, reach := 8.0) -> void:
	var lamp := NightGlow.new()
	lamp.omni_range = reach
	lamp.position = at
	lamp.light_energy = 0.0
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 40.0
	lamp.distance_fade_length = 14.0
	lamp.add_to_group("night_lights")
	add_child(lamp)


# --- Chegada (Portão do Degelo) --------------------------------------------------

func _gate() -> void:
	var g := SnowMap.GATE
	var e := SnowMap.ENTRY
	var y := _w(g.x, g.y).y
	var gate_world := Vector3(g.x + SnowMap.CENTER.x, y, g.y + SnowMap.CENTER.y)
	var yaw := PI * 0.25   # +45°: frente (+Z local) encara o sudeste (câmera isométrica!)
	var root := _part("ThawGate")
	var n := Craft.node(root, gate_world, yaw)
	var gate_xf := Transform3D(Basis(Vector3.UP, yaw), gate_world)

	# 1. Portão monumental (gêmeo da Passagem Gélida): dois pilares escalonados de 7 fiadas,
	#    capitéis, contrafortes, coroas de neve e galhadas azuis brilhantes.
	for side: float in [-1.0, 1.0]:
		var px := side * 3.75
		Craft.block(n, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.90), Vector3(2.85, 0.85, 2.95), Vector3(px, 0.38, 0.0), Vector3.ZERO, 0.10)
		for row in 7:
			var shrink := float(row) * 0.06
			var w := 2.28 - shrink
			var d := 2.38 - shrink
			Craft.block(n, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.84), Vector3(w, 0.90, d),
					Vector3(px + _rng.randf_range(-0.04, 0.04), 1.15 + float(row) * 0.88, _rng.randf_range(-0.04, 0.04)),
					Vector3(0, _rng.randf_range(-2.6, 2.6), 0), 0.11)
		Craft.block(n, Kit.mat("#a7adb7", 0.95), Vector3(2.62, 0.55, 2.72), Vector3(px, 7.25, 0.0), Vector3.ZERO, 0.09)
		_drift(n, Vector3(px, 7.64, 0.0), Vector3(1.48, 0.40, 1.48))
		# Contraforte traseiro ancorando o pilar nas rochas nevadas atrás do portão.
		Craft.block(n, Kit.mat(RUIN_STONES[1], 0.92), Vector3(2.25, 4.6, 3.2), Vector3(px + side * 1.1, 2.15, -1.75), Vector3(0, side * -10.0, 0), 0.14)
		_drift(n, Vector3(px + side * 0.68, 0.24, 1.35), Vector3(2.3, 0.66, 1.85))
		Craft.solid(n, Vector3(px, 3.6, 0.0), Vector3(2.45, 7.5, 2.55))
		_antlers(n, Vector3(px, 7.55, 0.0), 1.80, side)
		# Braseiros fortes flanqueando a boca do portão (contraste quente no branco da neve).
		var bx := side * 5.25
		Craft.block(n, Kit.mat(RUIN_STONES[2], 0.85), Vector3(1.45, 0.52, 1.45), Vector3(bx, 0.22, 2.15), Vector3.ZERO, 0.08)
		_torch(root, gate_xf * Vector3(bx, 0.44, 2.15), 2.05)

	# Arco duplo em aduelas com pedra-chave rúnica, capuz de neve e pingentes de gelo.
	_voussoirs_snow(n, Vector3(0, 3.65, 0.0), 2.85, 2.25, 0.0, PI, 0.92)
	_voussoirs_snow(n, Vector3(0, 3.65, 0.16), 3.65, 1.55, 0.18, PI - 0.18, 0.62)
	Craft.block(n, Kit.mat("#a7adb7", 0.95), Vector3(1.28, 1.48, 2.48), Vector3(0, 7.15, 0.06), Vector3.ZERO, 0.09)
	Craft.block(n, Craft.mat("glow", "#6fe6ff", 2.2), Vector3(0.36, 0.56, 0.12), Vector3(0, 7.12, 1.30), Vector3(0, 0, 45), 0.02)
	_drift(n, Vector3(0, 7.98, 0.06), Vector3(1.65, 0.38, 1.25))
	Ice.fringe(n, Vector3(-2.3, 6.2, 1.05), Vector3(2.3, 6.2, 1.05), 0.85, _rng, 0.24)
	_drift(n, Vector3(0, 0.18, -2.35), Vector3(4.4, 0.58, 2.4))

	# 2. Alas laterais em ruína escalonada e colunas partidas abraçando o pátio
	#    (a ala leste é mais curta para deixar a avenida nordeste ampla e aberta).
	for side: float in [-1.0, 1.0]:
		var wing_cols := 5 if side < 0.0 else 4
		var wall_pos := Vector3(side * (7.4 if side < 0.0 else 6.7), -0.15, 1.65 if side < 0.0 else 0.75)
		var wall_n := Craft.node(n, wall_pos, side * (-0.42 if side < 0.0 else -0.22))
		for row in 6:
			for col_i in wing_cols:
				var u := (float(col_i) - (wing_cols - 1) * 0.5) * 1.34
				var frac := clampf((float(col_i) if side > 0.0 else float(wing_cols - 1 - col_i)) / float(wing_cols - 1), 0.0, 1.0)
				var max_h := lerpf(4.6, 1.6, frac)
				var by := 0.35 + float(row) * 0.68
				if by > max_h + _rng.randf_range(-0.32, 0.32):
					continue
				Craft.block(wall_n, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.88), Vector3(1.32, 0.66, 1.25),
						Vector3(u + (0.28 if row % 2 == 1 else 0.0), by, _rng.randf_range(-0.06, 0.06)),
						Vector3(0, _rng.randf_range(-3.0, 3.0), 0), 0.10)
		Craft.solid(wall_n, Vector3(0, 1.8, 0), Vector3(float(wing_cols) * 1.36, 3.8, 1.35))
		_drift(wall_n, Vector3(0.0, 0.24, 0.95), Vector3(3.0, 0.56, 1.35))

	# Coluna partida na lateral sudoeste do pátio + bloco esculpido tombado.
	var col_at := Vector3(-8.8, 0.0, 7.6)
	Craft.block(n, Kit.mat(RUIN_STONES[0], 0.90), Vector3(1.5, 0.45, 1.5), col_at + Vector3(0, 0.2, 0), Vector3.ZERO, 0.08)
	Craft.lathe(n, Kit.mat(RUIN_STONES[2], 0.85), [Vector2(0.58, 0.4), Vector2(0.48, 0.65), Vector2(0.45, 3.3), Vector2(0.52, 3.5), Vector2(0.0, 3.52)], col_at, 14)
	_drift(n, col_at + Vector3(0, 3.56, 0), Vector3(0.62, 0.24, 0.62))
	Craft.solid(n, col_at + Vector3(0, 1.75, 0), Vector3(1.2, 3.5, 1.2))
	Craft.block(n, Kit.mat(RUIN_STONES[1], 0.92), Vector3(1.4, 0.72, 0.95), Vector3(-7.4, 0.24, 10.6), Vector3(-12.0, -32.0, 8.0), 0.10)

	# 3. Pátio circular de chegada (centrado em ENTRY = local z +7.07) + passarelas de lajes.
	var cz := 7.07
	# Passarela do limiar do portão até o disco central.
	for k in 2:
		Craft.block(n, Kit.mat(RUIN_STONES[k % 4], 0.42), Vector3(3.8, 0.14, 1.38),
				Vector3(0.0, 0.02, 1.35 + float(k) * 1.55), Vector3(0, _rng.randf_range(-1.0, 1.0), 0), 0.05)
	# Disco central de pedra ardósia escura sob o sigilo rúnico (rente ao chão para manter pegadas de neve).
	Craft.lathe(n, Kit.mat("#546278", 0.28),
			[Vector2(0.0, -0.10), Vector2(3.60, -0.10), Vector2(3.60, 0.05), Vector2(3.42, 0.09), Vector2(0.0, 0.09)],
			Vector3(0.0, 0.0, cz), 24)
	# Anel externo de lajes trabalhadas (abre folga para o portão em -Z e para a avenida em +X).
	var ring_n := 20
	for i in ring_n:
		var a := TAU * float(i) / float(ring_n)
		var dir_x := sin(a)
		var dir_z := cos(a)
		if dir_z < -0.78 or dir_x > 0.78:
			continue
		Craft.block(n, Kit.mat(RUIN_STONES[i % 4], 0.62), Vector3(1.28, 0.14, 1.08),
				Vector3(dir_x * 4.65, 0.03, cz + dir_z * 4.65),
				Vector3(0, rad_to_deg(a) + _rng.randf_range(-2.5, 2.5), 0), 0.05)
	# 4 obeliscos baixos com faixas rúnicas ciano nos cantos diagonais do pátio.
	var rune_mat := Kit.mat("#62e4ff", 0.0, 0.8, 1.25)
	for ob: Array in [[-5.6, cz - 3.6, 1.65], [5.4, cz - 3.9, 1.55], [-5.4, cz + 4.3, 1.30], [5.0, cz + 4.4, 1.35]]:
		var ox: float = float(ob[0])
		var oz: float = float(ob[1])
		var oh: float = float(ob[2])
		var ob_n := Craft.node(n, Vector3(ox, 0.0, oz), atan2(-ox, cz - oz))
		Craft.block(ob_n, Kit.mat(RUIN_STONES[0], 0.88), Vector3(0.98, 0.35, 0.98), Vector3(0, 0.14, 0), Vector3.ZERO, 0.06)
		Craft.block(ob_n, Kit.mat(RUIN_STONES[2], 0.82), Vector3(0.64, oh, 0.64), Vector3(0, 0.30 + oh * 0.5, 0), Vector3.ZERO, 0.07)
		Craft.block(ob_n, rune_mat, Vector3(0.14, oh * 0.55, 0.08), Vector3(0, 0.30 + oh * 0.52, 0.33), Vector3.ZERO, 0.015)
		_drift(ob_n, Vector3(0.25, 0.09, -0.25), Vector3(0.9, 0.28, 0.85))
		Craft.solid(ob_n, Vector3(0, oh * 0.5, 0), Vector3(0.9, oh + 0.3, 0.9))

	# 4. Avenida pavimentada saindo para nordeste (+X local) rumo à trilha principal das Terras Nevadas.
	for k in 5:
		var sx := 4.8 + float(k) * 1.65
		Craft.block(n, Kit.mat(RUIN_STONES[k % 4], 0.50), Vector3(1.38, 0.13, 3.2 - float(k) * 0.16),
				Vector3(sx, 0.02, cz + sin(float(k) * 0.7) * 0.22), Vector3(0, _rng.randf_range(-2.5, 2.5), 0), 0.05)
	# Lajes soltas nevadas guiando da boca da avenida até a curva norte da trilha.
	for step_p: Array in [[13.0, cz - 0.8, 0.95], [14.6, cz - 2.1, 0.88], [15.8, cz - 3.9, 0.82], [16.4, cz - 6.0, 0.78]]:
		var wp := gate_xf * Vector3(float(step_p[0]), 0.02, float(step_p[1]))
		var r := float(step_p[2])
		var slab := Craft.lathe(root, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.62),
				[Vector2(0.0, -0.18), Vector2(r, -0.18), Vector2(r, 0.02), Vector2(r - 0.08, 0.07), Vector2(0.0, 0.08)],
				Vector3(wp.x, SnowMap.height_at(wp.x, wp.z), wp.z), 7)
		slab.rotation.y = _rng.randf() * TAU
	# Dois braseiros altos + dois totens de galhada emoldurando a saída da avenida para o mundo.
	for sz_side: float in [-1.0, 1.0]:
		var bz := cz + sz_side * 3.25
		Craft.block(n, Kit.mat(RUIN_STONES[1], 0.85), Vector3(1.35, 0.45, 1.35), Vector3(7.6, 0.20, bz), Vector3.ZERO, 0.07)
		_torch(root, gate_xf * Vector3(7.6, 0.40, bz), 1.75)
		var tot_w := gate_xf * Vector3(10.8, 0.0, cz + sz_side * 3.7)
		_totem(root, tot_w.x - SnowMap.CENTER.x, tot_w.z - SnowMap.CENTER.y)

	# 5. Estandartes de inverno balançando ao vento nos dois pilares frontais (gêmeos da Passagem Gélida).
	var iron := Craft.mat("iron", "#3d4652")
	var banner_mat := ShaderMaterial.new()
	banner_mat.shader = BannerShader
	banner_mat.set_shader_parameter("cloth", Color("#1d4e78"))
	banner_mat.set_shader_parameter("thread", Color("#a9e6ff"))
	for side: float in [-1.0, 1.0]:
		var px := side * 3.75
		var bar_z := 1.40
		Craft.tube(n, iron, [Vector3(px, 5.80, 0.95), Vector3(px, 5.80, bar_z + 0.12)], 0.06, 6)
		Craft.tube(n, iron, [Vector3(px - 0.78, 5.80, bar_z), Vector3(px + 0.78, 5.80, bar_z)], 0.055, 6)
		var plane := PlaneMesh.new()
		plane.size = Vector2(1.32, 3.15)
		plane.subdivide_width = 6
		plane.subdivide_depth = 14
		var bm := MeshInstance3D.new()
		bm.mesh = plane
		bm.material_override = banner_mat
		bm.position = gate_xf * Vector3(px, 4.18, bar_z)
		bm.rotation = Vector3(PI * 0.5, yaw, 0.0)
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bm)

	Craft.bake(root)

	# 6. Portal interativo (véu duplo, sigilo rúnico, fagulhas, luz e subtítulo).
	var gate := Gate.new()
	gate.name = "SnowGate"
	gate.position = gate_world
	gate.rotation.y = yaw
	add_child(gate)
	_title(gate_xf * Vector3(0, 8.65, 1.45), "Portão do Degelo / Thaw Gate")

	# 7. Rochas nevadas, agulhas de gelo luminosas e moldura de árvores atrás (N/NO/O),
	#    mantendo o primeiro plano sudeste 100% livre para a câmera.
	var frame := _part("GateSurroundings")
	var rock_mat := Kit.mat("#ffffff", 0.92)
	var ice_mat := Kit.mat("#ffffff", 0.55, 1.0, 0.24)
	for r_spec: Array in [
		[-11.8, -4.8, 2.8, 5, 1.45], [11.2, -5.2, 2.6, 5, 1.35],
		[-6.8, -8.5, 3.1, 5, 1.60], [6.4, -8.8, 3.0, 5, 1.55],
		[-14.6, 2.2, 2.1, 4, 1.15], [-12.0, 9.6, 1.6, 4, 0.95],
	]:
		var wp := gate_xf * Vector3(float(r_spec[0]), -0.2, float(r_spec[1]))
		var sz := float(r_spec[2])
		_mesh(frame, Kit.rocks(_rng.randi() % 9000, sz, int(r_spec[3]), float(r_spec[4])), rock_mat, Vector3(wp.x, SnowMap.height_at(wp.x, wp.z) - 0.2, wp.z), _rng.randf() * TAU)
		_pillar(frame, Vector3(wp.x, SnowMap.height_at(wp.x, wp.z) - 0.5, wp.z), sz * 0.85, sz * 1.2 * float(r_spec[4]) + 0.5)

	for i_spec: Array in [
		[-6.2, -1.8, 2.7, 5, true], [6.0, -2.0, 2.6, 5, true],
		[-9.6, 3.2, 2.0, 5, false], [9.4, -0.5, 2.1, 5, true],
		[-7.8, 12.2, 1.5, 4, false], [1.2, -6.5, 3.4, 6, false],
	]:
		var wp := gate_xf * Vector3(float(i_spec[0]), -0.1, float(i_spec[1]))
		var sz := float(i_spec[2])
		var at := Vector3(wp.x, SnowMap.height_at(wp.x, wp.z) - 0.1, wp.z)
		_mesh(frame, Kit.shards(_rng.randi() % 9000, sz, int(i_spec[3])), ice_mat, at, _rng.randf() * TAU)
		_pillar(frame, at - Vector3(0, 0.4, 0), sz * 0.36, sz * 0.85)
		if bool(i_spec[4]):
			_glow(at + Vector3(0, sz * 0.8, 0.3), "#5fd8ff", 2.0, 8.5)

	# Árvores selecionadas somente ao fundo (noroeste e flancos distantes), nunca na frente da câmera.
	var tree_mat := Kit.mat("#ffffff", 0.22, 0.0, 0.0, 0.09)
	for t_spec: Array in [
		["frost", -12.8, -1.6, 1.05], ["frost", 12.5, -3.4, 1.00],
		["pine", -16.8, -7.8, 1.22], ["pine", -8.5, -13.5, 1.28],
		["pine", 2.5, -14.2, 1.25], ["pine", 14.5, -10.5, 1.15],
		["pine", -17.5, 5.5, 1.05],
	]:
		var wp := gate_xf * Vector3(float(t_spec[1]), 0.0, float(t_spec[2]))
		var sc := float(t_spec[3])
		var at := Vector3(wp.x, SnowMap.height_at(wp.x, wp.z) - 0.12, wp.z)
		var mesh: Mesh = Kit.frost_tree(_rng.randi() % 9000, 6.4 * sc) if str(t_spec[0]) == "frost" else Kit.pine(_rng.randi() % 9000, 7.8 * sc, 2.5 * sc, 6)
		_mesh(frame, mesh, tree_mat, at, _rng.randf() * TAU)
		_pillar(frame, at, 0.42 * sc, 3.0)
	Craft.bake(frame)

	# 8. Cortina suave de aurora coroando o arco e névoa gelada rasteira no limiar,
	#    tornando a entrada reconhecível de longe tanto de dia quanto à noite.
	var aurora_root := _part("GateAurora")
	_aurora_curtain(aurora_root, [
		gate_xf * Vector3(-11.0, 1.8, -2.2),
		gate_xf * Vector3(-4.0, 2.5, -3.6),
		gate_xf * Vector3(4.0, 2.5, -3.6),
		gate_xf * Vector3(11.0, 1.8, -2.2),
	], 9.0, 1.25, 2.4, Color("#14f5b4"), Color("#38d6ff"), Color("#9454ff"))
	var al := _glow(gate_xf * Vector3(0, 8.2, -1.5), "#54e6ff", 2.0, 24.0)
	_aurora_lights.append([al, 1.6, 4.0])

	for m_spec: Array in [
		[gate_xf * Vector3(0.0, 0.48, 2.4), Vector2(16.0, 12.0), 0.32],
		[gate_xf * Vector3(2.2, 0.36, cz), Vector2(18.0, 14.0), 0.20],
	]:
		var m_plane := PlaneMesh.new()
		m_plane.size = m_spec[1] as Vector2
		var m_mat := ShaderMaterial.new()
		m_mat.shader = MistShader
		m_mat.set_shader_parameter("tone", Color("#a8e2ff"))
		m_mat.set_shader_parameter("strength", float(m_spec[2]))
		_mist_mats.append(m_mat)
		var mi := _mesh(self, m_plane, m_mat, m_spec[0] as Vector3, yaw)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 140.0

	# Reserva toda a clareira do portão, pátio de chegada e cone sudeste da câmera contra a mata aleatória.
	_solid_spots.append([g, 20.0])
	_solid_spots.append([e, 18.0])
	_solid_spots.append([e + Vector2(8.0, 7.0), 14.0])


func _voussoirs_snow(root: Node3D, at: Vector3, radius: float, thick: float, from: float, to: float, wide := 0.9) -> void:
	var count := maxi(5, int((to - from) * radius / 0.95))
	for i in count:
		var a := lerpf(from, to, (i + 0.5) / count)
		Craft.block(root, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.9), Vector3(wide, (to - from) * (radius + wide * 0.5) / count - 0.04, thick), at + Vector3(cos(a), sin(a), 0) * (radius + wide * 0.5), Vector3(0, 0, rad_to_deg(a)), 0.09)


## Galhada azul que brilha: a marca da vila. `side` 0 faz as duas metades.
func _antlers(root: Node3D, at: Vector3, size: float, side := 0.0, yaw := 0.0) -> void:
	var n := Craft.node(root, at, yaw)
	var blue := Kit.mat("#58d4ff", 0.0, 0.6, 0.9)
	for s: float in ([-1.0, 1.0] if side == 0.0 else [side]):
		var main := [Vector3(0.08 * s, 0, 0), Vector3(0.45 * s, 0.35, 0), Vector3(0.72 * s, 0.85, 0.05), Vector3(0.62 * s, 1.45, 0.1)]
		for i in main.size():
			main[i] *= size
		Craft.tube(n, blue, main, [0.09 * size, 0.08 * size, 0.06 * size, 0.012], 6)
		for fork: Array in [[1, Vector3(0.75, 0.35, 0.1), 0.5], [2, Vector3(0.7, 0.75, 0.0), 0.55], [2, Vector3(-0.4, 0.9, 0.1), 0.42], [1, Vector3(-0.2, 1.0, 0.3), 0.34]]:
			var base: Vector3 = main[fork[0]]
			var way: Vector3 = fork[1]
			way = Vector3(way.x * s, way.y, way.z).normalized()
			Craft.tube(n, blue, [base, base + way * size * float(fork[2]) * 0.6, base + (way + Vector3(0, 0.25, 0)) * size * float(fork[2])], [0.06 * size, 0.045 * size, 0.01], 5)


# --- Vila Galhada ------------------------------------------------------------------

func _village() -> void:
	var c := SnowMap.VILLAGE
	_cabin(c.x - 11.0, c.y - 11.0, 0.55, 8.4, 6.0, 3.0, true)
	_cabin(c.x - 21.0, c.y + 6.0, 1.05, 5.6, 4.8, 2.6)
	_cabin(c.x + 15.0, c.y - 14.0, 0.25, 5.8, 4.8, 2.6)
	_cabin(c.x - 12.5, c.y + 18.0, 0.95, 5.4, 4.6, 2.5)
	_cabin(c.x + 3.0, c.y + 22.5, 0.35, 5.2, 4.6, 2.5)
	_perches()
	var root := _part("Square")
	# Praça pavimentada em lajes concêntricas (estilo vila alpina).
	for ring: Array in [[3.4, 12, 0.92], [5.8, 18, 1.02], [8.3, 24, 1.08]]:
		var rad: float = float(ring[0])
		var count: int = int(ring[1])
		var sz: float = float(ring[2])
		for i in count:
			var a := TAU * (i + _rng.randf_range(-0.12, 0.12)) / count
			var sp := Vector2(c.x + cos(a) * rad, c.y + sin(a) * rad)
			var slab := Craft.lathe(root, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.22), [Vector2(0, -0.14), Vector2(sz, -0.14), Vector2(sz, 0.035), Vector2(sz * 0.90, 0.065), Vector2(0, 0.07)], _w(sp.x, sp.y), 6)
			slab.scale = Vector3(_rng.randf_range(0.85, 1.18), 1.0, _rng.randf_range(0.75, 1.08))
			slab.rotation.y = a + _rng.randf_range(-0.3, 0.3)
	# Fogueira da praça, bancos de tronco e lenha.
	var fire := _w(c.x, c.y)
	for i in 11:
		var a := TAU * i / 11.0
		Craft.block(root, Kit.mat("#7f8896", 0.5), Vector3(0.52, 0.4, 0.42), fire + Vector3(cos(a) * 1.15, 0.14, sin(a) * 1.15), Vector3(0, -rad_to_deg(a), 0), 0.1)
	Craft.lathe(root, Kit.mat("#3a3230", 0.0), [Vector2(0, 0.06), Vector2(1.0, 0.06), Vector2(1.0, -0.1)], fire, 14)
	for i in 5:
		var a := TAU * i / 5.0
		Craft.tube(root, Kit.mat(LOGS[1], 0.0), [fire + Vector3(cos(a) * 0.75, 0.12, sin(a) * 0.75), fire + Vector3(-cos(a) * 0.1, 0.85, -sin(a) * 0.1)], 0.1, 6)
	_fire(fire + Vector3(0, 0.2, 0), 1.25)
	_glow(fire + Vector3(0, 1.5, 0), "#ffab4a", 3.2, 13.0)
	Craft.solid(root, fire + Vector3(0, 0.5, 0), Vector3(1.9, 1.0, 1.9))
	for a: float in [2.5, 3.7, 5.2]:
		var at := _w(c.x + cos(a) * 3.6, c.y + sin(a) * 3.6)
		var along := Vector3(-sin(a), 0, cos(a)) * 1.15
		_log_bench(root, at, along, 0.3)
	# Fonte circular da praça cercada por mini-pinheiros nevados.
	var fpos := _w(c.x - 10.5, c.y + 6.5)
	Craft.lathe(root, Kit.mat("#8f98a8", 0.55), [Vector2(1.85, -0.2), Vector2(2.25, -0.2), Vector2(2.25, 0.52), Vector2(1.85, 0.52), Vector2(1.85, 0.12), Vector2(0.0, 0.12)], fpos, 18)
	Craft.lathe(root, Kit.mat("#44d4ec", 0.0, 0.9, 0.42), [Vector2(0.0, 0.36), Vector2(1.82, 0.36)], fpos, 18)
	Craft.lathe(root, Kit.mat("#7a8494", 0.5), [Vector2(0.0, 0.2), Vector2(0.58, 0.2), Vector2(0.42, 1.35), Vector2(0.68, 1.52), Vector2(0.28, 1.68), Vector2(0.0, 1.72)], fpos, 10)
	_antlers(root, fpos + Vector3(0, 1.72, 0), 0.72, 0.0, 0.55)
	Craft.solid(root, fpos + Vector3(0, 0.6, 0), Vector3(4.3, 1.3, 4.3))
	_glow(fpos + Vector3(0, 1.9, 0), "#6fe4ff", 1.8, 9.5)
	for i in 4:
		var a := PI * 0.25 + TAU * i / 4.0
		var mp := Vector2(c.x - 10.5 + cos(a) * 3.1, c.y + 6.5 + sin(a) * 3.1)
		_mesh(root, Kit.pine(910 + i, 2.35, 0.88, 5), Kit.mat("#ffffff", 0.28), _w(mp.x, mp.y, -0.05), a)
	# Barracas de mercado de inverno na borda da praça.
	_market_stall(root, c.x + 8.5, c.y - 3.5, -0.75, "#9c3030")
	_market_stall(root, SnowMap.POTIONS.x, SnowMap.POTIONS.y, SnowMap.POTIONS.z, "#2f6b8a", "potions")
	_smithy_snow(SnowMap.SMITHY)
	for x: float in [-1.0, 1.0]:      # neve no toldo do posto do baú
		var over := Craft.node(root, _w(SnowMap.CHEST.x, SnowMap.CHEST.y), SnowMap.CHEST.z)
		_drift(over, Vector3(x * 0.85, 2.93, -0.78), Vector3(0.95, 0.13, 0.3))
	# Entrada: totens com a galhada.
	for t: Array in [[-55.5, 27.5], [-61.5, 40.5], [-88.0, 3.0], [-79.0, 25.8]]:
		_totem(root, t[0], t[1])
	var posts: Array = [[-66.0, 14.5], [-80.0, 28.5], [-64.0, 34.5], [-90.5, 23.0]]
	for p: Array in posts:
		var at := _w(p[0], p[1])
		Craft.lamp_post(root, at, _w(c.x, c.y))
		_drift(root, at, Vector3(0.6, 0.2, 0.6))
		_night_light(at + Vector3(0, 3.1, 0), 9.5)
	# Cordões de bandeirinhas alpinas entre os postes da praça.
	var bunting := ["#b93a32", "#e4b24a", "#45b5d6", "#e8e2d0"]
	_pennants(root, _w(-66.0, 14.5, 3.45), _w(-80.0, 28.5, 3.45), bunting, 0.85)
	_pennants(root, _w(-80.0, 28.5, 3.45), _w(-64.0, 34.5, 3.45), bunting, 0.75)
	_pennants(root, _w(-66.0, 14.5, 3.45), _w(-64.0, 34.5, 3.45), bunting, 0.95)
	for b: Array in [[-76.6, 14.6], [-75.6, 14.2], [-89.4, 32.4], [-54.0, 12.2]]:
		Craft.barrel(root, _w(b[0], b[1]))
		_drift(root, _w(b[0], b[1], 0.94), Vector3(0.36, 0.12, 0.36))
	_woodpile(root, -66.0, 9.0, 0.3)
	_woodpile(root, -90.5, 36.0, 1.1)
	_sled(root, -59.6, 25.2, 0.7)
	_sled(root, -75.0, 7.0, 2.2)
	for i in 14:
		var a := _rng.randf() * TAU
		_drift(root, _w(c.x + cos(a) * _rng.randf_range(14, 24), c.y + sin(a) * _rng.randf_range(14, 24), -0.12), Vector3(_rng.randf_range(1.2, 2.6), _rng.randf_range(0.25, 0.55), _rng.randf_range(1.0, 2.0)))
	Craft.bake(root)
	_solid_spots.append([c, 21.0])
	_title(_w(c.x, c.y, 5.0), "Vila Galhada / Antler Village")


## Casa de toras com telhado carregado de neve. Frente em +Z local; `yaw` vira para a câmera.
func _cabin(x: float, z: float, yaw: float, w: float, d: float, wall: float, hall := false, sunk := 0.0) -> Node3D:
	var root := _part("Cabin")
	var n := Craft.node(root, _w(x, z, -sunk), yaw)
	if sunk > 0.0:
		n.rotation.z = 0.06      # a soterrada cede para um lado, com a colisão junto
	# Enfeites têm sorteio próprio: `_rng` é o do mapa e precisa andar igual.
	var own := RandomNumberGenerator.new()
	own.seed = int(absf(x) * 131.0 + absf(z) * 17.0) + 9
	var paint: String = House.PAINTS[own.randi() % 4]
	var r := 0.17
	var rows := int(wall / (r * 1.85))
	var top := rows * r * 1.85
	House.Stonework.masonry(n, Vector3(w + 0.62, 0.72, d + 0.62), Vector3(0, -0.45, 0), own, House.stones(), 0.36, false, Kit.mat("#4c5563", 0.2))
	var tones: Array = []
	for i in rows:
		tones.append(Kit.mat(LOGS[_rng.randi() % 3], 0.25))
	House.walls(n, w, d, 0.3, r, tones, own)
	# Telhado de duas águas, cumeeira ao longo de X.
	var pitch := deg_to_rad(40.0)
	var eave := 0.75
	var rise := d * 0.5 * tan(pitch)
	var y0 := 0.3 + top
	for s: float in [-1.0, 1.0]:
		House.gable(n, s * w * 0.5, y0, d, rise, s, "#b98a5c" if sunk <= 0.0 else "#9c6b43")
	var half := d * 0.5 + eave
	var crest := y0 + rise + 0.16
	var hat := Craft.node(n, Vector3(0, crest, 0))
	House.timber(hat, w + 1.5, half, pitch, own)
	# Neve de espessura desigual; onde escorregou, as tabuinhas aparecem.
	var parts := maxi(3, int(w / 1.7))
	var reach: Array = [[], []]
	var thick: Array = [[], []]
	for side in 2:
		for i in parts:
			reach[side].append(remap(_rng.randf_range(0.90, 1.0), 0.90, 1.0, 0.76, 1.0))
			thick[side].append(_rng.randf_range(0.30, 0.42) * (0.9 if sunk <= 0.0 else 1.15))
	House.blanket(hat, w + 1.34, half, pitch, reach, thick, own.randf() * TAU)
	# Pingentes nos dois beirais.
	for s: float in [-1.0, 1.0]:
		var lip := Vector3(0, crest - half * tan(pitch) - 0.20, s * (half - 0.02))
		Ice.fringe(n, lip - Vector3(w * 0.5 + 0.6, 0, 0), lip + Vector3(w * 0.5 + 0.6, 0, 0), 0.62, _rng, 0.19)
	# Cumeeira cruzada nas pontas, como chifres.
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			var from := Vector3(s * (w * 0.5 + 0.80), crest - 0.55, -t * 0.55)
			Craft.tube(n, Kit.mat(LOGS[2], 0.4), [from, from + Vector3(0, 0.75, t * 0.85), from + Vector3(0, 1.25, t * 1.15), from + Vector3(0, 1.5, t * 1.12)], [0.11, 0.10, 0.07, 0.03], 7)
	var front := d * 0.5 + r
	House.door(n, Vector3(0, 0.30, front), 1.0, 1.86, paint)
	House.window(n, Vector3(-w * 0.32, 1.62, front), 0.0, 0.72, 0.78, paint)
	House.window(n, Vector3(w * 0.32, 1.62, front), 0.0, 0.72, 0.78, paint)
	House.window(n, Vector3(w * 0.5 + r, 1.62, 0), PI * 0.5, 0.86, 0.82, paint)
	House.dormer(n, -w * (0.30 if hall else 0.0) + (0.0 if hall else own.randf_range(0.2, 0.9)), crest, d * 0.5 * 0.94, pitch, paint, own)
	# Chaminé de pedra com fumaça.
	var flue := Vector3(-w * 0.28, 0, -d * 0.2)
	var twist: Array = []
	for i in 4:
		twist.append(_rng.randf_range(-4, 4))
	House.chimney(n, flue + Vector3(0, y0 + rise * 0.30, 0), 0.86, rise * 0.15 + 2.2, twist, own)
	if sunk <= 0.0:
		var smoke := Craft._puffs(n, flue + Vector3(0, y0 + rise * 0.45 + 2.7, 0), Color(0.86, 0.90, 0.95, 0.34), 10, 0.30, 0.8, 4.5)
		smoke.visibility_range_end = 60.0
		_night_light(n.global_transform * Vector3(0, 2.0, front + 1.6))
	if hall:
		# Alpendre de duas águas virado para a praça, com a galhada na frente.
		var far := front + 2.35
		var low := deg_to_rad(34.0)
		var peak := y0 + 1.42
		var from := (crest - peak) / tan(pitch) - 0.3
		var porch := Craft.node(n, Vector3(0, peak, (from + far) * 0.5), PI * 0.5)
		House.timber(porch, far - from, 2.25, low, own, 3)
		House.blanket(porch, far - from - 0.1, 2.25, low, [[0.95, 0.82, 0.98], [0.98, 0.86, 0.94]], [[0.26, 0.34, 0.28], [0.28, 0.32, 0.26]], 1.7)
		var beam := peak - 1.7 * tan(low) - 0.28
		for s: float in [-1.0, 1.0]:
			House.timber_log(n, Kit.mat(LOGS[0]), Vector3(s * 1.7, 0.1, front + 1.7), Vector3(s * 1.7, beam, front + 1.7), 0.2, [false, false])
			Craft.lathe(n, House.stones()[1], [Vector2(0.0, -0.3), Vector2(0.38, -0.3), Vector2(0.34, 0.24), Vector2(0.0, 0.28)], Vector3(s * 1.7, 0, front + 1.7), 8)
			House.timber_log(n, Kit.mat(LOGS[1]), Vector3(s * 1.7, beam, front), Vector3(s * 1.7, beam, front + 2.15), 0.15, [false, true])
			Craft.tube(n, Kit.mat(LOGS[1]), [Vector3(s * 1.7, beam - 0.75, front + 1.7), Vector3(s * 1.0, beam, front + 1.7)], 0.08, 6)
			Craft.solid(n, Vector3(s * 1.7, 1.2, front + 1.7), Vector3(0.4, 2.4, 0.4))
		House.timber_log(n, Kit.mat(LOGS[1]), Vector3(-2.05, beam + 0.05, front + 1.7), Vector3(2.05, beam + 0.05, front + 1.7), 0.17)
		Craft.tube(n, Kit.mat(LOGS[1]), [Vector3(0, beam, front + 1.7), Vector3(0, peak - 0.2, front + 1.7)], 0.12, 7)
		_antlers(n, Vector3(0, beam + 0.12, far + 0.16), 1.05)
		var tur := Vector3(w * 0.5 + 0.55, 0.0, d * 0.26)
		House.turret(n, tur, 1.42, y0 + 1.7, own)
		House.window(n, tur + Vector3(sin(0.35), 0, cos(0.35)) * 1.40 + Vector3(0, y0 + 0.5, 0), 0.35, 0.5, 0.9, paint, false)
		Craft.solid(n, tur + Vector3(0, (y0 + 1.8) * 0.5, 0), Vector3(2.8, y0 + 1.8, 2.8))
	for i in 5:
		var a := TAU * (i + _rng.randf()) / 5.0
		var spot := Vector3(cos(a) * w * 0.62, 0.05, sin(a) * d * 0.66)
		if absf(spot.x) < 1.5 and spot.z > 0.0:
			continue
		_drift(n, spot, Vector3(_rng.randf_range(0.9, 1.6), _rng.randf_range(0.35, 0.7), _rng.randf_range(0.7, 1.1)))
	Craft.solid(n, Vector3(0, y0 * 0.5, 0), Vector3(w + 0.5, y0, d + 0.5))
	Craft.solid(n, Vector3(0, y0 + rise * 0.4, 0), Vector3(w + 0.5, rise * 0.8, d * 0.6))
	Craft.bake(root)
	_solid_spots.append([Vector2(x, z), maxf(w, d) * 0.5 + 3.0])
	return root


## Casinhas em plataformas de estaca, coladas no paredão (só vista, como na referência).
func _perches() -> void:
	var root := _part("Perches")
	for spot: Array in [[-113.0, 17.0, 6.5, 0.9], [-90.3, -19.3, 5.2, 0.6]]:
		var at := _w(spot[0], spot[1])
		var y := at.y + float(spot[2])
		var n := Craft.node(root, Vector3(at.x, y, at.z), spot[3])
		for i in 9:
			Craft.block(n, Kit.mat(LOGS[_rng.randi() % 3], 0.45), Vector3(0.74, 0.16, 5.6), Vector3(-3.1 + i * 0.78, 0, 0), Vector3(0, _rng.randf_range(-0.8, 0.8), 0), 0.03)
		for px: float in [-2.9, 0.0, 2.9]:
			for pz: float in [-2.2, 2.4]:
				Craft.tube(n, Kit.mat(LOGS[1], 0.1), [Vector3(px, 0, pz), Vector3(px * 1.05, -9.5, pz * 1.05)], 0.17, 7)
			Craft.tube(n, Kit.mat(LOGS[1], 0.1), [Vector3(px, -0.4, 2.4), Vector3(px, -3.2, -2.2)], 0.1, 6)
		for i in 5:
			Craft.tube(n, Kit.mat(LOGS[0]), [Vector3(-3.3 + i * 1.65, 0, 2.6), Vector3(-3.3 + i * 1.65, 0.95, 2.6)], 0.08, 6)
		Craft.tube(n, Kit.mat(LOGS[2]), [Vector3(-3.4, 0.9, 2.6), Vector3(3.4, 0.9, 2.6)], 0.08, 6)
		# Casinha no mesmo feitio das casas da praça, em ponto menor.
		var own := RandomNumberGenerator.new()
		own.seed = int(absf(spot[0]) * 10.0)
		var hut := Craft.node(n, Vector3(0, 0.08, -0.7))
		House.walls(hut, 3.5, 2.7, 0.0, 0.15, range(8).map(func(i: int) -> Material: return Kit.mat(LOGS[(i * 2) % 3], 0.15)), own)
		var slope := deg_to_rad(40.0)
		for s: float in [-1.0, 1.0]:
			House.gable(hut, s * 1.75, 2.25, 2.7, 1.35 * tan(slope), s, "#b98a5c")
		var hat := Craft.node(hut, Vector3(0, 2.25 + 1.35 * tan(slope) + 0.14, 0))
		House.timber(hat, 4.5, 1.85, slope, own, 3)
		House.blanket(hat, 4.4, 1.85, slope, [[0.95, 0.8, 1.0], [0.84, 1.0, 0.9]], [[0.26, 0.34, 0.28], [0.3, 0.27, 0.34]], float(spot[2]))
		House.door(hut, Vector3(-0.75, 0.0, 1.5), 0.85, 1.7, House.PAINTS[1])
		House.window(hut, Vector3(0.85, 1.25, 1.5), 0.0, 0.66, 0.66, House.PAINTS[1])
		House.chimney(hut, Vector3(-1.0, 2.7, -0.5), 0.6, 1.5, [2.0, -3.0], own)
	Craft.bake(root)


func _totem(root: Node3D, x: float, z: float) -> void:
	var at := _w(x, z)
	var n := Craft.node(root, at, 0.7)
	Craft.tube(n, Kit.mat(LOGS[1], 0.3), [Vector3(0, -0.3, 0), Vector3(0, 2.5, 0)], [0.26, 0.2], 8)
	for y: float in [0.8, 1.5]:
		Craft.tube(n, Kit.mat("#3f8fc8", 0.0), [Vector3(0, y, 0), Vector3(0, y + 0.18, 0)], 0.27, 9)
	# Cabeça de cervo talhada.
	Craft.block(n, Kit.mat("#a87a4e", 0.6), Vector3(0.46, 0.6, 0.5), Vector3(0, 2.75, 0.06), Vector3(-8, 0, 0), 0.12)
	Craft.block(n, Kit.mat("#a87a4e", 0.4), Vector3(0.28, 0.3, 0.5), Vector3(0, 2.6, 0.42), Vector3(12, 0, 0), 0.09)
	_antlers(n, Vector3(0, 3.0, 0), 0.8)
	_drift(n, Vector3.ZERO, Vector3(0.75, 0.3, 0.75))
	Craft.solid(root, at + Vector3(0, 1.3, 0), Vector3(0.6, 2.6, 0.6))


func _woodpile(root: Node3D, x: float, z: float, yaw: float) -> void:
	var n := Craft.node(root, _w(x, z), yaw)
	for row in 4:
		for i in 6 - row:
			Craft.tube(n, Kit.mat(LOGS[_rng.randi() % 3], 0.2), [Vector3((i - (5 - row) * 0.5) * 0.34, 0.17 + row * 0.29, -0.6), Vector3((i - (5 - row) * 0.5) * 0.34, 0.17 + row * 0.29, 0.6)], 0.165, 7)
	for k: float in [-0.36, 0.02, 0.38]:      # neve sobre as toras de cima, sem virar um prato
		_drift(n, Vector3(k, 1.17, 0.04 * k), Vector3(0.24, 0.09, 0.56))
	Craft.solid(n, Vector3(0, 0.6, 0), Vector3(2.1, 1.2, 1.2))


## Trenó de carga: patins curvos que se enrolam na frente, leito côncavo, encosto forrado de
## pele, carga amarrada sob a lona e lampião. Frente em +Z.
func _sled(root: Node3D, x: float, z: float, yaw: float) -> void:
	var n := Craft.node(root, _w(x, z), yaw)
	var red := Kit.mat("#8e2f2a", 0.12)
	var wood := Kit.mat("#7a4e30", 0.08)
	var pale := Kit.mat("#a87a4e", 0.18)
	var iron := Craft.mat("iron", "#3c4048")
	var rope := Craft.mat("cloth", "#d2bd8c")
	for s: float in [-0.52, 0.52]:
		# Patim com a voluta da frente e o calço de ferro embaixo.
		var runner := [Vector3(s, 0.16, -1.45), Vector3(s, 0.09, -1.1), Vector3(s, 0.08, 0.0), Vector3(s, 0.09, 0.95), Vector3(s, 0.2, 1.38), Vector3(s, 0.46, 1.66),
			Vector3(s, 0.78, 1.7), Vector3(s, 0.98, 1.5), Vector3(s, 0.95, 1.28), Vector3(s, 0.8, 1.24), Vector3(s, 0.76, 1.38)]
		Craft.tube(n, red, runner, [0.05, 0.062, 0.065, 0.065, 0.062, 0.058, 0.054, 0.05, 0.044, 0.036, 0.02], 8)
		Craft.tube(n, iron, [Vector3(s, 0.1, -1.44), Vector3(s, 0.03, -1.08), Vector3(s, 0.02, 0.0), Vector3(s, 0.03, 0.96), Vector3(s, 0.14, 1.42)], 0.034, 6)
		for pz: float in [-0.95, -0.1, 0.75]:
			Craft.tube(n, wood, [Vector3(s, 0.1, pz - 0.1), Vector3(s * 0.94, 0.28, pz), Vector3(s * 0.9, 0.46, pz)], [0.04, 0.036, 0.045], 6)
			Craft.ball(n, iron, Vector3(s * 0.94, 0.46, pz), 0.05)
		# Lateral: corrimão que sobe para o encosto, com balaústres.
		var rail := [Vector3(s * 1.0, 0.55, 1.12), Vector3(s * 1.08, 0.76, 0.7), Vector3(s * 1.1, 0.82, 0.0), Vector3(s * 1.1, 0.96, -0.7), Vector3(s * 1.04, 1.28, -1.16)]
		Craft.tube(n, red, rail, [0.03, 0.04, 0.042, 0.042, 0.036], 7)
		for k in 6:
			var bz := 0.72 - k * 0.33
			Craft.tube(n, wood, [Vector3(s * 0.94, 0.5, bz), Vector3(s * 1.08, 0.8 + maxf(-bz - 0.3, 0.0) * 0.2, bz)], 0.022, 5)
	for pz: float in [-0.95, -0.1, 0.75]:
		Craft.tube(n, wood, [Vector3(-0.5, 0.44, pz), Vector3(0.5, 0.44, pz)], 0.045, 6)
	Craft.tube(n, wood, [Vector3(-0.52, 0.5, 1.68), Vector3(0.0, 0.56, 1.74), Vector3(0.52, 0.5, 1.68)], 0.035, 6)
	# Leito de ripas, um pouco cavado no meio.
	for i in 6:
		var sx := -0.4 + i * 0.16
		Craft.block(n, pale if i % 2 else Kit.mat(LOGS[2], 0.18), Vector3(0.145, 0.05, 2.1), Vector3(sx, 0.49 + sx * sx * 0.25, -0.05), Vector3(0, 0, sx * 28.0), 0.015)
	# Encosto de tábuas e a pele jogada por cima.
	for i in 5:
		var bx := -0.4 + i * 0.2
		Craft.block(n, pale if i % 2 else wood, Vector3(0.17, 0.78 + 0.1 * cos(bx * 3.2), 0.05), Vector3(bx, 0.92, -1.14), Vector3(-12, 0, 0), 0.02)
	Craft.tube(n, red, [Vector3(-0.54, 1.28, -1.2), Vector3(0.0, 1.42, -1.24), Vector3(0.54, 1.28, -1.2)], 0.045, 7)
	var fur: Array = []
	for i in 8:
		var t := i / 7.0
		var line: Array = []
		for k in 9:
			var f := (k - 4) / 4.0
			var fold := 0.02 * sin(k * 2.1 + i)
			line.append(Vector3(f * (0.42 + 0.03 * sin(i * 2.0)), lerpf(1.42, 0.6, minf(t * 1.6, 1.0)) - f * f * 0.03 + fold, -1.26 + 0.12 * t + maxf(t - 0.5, 0.0) * 1.0))
		line.reverse()
		fur.append(line)
	Craft.cloth(n, Craft.mat("cloth", "#8c7259"), fur)
	# Carga: volume coberto de lona, cordas em X, saco, rolo de pele e lenha.
	var tarp: Array = []
	for i in 9:
		var a := PI * i / 8.0
		var line: Array = []
		for k in 8:
			var f := k / 7.0
			var bulge := 0.82 + 0.18 * sin(PI * f) + 0.035 * sin(k * 2.7 + i * 1.3)
			line.append(Vector3(-cos(a) * 0.42 * bulge, 0.54 + pow(sin(a), 0.6) * 0.42 * bulge, lerpf(-0.42, 0.62, f)))
		tarp.append(line)
	Craft.cloth(n, Craft.mat("cloth", "#8a6a45"), tarp)
	for cap_z: float in [-0.4, 0.6]:
		Craft.ball(n, Craft.mat("cloth", "#7b5d3c"), Vector3(0, 0.68, cap_z), 0.34, Vector3(1.0, 0.7, 0.3))
	for f: float in [-0.12, 0.34]:
		var tie: Array = []
		for i in 9:
			var a := PI * i / 8.0
			tie.append(Vector3(-cos(a) * 0.45, 0.55 + pow(sin(a), 0.6) * 0.455, f + 0.06 * cos(a)))
		Craft.tube(n, rope, tie, 0.018, 5)
	Craft.tube(n, Craft.mat("cloth", "#b9a58a"), [Vector3(-0.4, 0.66, 0.9), Vector3(0.4, 0.66, 0.9)], 0.15, 10)
	for rx: float in [-0.22, 0.22]:
		Craft.tube(n, rope, Craft.circle_points(Vector3(0, 0, 0), 0.158, 0.0, TAU, 12).map(func(c: Vector3) -> Vector3: return Vector3(rx, 0.66 + c.x, 0.9 + c.z)), 0.014, 4)
	# Corda de puxar largada na neve e lampião no gancho.
	Craft.tube(n, rope, [Vector3(-0.5, 0.42, 1.62), Vector3(-0.3, 0.12, 2.1), Vector3(0.1, 0.04, 2.45), Vector3(0.42, 0.05, 2.15), Vector3(0.5, 0.42, 1.62)], 0.02, 5)
	Craft.tube(n, iron, [Vector3(0.56, 1.25, -1.18), Vector3(0.72, 1.36, -1.16), Vector3(0.78, 1.22, -1.14)], 0.014, 5)
	Craft.lathe(n, iron, [Vector2(0.0, 0.0), Vector2(0.07, 0.01), Vector2(0.07, 0.03), Vector2(0.0, 0.03)], Vector3(0.78, 0.98, -1.14), 8)
	Craft.lathe(n, Craft.mat("glow", "#ffc45e", 1.8), [Vector2(0.0, 0.03), Vector2(0.052, 0.04), Vector2(0.056, 0.13), Vector2(0.0, 0.16)], Vector3(0.78, 0.98, -1.14), 8)
	Craft.lathe(n, iron, [Vector2(0.085, 0.14), Vector2(0.03, 0.22), Vector2(0.0, 0.24)], Vector3(0.78, 0.98, -1.14), 8)
	_drift(n, Vector3(0, -0.02, -0.2), Vector3(0.95, 0.1, 1.5))
	Craft.solid(n, Vector3(0, 0.5, 0.1), Vector3(1.25, 1.0, 3.0))


## Banco de meio tronco sobre dois calços, com os topos claros da madeira cortada.
func _log_bench(root: Node3D, at: Vector3, along: Vector3, size: float) -> void:
	var dir := along.normalized()
	var half := along.length()
	var n := Craft.node(root, at, atan2(dir.x, dir.z))
	Craft.tube(n, Kit.mat(LOGS[0], 0.0), [Vector3(0, 0.36, -half), Vector3(0, 0.38, -half * 0.3), Vector3(0, 0.35, half * 0.4), Vector3(0, 0.36, half)], [size, size * 0.95, size * 0.98, size * 0.92], 10)
	for s: float in [-1.0, 1.0]:
		for ring: Array in [[0.93, "#c99a63", 0.012], [0.6, "#a97645", 0.02], [0.5, "#d3a870", 0.026], [0.16, "#8d5d36", 0.032]]:
			var face := Craft.lathe(n, Kit.mat(ring[1], 0.0), [Vector2(size * float(ring[0]), 0.0), Vector2(0.0, 0.004)], Vector3(0, 0.36, s * (half + float(ring[2]))), 12)
			face.rotation.x = s * PI * 0.5
		var prop := Vector3(0, 0.1, s * half * 0.62)
		Craft.tube(n, Kit.mat(LOGS[1], 0.1), [prop + Vector3(-size * 1.25, 0, 0), prop + Vector3(size * 1.25, 0, 0)], 0.13, 7)
	Craft.tube(n, Kit.mat(LOGS[1], 0.1), [Vector3(size * 0.6, 0.5, half * 0.35), Vector3(size * 1.15, 0.72, half * 0.42)], [0.06, 0.045], 6)
	_drift(n, Vector3(-size * 0.25, 0.36 + size * 0.86, -half * 0.45), Vector3(size * 0.6, 0.05, half * 0.4))


## Barraca de mercado alpino com toldo listrado nevado, caixotes e lampião quente.
## Ferraria do Borin: a mesma oficina aberta da vila, com o telhado carregado de neve.
func _smithy_snow(place: Vector3) -> void:
	var n := Craft.smithy(self, _w(place.x, place.y), place.z)
	for i in 7:
		var x := -1.95 + i * 0.65
		if absf(x + 0.85) < 0.42:      # em volta da chaminé a neve derrete
			continue
		_drift(n, Vector3(x, 3.17, -1.72), Vector3(0.52, 0.13, 0.5))
		_drift(n, Vector3(x + 0.2, 2.88, -0.92), Vector3(0.42, 0.1, 0.32 + 0.06 * (i % 3)))
	Craft.bake(n)


func _market_stall(root: Node3D, x: float, z: float, yaw: float, stripe: String, goods := "snow") -> void:
	var n := Craft.node(root, _w(x, z), yaw)
	# A armação é a mesma das bancas da vila, um pouco maior.
	var frame := Craft.stall(n, Vector3.ZERO, 0.0, stripe, goods)
	if goods == "snow":
		Craft.block(frame, Kit.mat("#8f6c47", 0.2), Vector3(0.65, 0.45, 0.55), Vector3(-0.8, 1.17, 0.12), Vector3(0, 12, 0), 0.04)
		Craft.sack(frame, Vector3(0.75, 0.945, 0.15))
	Craft.barrel(n, Vector3(1.95, 0.0, 0.35), 0.85)
	# Neve acumulada no fundo do toldo, uma capa só de espessura irregular.
	var cap := Craft.node(frame, Vector3(0, 2.83, -0.6))
	cap.scale = Vector3(1.0, 0.5, 1.9)
	var line: Array = []
	var radii := [0.05, 0.17, 0.2, 0.15, 0.21, 0.16, 0.19, 0.05]
	for i in radii.size():
		line.append(Vector3(-1.58 + i * 3.16 / (radii.size() - 1), -0.04 if i == 0 or i == radii.size() - 1 else 0.0, 0.02 * (i % 2)))
	Craft.tube(cap, Kit.mat(SNOW), line, radii, 10)
	_night_light(n.global_transform * Vector3(-1.1, 1.9, 1.2), 7.5)
	Craft.bake(n)


# --- Paredão do Cervo ---------------------------------------------------------------

func _stag_wall() -> void:
	var m := SnowMap.MURAL
	var root := _part("StagWall")
	var n := Craft.node(root, _w(m.x, m.y, -0.5), PI * 0.25)
	# Menor que a altura do quadro da câmera, e deitado para trás: dá para ver o cervo inteiro.
	n.scale = Vector3(0.78, 0.60, 0.78)
	var face := Craft.node(n, Vector3(0, 0, 1.1))     # à frente do relevo, que atravessava as lascas
	face.rotation.x = -0.24
	# Lâmina de gelo de borda quebrada, com UV em metros.
	var line: Array[Vector2] = [Vector2(-13.5, 0), Vector2(-13.0, 9.0), Vector2(-11.2, 13.6), Vector2(-7.5, 16.0), Vector2(-3.0, 17.4), Vector2(2.0, 16.6), Vector2(6.5, 17.8), Vector2(10.4, 14.2), Vector2(12.6, 8.8), Vector2(13.4, 0)]
	var ice := ShaderMaterial.new()
	ice.shader = preload("res://shaders/stag_wall.gdshader")
	var wall := MeshInstance3D.new()
	wall.mesh = Ice.cliff(line, 5150)
	wall.material_override = ice
	face.add_child(wall)
	# O cervo, em pinceladas de luz (metros, x para a direita, y para cima).
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color(0.62, 1.55, 2.1)
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pen := SurfaceTool.new()
	pen.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strokes: Array = [
		[[Vector2(5.6, 5.9), Vector2(3.2, 6.7), Vector2(0.2, 6.6), Vector2(-2.4, 7.2), Vector2(-3.8, 8.6), Vector2(-4.6, 10.3)], [0.35, 0.95, 1.05, 1.0, 0.62, 0.42]],   # dorso e pescoço
		[[Vector2(5.4, 5.7), Vector2(2.4, 5.4), Vector2(-0.8, 5.6), Vector2(-2.6, 6.6)], [0.3, 0.6, 0.6, 0.4]],
		[[Vector2(-4.0, 10.4), Vector2(-5.2, 10.3), Vector2(-6.5, 9.5)], [0.5, 0.5, 0.2]],                 # focinho
		[[Vector2(-3.9, 10.5), Vector2(-3.0, 11.0), Vector2(-2.3, 10.9)], [0.3, 0.24, 0.05]],                # orelha
		[[Vector2(-4.5, 10.6), Vector2(-5.5, 12.0), Vector2(-5.6, 13.6), Vector2(-4.7, 15.0)], [0.26, 0.24, 0.2, 0.05]],
		[[Vector2(-5.5, 12.0), Vector2(-7.0, 12.6), Vector2(-7.9, 13.8)], [0.2, 0.17, 0.04]],
		[[Vector2(-5.6, 13.4), Vector2(-6.6, 14.2), Vector2(-6.8, 15.2)], [0.18, 0.14, 0.04]],
		[[Vector2(-4.1, 10.7), Vector2(-3.0, 12.2), Vector2(-1.6, 13.0), Vector2(-0.9, 14.6)], [0.26, 0.24, 0.2, 0.05]],
		[[Vector2(-3.0, 12.2), Vector2(-3.4, 13.4), Vector2(-3.0, 14.5)], [0.18, 0.15, 0.04]],
		[[Vector2(-1.6, 13.0), Vector2(-0.2, 13.0), Vector2(0.9, 13.8)], [0.18, 0.15, 0.04]],
		[[Vector2(-2.0, 6.4), Vector2(-3.6, 4.7), Vector2(-3.0, 2.9), Vector2(-3.9, 1.5)], [0.46, 0.32, 0.22, 0.14]],   # patas
		[[Vector2(-1.2, 6.0), Vector2(-1.6, 4.0), Vector2(-0.9, 2.2), Vector2(-1.3, 1.1)], [0.42, 0.28, 0.2, 0.13]],
		[[Vector2(4.3, 6.2), Vector2(4.7, 4.4), Vector2(6.1, 3.2), Vector2(5.8, 1.4)], [0.62, 0.36, 0.22, 0.13]],
		[[Vector2(3.2, 6.0), Vector2(3.0, 4.2), Vector2(4.0, 2.8), Vector2(3.4, 1.2)], [0.5, 0.3, 0.2, 0.12]],
		[[Vector2(5.7, 6.3), Vector2(6.6, 6.9), Vector2(6.9, 6.2)], [0.3, 0.22, 0.04]],
		[[Vector2(-10.0, 3.2), Vector2(-9.2, 4.6), Vector2(-7.8, 5.0), Vector2(-7.0, 4.0), Vector2(-7.8, 3.1), Vector2(-8.6, 3.6)], [0.05, 0.16, 0.18, 0.16, 0.12, 0.04]],   # vento
		[[Vector2(8.2, 10.6), Vector2(9.2, 11.8), Vector2(10.4, 11.4), Vector2(10.2, 10.3), Vector2(9.3, 10.4)], [0.05, 0.16, 0.17, 0.13, 0.04]],
	]
	for stroke: Array in strokes:
		_brush(pen, stroke[0], stroke[1])
	var stag := MeshInstance3D.new()
	stag.name = "Stag"
	stag.mesh = pen.commit()
	stag.material_override = ink
	stag.position = Vector3(0.8, 0.5, 0.10)
	stag.scale = Vector3(0.95, 0.72, 1.0)
	stag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.add_child(stag)
	# Entalhes por cima da luz: olho, espiral do ombro, costelas e crina.
	var carve := SurfaceTool.new()
	carve.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stroke: Array in [
		[[Vector2(-5.05, 10.28), Vector2(-4.85, 10.34), Vector2(-4.65, 10.26)], [0.02, 0.10, 0.02]],
		[[Vector2(-1.2, 6.0), Vector2(-2.1, 6.5), Vector2(-1.9, 7.3), Vector2(-1.0, 7.3), Vector2(-0.8, 6.7), Vector2(-1.3, 6.5)], [0.02, 0.09, 0.10, 0.09, 0.07, 0.02]],
		[[Vector2(0.4, 7.3), Vector2(0.7, 6.4), Vector2(0.4, 5.5)], [0.02, 0.08, 0.02]],
		[[Vector2(1.2, 7.3), Vector2(1.5, 6.4), Vector2(1.2, 5.4)], [0.02, 0.08, 0.02]],
		[[Vector2(2.0, 7.1), Vector2(2.3, 6.3), Vector2(2.0, 5.5)], [0.02, 0.07, 0.02]],
		[[Vector2(3.4, 6.0), Vector2(3.6, 6.8), Vector2(4.5, 6.6), Vector2(4.4, 5.9), Vector2(3.9, 6.1)], [0.02, 0.08, 0.09, 0.07, 0.02]],
		[[Vector2(-3.4, 9.7), Vector2(-3.0, 8.9), Vector2(-3.4, 8.2)], [0.02, 0.09, 0.02]],
		[[Vector2(-2.7, 8.7), Vector2(-2.3, 8.0), Vector2(-2.7, 7.3)], [0.02, 0.09, 0.02]],
	]:
		_brush(carve, stroke[0], stroke[1])
	var groove := StandardMaterial3D.new()
	groove.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	groove.albedo_color = Color("#0a4f9c")
	groove.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cuts := MeshInstance3D.new()
	cuts.mesh = carve.commit()
	cuts.material_override = groove
	cuts.position = stag.position + Vector3(0, 0, 0.03)
	cuts.scale = stag.scale
	cuts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.add_child(cuts)
	# Halo do desenho, pingentes no alto e gelo empilhado no pé da parede.
	var halo := SurfaceTool.new()
	halo.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stroke: Array in strokes:
		var fat: Array = []
		for w: float in stroke[1]:
			fat.append(w + 0.20)
		_brush(halo, stroke[0], fat)
	var haze := StandardMaterial3D.new()
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	haze.albedo_color = Color(0.10, 0.55, 0.95, 0.30)
	haze.cull_mode = BaseMaterial3D.CULL_DISABLED
	var aura := MeshInstance3D.new()
	aura.mesh = halo.commit()
	aura.material_override = haze
	aura.position = stag.position - Vector3(0, 0, 0.04)
	aura.scale = stag.scale
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.add_child(aura)
	for i in range(1, line.size() - 2):
		Ice.fringe(face, Vector3(line[i].x, line[i].y - 0.5, 0.25), Vector3(line[i + 1].x, line[i + 1].y - 0.5, 0.25), 2.4, _rng, 0.34)
	var pile := Kit.start()
	for i in 15:
		var x := lerpf(-12.6, 12.6, i / 14.0) + _rng.randf_range(-0.4, 0.4)
		var tall := _rng.randf_range(0.7, 1.5) + absf(x) * 0.17
		Kit.shard(pile, Vector3(x, 0, _rng.randf_range(1.4, 2.0)), tall * 0.24, tall, Vector3(_rng.randf_range(-0.3, 0.3), 0, 0.4) * tall, _rng)
		if i % 2 == 0:
			Kit.collar(pile, Vector3(x, 0.2, 1.8), 0.9, 0.5, _rng, 1.8)
	_mesh(n, Kit.done(pile), Kit.mat("#ffffff", 0.5, 1.0, 0.12), Vector3.ZERO)
	Craft.solid(n, Vector3(0, 8, -1.45), Vector3(27, 17, 5.1))
	# Colunas de rocha abraçando o gelo.
	var st2 := Kit.start()
	for s: Array in [[-15.0, -0.5, 3.0, 16.0], [-18.6, 1.0, 3.0, 11.5], [-13.2, 1.9, 1.4, 5.0], [-21.6, 2.6, 2.4, 6.5], [15.0, -0.5, 3.0, 18.0], [18.6, 1.0, 2.8, 12.5], [13.2, 1.8, 1.3, 4.2], [21.5, 2.4, 2.3, 7.0], [-9.0, -11.6, 4.4, 18.6], [-1.0, -12.6, 5.0, 20.5], [8.0, -11.8, 4.4, 19.6]]:
		Kit.prism(st2, Vector3(s[0], 0, s[1]), s[2], s[3], _rng, Color("#4c5f7c"), Color("#9aa3ae"), 0.8, 6, 0.8)
		Craft.solid(n, Vector3(s[0], float(s[3]) * 0.5, s[1]), Vector3(float(s[2]) * 1.7, s[3], float(s[2]) * 1.7))
	_mesh(n, Kit.done(st2), Kit.mat("#ffffff", 0.9), Vector3.ZERO)
	Craft.bake(root)
	var front := Vector3(1, 0, 1).normalized()
	for u: float in [-6.0, 6.0]:
		_glow(_w(m.x, m.y) + front * 4.0 + Vector3(front.z, 0, -front.x) * u + Vector3(0, 4.0, 0), "#4fc4ff", 2.6, 13.0)
	# Pedras de oferenda na frente.
	var offer := _part("StagStones")
	for i in 5:
		var u := (i - 2) * 2.6
		var at := Vector2(m.x, m.y) + Vector2(front.x, front.z) * (6.4 - absf(i - 2) * 0.7) + Vector2(front.z, -front.x) * u
		# Pedra rúnica torta, com o risco aceso virado para quem chega.
		var tall := 1.25 + (2 - absi(i - 2)) * 0.45
		var stone := Craft.node(offer, _w(at.x, at.y), PI * 0.25 + _rng.randf_range(-0.15, 0.15))
		stone.rotation.z = _rng.randf_range(-0.10, 0.10)
		var cut := Kit.start()
		Kit.prism(cut, Vector3.ZERO, 0.52, tall, _rng, Color("#3d4f6b"), Color("#8296b2"), 0.20, 5, 0.72)
		Kit.collar(cut, Vector3.ZERO, 0.6, 0.22, _rng, 1.7)
		_mesh(stone, Kit.done(cut), Kit.mat("#ffffff", 0.9), Vector3.ZERO)
		var rune := Kit.mat("#6fe6ff", 0.0, 0.0, 1.5)
		Craft.tube(stone, rune, [Vector3(0, tall * 0.28, 0.53), Vector3(0, tall * 0.80, 0.47)], 0.030, 4)
		for k in 2 + i % 2:
			var y := tall * (0.42 + k * 0.15)
			Craft.tube(stone, rune, [Vector3(0, y, 0.53), Vector3(0.17 if (i + k) % 2 == 0 else -0.17, y + 0.15, 0.49)], 0.026, 4)
		Craft.solid(offer, _w(at.x, at.y, 0.4), Vector3(0.9, 0.9, 0.9))
	Craft.bake(offer)
	_title(_w(m.x + 5.0, m.y + 5.0, 4.0), "Paredão do Cervo / Stag Wall")
	_solid_spots.append([m, 19.0])


## Pincelada: fita lisa de largura variável no plano XY.
func _brush(st: SurfaceTool, points: Array, widths: Array) -> void:
	var left: Array = []
	var right: Array = []
	var steps := (points.size() - 1) * 7
	for i in steps + 1:
		var t := float(i) / 7.0
		var k := mini(int(t), points.size() - 2)
		var u := t - k
		var p0: Vector2 = points[maxi(k - 1, 0)]
		var p1: Vector2 = points[k]
		var p2: Vector2 = points[k + 1]
		var p3: Vector2 = points[mini(k + 2, points.size() - 1)]
		var at := p1.cubic_interpolate(p2, p0, p3, u)
		var dir := (p1.cubic_interpolate(p2, p0, p3, minf(u + 0.02, 1.0)) - p1.cubic_interpolate(p2, p0, p3, maxf(u - 0.02, 0.0))).normalized()
		var half := dir.orthogonal() * lerpf(widths[k], widths[k + 1], u)
		left.append(at - half)
		right.append(at + half)
	for i in steps:
		for p: Vector2 in [left[i], right[i], left[i + 1], right[i], right[i + 1], left[i + 1]]:
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(Vector3(p.x, p.y, 0))


# --- Cachoeira congelada ------------------------------------------------------------

func _frozen_fall() -> void:
	var root := _part("FrozenFall")
	var base := _w(-4, -70)
	_mesh(root, Ice.waterfall(_rng), Kit.mat("#ffffff", 0.45, 1.0, 0.12), base)
	for i in 3:
		Craft.solid(root, base + Vector3(0, 4.0, -3.2 - i), Vector3(14.0, 8.6, 1.4))
	for s: Array in [[-13.0, -71.0, 2.9], [5.8, -72.0, 2.7], [-17.0, -68.0, 1.6], [10.0, -69.5, 1.5]]:
		_rock_at(root, s[0], s[1], s[2], 4, 1.4)
	_glow(base + Vector3(0, 2.6, 2.5), "#63cfff", 1.6, 11.0)
	Craft.bake(root)
	_solid_spots.append([Vector2(-4, -74), 9.0])


# --- Forte Caído ------------------------------------------------------------------------

## Posto de guarda que o gelo tomou: muros escuros rasgados por lanças, estacas e covas.
func _fallen_keep() -> void:
	var c := SnowMap.CASTLE
	var root := _part("FallenKeep")
	var at := _w(c.x, c.y)
	var dark := ["#565e6e", "#4a5262", "#626a79", "#505868"]
	# Torreão quadrado, comido de um lado.
	for row in 11:
		for side in 4:
			for k in 4:
				var u := (k - 1.5) * 1.5 + (0.35 if row % 2 == 0 else -0.35)
				var spot := Vector3(u, 0, 3.0).rotated(Vector3.UP, side * PI * 0.5)
				# A quina sudeste ruiu: a altura cai na direção dela.
				var left := 11.0 - clampf((spot.x + spot.z) * 1.5 + 2.0, 0.0, 9.0) + sin(u * 3.1 + side) * 0.7
				if row > left or (side == 0 and row < 4 and absf(u) < 0.95):
					continue
				Craft.block(root, Kit.mat(dark[_rng.randi() % 4], 0.8), Vector3(1.52, 0.72, 1.0), at + spot + Vector3(0, 0.25 + row * 0.7, 0), Vector3(_rng.randf_range(-1.5, 1.5), side * 90.0 + _rng.randf_range(-2.5, 2.5), 0), 0.09)
	for box: Array in [[Vector3(-3, 3.4, 0), Vector3(1.2, 7, 7)], [Vector3(0, 3.4, -3), Vector3(7, 7, 1.2)], [Vector3(3, 1.2, 0), Vector3(1.2, 2.4, 7)], [Vector3(-2.1, 1.6, 3), Vector3(2.4, 3.2, 1.2)], [Vector3(2.1, 1.0, 3), Vector3(2.4, 2.0, 1.2)]]:
		Craft.solid(root, at + box[0], box[1])
	# Vigas queimadas do piso que caiu.
	for v: Array in [[Vector3(-2.6, 4.6, -2.4), Vector3(1.4, 0.3, 1.0)], [Vector3(-2.7, 4.7, 0.2), Vector3(0.2, 0.2, 2.0)], [Vector3(0.6, 4.9, -2.7), Vector3(2.4, 1.8, 0.4)]]:
		Craft.tube(root, Kit.mat("#2f2a2b", 0.6), [at + v[0], at + v[1]], 0.17, 6)
	# Lanças de gelo que atravessaram o forte.
	var st := Kit.start()
	for i: Array in [[-1.2, -0.6, 0.95, 9.6, 1.9, 1.3], [0.8, -1.7, 0.7, 7.0, 2.2, 0.3], [-3.9, 1.8, 0.75, 6.4, -1.9, 1.2], [3.7, -3.2, 0.9, 7.6, 2.4, -0.8], [0.4, 0.9, 0.45, 3.4, 1.0, 1.1], [-4.4, -3.0, 0.7, 5.4, -1.9, -0.7]]:
		Kit.shard(st, at + Vector3(i[0], 0, i[1]), i[2], i[3], Vector3(i[4], 0, i[5]), _rng, false)
		_pillar(root, at + Vector3(i[0], 0, i[1]), float(i[2]), 3.0)
	_mesh(root, Kit.done(st), Kit.mat("#ffffff", 0.35, 1.0, 0.14), Vector3.ZERO)
	_glow(at + Vector3(1.6, 2.4, 2.6), "#4aa6e8", 1.8, 10.0)
	# Muro externo em pedaços.
	for run: Array in [[Vector2(c.x - 14, c.y + 6), Vector2(c.x - 13, c.y - 10)], [Vector2(c.x - 12, c.y - 11), Vector2(c.x + 9, c.y - 12.5)]]:
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var steps := int(a.distance_to(b) / 1.5)
		var yaw := -atan2(b.y - a.y, b.x - a.x)
		for i in steps:
			var rows := int(2.6 + sin(i * 1.9) * 1.5 + sin(i * 0.7) * 1.2)
			if rows < 1:
				continue
			var p := a.lerp(b, (i + 0.5) / steps)
			var spot := _w(p.x, p.y)
			for k in rows:
				Craft.block(root, Kit.mat(dark[_rng.randi() % 4], 0.8), Vector3(1.5, 0.72, 1.1), spot + Vector3(0, 0.2 + k * 0.7, 0), Vector3(0, rad_to_deg(yaw) + _rng.randf_range(-4, 4), _rng.randf_range(-2, 2)), 0.1)
			_drift(root, spot + Vector3(0, -0.1, 0.7), Vector3(1.4, 0.6, 0.9))
			Craft.solid(Craft.node(root, spot, yaw), Vector3(0, rows * 0.35, 0), Vector3(1.5, rows * 0.7 + 0.3, 1.1))
	# Estacas apontadas para fora, nas duas bocas do pátio.
	for line: Array in [[-10.5, 9.5, -3.5, 11.5], [4.5, 10.5, 11.0, 6.0]]:
		var from := Vector2(line[0], line[1])
		var to := Vector2(line[2], line[3])
		var out := (to - from).normalized().orthogonal()
		if out.dot(from + to) < 0.0:
			out = -out
		for i in 7:
			var p := c + from.lerp(to, i / 6.0)
			var foot := _w(p.x, p.y, -0.3)
			var tip := foot + Vector3(out.x * 0.7 + _rng.randf_range(-0.5, 0.5), _rng.randf_range(2.1, 2.8), out.y * 0.7)
			Craft.tube(root, Kit.mat("#4d3a30", 0.35), [foot, foot.lerp(tip, 0.82), tip], [0.15, 0.13, 0.01], 6)
		var mid := _w(c.x + (from.x + to.x) * 0.5, c.y + (from.y + to.y) * 0.5)
		Craft.solid(Craft.node(root, mid, -atan2(to.y - from.y, to.x - from.x)), Vector3(0, 0.8, 0), Vector3(from.distance_to(to) + 0.4, 1.8, 0.9))
	# Estandartes em trapos.
	for f: Array in [[-6.5, 5.2, 0.12], [6.8, 3.4, -0.16], [-7.2, -5.0, 0.05]]:
		var pole := Craft.node(root, _w(c.x + float(f[0]), c.y + float(f[1])), 0.7)
		pole.rotation.z = f[2]
		Craft.tube(pole, Kit.mat("#3b302c", 0.4), [Vector3(0, -0.3, 0), Vector3(0, 4.3, 0)], 0.09, 6)
		Craft.tube(pole, Kit.mat("#3b302c", 0.8), [Vector3(-0.1, 4.0, 0), Vector3(1.5, 4.05, 0)], 0.06, 5)
		for k in 4:
			var x := 0.2 + k * 0.32
			var drop := [2.3, 1.5, 2.0, 0.9][k] as float
			Craft.cloth(pole, Craft.mat("cloth", "#3a2733"), [[Vector3(x, 4.02, 0), Vector3(x + 0.31, 4.04, 0)], [Vector3(x + 0.03, 4.0 - drop * 0.5, 0.10), Vector3(x + 0.30, 4.0 - drop * 0.55, 0.12)], [Vector3(x + 0.12, 4.0 - drop, 0.02), Vector3(x + 0.18, 4.0 - drop * 1.05, 0.03)]])
	# Covas rasas com a espada de quem ficou.
	for g: Array in [[7.2, -1.5], [8.8, 0.4], [10.2, -2.6], [6.4, -4.2], [-8.6, 1.0]]:
		var n := Craft.node(root, _w(c.x + float(g[0]), c.y + float(g[1])), 0.6 + _rng.randf_range(-0.3, 0.3))
		_drift(n, Vector3(0, -0.05, 0.6), Vector3(0.6, 0.34, 1.1))
		n.rotation.z = _rng.randf_range(-0.16, 0.16)
		Craft.block(n, Kit.mat("#8b98ab", 0.1), Vector3(0.17, 1.2, 0.045), Vector3(0, 0.65, -0.4), Vector3.ZERO, 0.02)
		Craft.block(n, Kit.mat("#4a4038", 0.7), Vector3(0.62, 0.1, 0.12), Vector3(0, 1.28, -0.4), Vector3.ZERO, 0.03)
		Craft.tube(n, Kit.mat("#3b2c26", 0.2), [Vector3(0, 1.3, -0.4), Vector3(0, 1.66, -0.4)], 0.05, 6)
		Craft.ball(n, Kit.mat("#4a4038", 0.7), Vector3(0, 1.7, -0.4), 0.085)
	for i in 12:
		var a := _rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * _rng.randf_range(4.6, 9.0)
		Craft.block(root, Kit.mat(dark[i % 4], 0.9), Vector3(1.2, 0.8, 0.9) * _rng.randf_range(0.5, 1.1), _w(c.x + p.x, c.y + p.y, 0.1), Vector3(_rng.randf_range(-25, 25), _rng.randf() * 360.0, _rng.randf_range(-25, 25)), 0.1)
	# Mata morta em volta: nada cresce perto do forte.
	for d: Array in [["dead1", -11.0, 3.0, 1.0], ["dead0", 9.5, -9.0, 1.15], ["dead3", -9.0, -8.0, 1.1], ["dead4", 13.0, 1.5, 0.95], ["dead2", -14.5, 11.0, 1.1]]:
		_mesh(root, Kit.pack(d[0]), Kit.mat("#d2ccd6", 0.35), _w(c.x + float(d[1]), c.y + float(d[2]), -0.1), _rng.randf() * TAU, d[3])
		_pillar(root, _w(c.x + float(d[1]), c.y + float(d[2]), -0.2), 0.35, 3.0)
	for d: Array in [["stump", -5.8, 8.6, 1.0], ["boulder0", -10.5, -4.0, 1.0]]:
		_mesh(root, Kit.pack(d[0]), Kit.mat("#ffffff", 0.9), _w(c.x + float(d[1]), c.y + float(d[2]), -0.1), d[3])
		_pillar(root, _w(c.x + float(d[1]), c.y + float(d[2]), -0.2), 0.8, 1.2)
	# Braseiro gélido abandonado no pátio do forte.
	var fb := _w(c.x + 2.6, c.y + 4.4)
	Craft.lathe(root, Kit.mat("#495160", 0.6), [Vector2(0.75, -0.15), Vector2(0.55, 0.95), Vector2(0.85, 1.12), Vector2(0.62, 1.25), Vector2(0.0, 1.08)], fb, 8)
	Craft.ball(root, Craft.mat("glow", "#4ed8ff", 2.4), fb + Vector3(0, 1.32, 0), 0.34, Vector3(1.0, 1.35, 1.0))
	_glow(fb + Vector3(0, 1.8, 0), "#4cc8ff", 2.1, 11.0)
	Craft.solid(root, fb + Vector3(0, 0.65, 0), Vector3(1.4, 1.3, 1.4))
	Craft.bake(root)
	_title(at + Vector3(2, 4.6, 4), "Forte Caído / Fallen Keep")
	_solid_spots.append([c, 14.0])


# --- Arco Partido --------------------------------------------------------------------

func _broken_arch() -> void:
	var c := SnowMap.RUIN
	var root := _part("BrokenArch")
	var n := Craft.node(root, _w(c.x, c.y), 0.42)
	# Pilar inteiro com meio arco de pé: blocos do tamanho de casas.
	for row in 6:
		for k in 2:
			var w := 2.7 + (0.35 if row == 5 else 0.0)
			Craft.block(n, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.95), Vector3(w, 1.55, 3.6), Vector3(-7.6 + (k - 0.5) * 2.75 + _rng.randf_range(-0.08, 0.08), 0.6 + row * 1.58, _rng.randf_range(-0.1, 0.1)), Vector3(0, _rng.randf_range(-1.5, 1.5), 0), 0.16)
	Craft.block(n, Kit.mat("#a7adb7", 0.95), Vector3(6.6, 0.8, 4.4), Vector3(-7.5, 10.0, 0), Vector3.ZERO, 0.14)
	Craft.solid(n, Vector3(-7.6, 5, 0), Vector3(5.6, 10.6, 3.8))
	for s: float in [-1.0, 1.0]:
		Ice.fringe(n, Vector3(-10.7, 9.62, s * 2.15), Vector3(-4.3, 9.62, s * 2.15), 1.5, _rng, 0.26)
	Ice.fringe(n, Vector3(-2.2, 9.4, 1.1), Vector3(1.2, 9.8, 1.1), 2.1, _rng, 0.28)
	_voussoirs_ruin(n, Vector3(0.6, 6.4, 0), 5.0, 3.0, PI * 0.47, PI * 0.98)
	for k in 3:
		Craft.block(n, Kit.mat(RUIN_STONES[k], 0.95), Vector3(3.0 - k * 0.5, 1.5, 3.2), Vector3(-6.6 + k * 0.9, 11.2 + k * 1.4, 0), Vector3(0, _rng.randf_range(-4, 4), k * 2.0), 0.16)
	# Pilar caído do outro lado.
	for s: Array in [[6.6, 0.7, 0.3, 0, 8], [6.9, 2.2, -0.2, 6, -5], [9.8, 0.5, 2.4, 24, 16], [12.6, 0.4, -1.6, 52, -20], [4.4, 0.3, 4.8, 75, 26], [-2.0, 0.2, 5.6, 34, -14], [1.4, 0.1, -4.6, 12, 12], [10.4, 0.2, 7.2, 63, 10]]:
		Craft.block(n, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.95), Vector3(2.7, 1.6, 2.6), Vector3(s[0], s[1], s[2]), Vector3(s[4], s[3], float(s[4]) * 0.6), 0.18)
		Craft.solid(n, Vector3(s[0], s[1], s[2]), Vector3(2.4, 1.9, 2.4))
	# Trecho de arco tombado na neve.
	var fallen := Craft.node(n, Vector3(6.4, 0.5, -7.2), 0.8)
	fallen.rotation.z = -0.35
	_voussoirs_ruin(fallen, Vector3(0, -1.6, 0), 3.4, 2.2, PI * 0.15, PI * 0.62)
	Craft.solid(n, Vector3(6.4, 1.2, -7.2), Vector3(4.6, 2.8, 2.4))
	for i in 5:
		var a := 0.5 + i * 0.42
		var at := Vector3(cos(a) * 14.0, 0, sin(a) * 12.0)
		var tall := _rng.randf_range(1.2, 3.8)
		Craft.block(n, Kit.mat(RUIN_STONES[i % 4], 0.95), Vector3(1.5, tall, 1.5), at + Vector3(0, tall * 0.5 - 0.2, 0), Vector3(_rng.randf_range(-7, 7), _rng.randf_range(0, 40), _rng.randf_range(-7, 7)), 0.14)
		Craft.solid(n, at + Vector3(0, tall * 0.5, 0), Vector3(1.5, tall, 1.5))
	for i in 16:
		var a := _rng.randf() * TAU
		_drift(n, Vector3(cos(a) * _rng.randf_range(3, 12), -0.15, sin(a) * _rng.randf_range(3, 9)), Vector3(_rng.randf_range(1.0, 2.6), _rng.randf_range(0.3, 0.7), _rng.randf_range(0.9, 1.8)))
	Craft.bake(root)
	var slabs := _part("RuinFloor")
	for i in 24:
		var x := c.x + _rng.randf_range(-13, 13)
		var z := c.y + _rng.randf_range(2, 14)
		var s := Craft.lathe(slabs, Kit.mat("#717d8f", 0.35), [Vector2(0, -0.2), Vector2(1.0, -0.2), Vector2(1.0, 0.03), Vector2(0.92, 0.07), Vector2(0, 0.08)], _w(x, z), 6)
		s.scale = Vector3(_rng.randf_range(0.6, 1.3), 1.0, _rng.randf_range(0.5, 1.0))
		s.rotation.y = _rng.randf() * TAU
	Craft.bake(slabs)
	_title(_w(c.x, c.y + 6, 5.0), "Arco Partido / Broken Arch")
	_solid_spots.append([c, 17.0])


func _voussoirs_ruin(root: Node3D, at: Vector3, radius: float, thick: float, from: float, to: float) -> void:
	_voussoirs_snow(root, at, radius, thick, from, to, 1.5)
	# Friso saliente por fora.
	var count := maxi(4, int((to - from) * (radius + 1.5) / 1.1))
	for i in count:
		var a := lerpf(from, to, (i + 0.5) / count)
		Craft.block(root, Kit.mat("#a7adb7", 0.9), Vector3(0.5, (to - from) * (radius + 1.75) / count, thick + 0.6), at + Vector3(cos(a), sin(a), 0) * (radius + 1.72), Vector3(0, 0, rad_to_deg(a)), 0.08)


# --- Torre da Lanterna -----------------------------------------------------------------

func _lantern_tower() -> void:
	var c := SnowMap.TOWER
	var root := _part("LanternTower")
	var at := _w(c.x, c.y)
	for row in 13:
		var r := 3.1 - row * 0.035
		var n := 14
		for i in n:
			var a := TAU * (i + (row % 2) * 0.5) / n
			# Vão da janela virado para a câmera.
			if row in [7, 8, 9] and absf(wrapf(a - PI * 0.25, -PI, PI)) < 0.42:
				continue
			Craft.block(root, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.6), Vector3(TAU * r / n + 0.02, 0.61, 0.8), at + Vector3(sin(a) * r, 0.2 + row * 0.62, cos(a) * r), Vector3(0, rad_to_deg(a), 0), 0.09)
	Craft.lathe(root, Kit.mat("#59616f", 0.3), [Vector2(3.12, -0.3), Vector2(2.95, 4.0), Vector2(2.70, 8.0), Vector2(0, 8.0)], at, 24)
	var look := Vector3(sin(PI * 0.25), 0, cos(PI * 0.25))
	Craft.block(root, Craft.mat("glow", "#ffbf5a", 2.2), Vector3(1.4, 1.9, 0.2), at + look * 2.72 + Vector3(0, 5.15, 0), Vector3(0, 45, 0), 0.04)
	var rim := Vector3(look.z, 0, -look.x)
	for s: float in [-1.0, 1.0]:
		Craft.block(root, Kit.mat("#a7adb7", 0.6), Vector3(0.42, 2.3, 1.0), at + look * 3.0 + rim * s * 0.95 + Vector3(0, 5.15, 0), Vector3(0, 45, 0), 0.07)
		Craft.block(root, Kit.mat("#a7adb7", 0.8), Vector3(2.5, 0.4, 1.15), at + look * 3.05 + Vector3(0, 5.15 + s * 1.2, 0), Vector3(0, 45, 0), 0.08)
	Craft.block(root, Kit.mat("#4b3426", 0.0), Vector3(0.1, 1.9, 0.12), at + look * 2.86 + Vector3(0, 5.15, 0), Vector3(0, 45, 0), 0.02)
	Craft.block(root, Kit.mat("#5d3b25", 0.0), Vector3(1.5, 2.3, 0.2), at + look * 3.5 + Vector3(0, 1.1, 0), Vector3(0, 45, 0), 0.05)
	# Telhado de telhas gastas, com um lado caído.
	for row in 6:
		var r := 3.9 - row * 0.62
		var n := maxi(6, 17 - row * 2)
		for i in n:
			var a := TAU * (i + (row % 2) * 0.5) / n
			if row > 1 and absf(wrapf(a - PI * 1.35, -PI, PI)) < 0.45:
				continue
			Craft.block(root, Kit.mat(["#5d6f8c", "#52637f", "#6a7c98"][_rng.randi() % 3], 0.75), Vector3(TAU * r / n + 0.12, 0.14, 0.95), at + Vector3(sin(a) * r, 8.35 + row * 0.60, cos(a) * r), Vector3(42 + _rng.randf_range(-3, 3), rad_to_deg(a), _rng.randf_range(-4, 4)), 0.04)
	_drift(root, at + Vector3(0, 11.7, 0), Vector3(0.75, 0.55, 0.75))
	for i in 16:
		var a0 := TAU * i / 16.0
		var a1 := TAU * (i + 1) / 16.0
		Ice.fringe(root, at + Vector3(sin(a0) * 4.2, 8.02, cos(a0) * 4.2), at + Vector3(sin(a1) * 4.2, 8.02, cos(a1) * 4.2), 0.95, _rng, 0.24)
	# Cúpula-farol dourada no topo (estilo Torre da Lua Gélida).
	for i in 4:
		var a := PI * 0.25 + TAU * i / 4.0
		var col_p := at + Vector3(cos(a) * 0.95, 11.4, sin(a) * 0.95)
		Craft.tube(root, Kit.mat("#9ea6b5", 0.5), [col_p, col_p + Vector3(0, 2.35, 0)], [0.16, 0.12], 7)
	Craft.lathe(root, Kit.mat("#52637f", 0.7), [Vector2(1.45, 13.7), Vector2(0.75, 15.1), Vector2(0.12, 16.3), Vector2(0.0, 16.5)], at, 10)
	Craft.tube(root, Craft.mat("iron", "#353942"), [at + Vector3(0, 16.3, 0), at + Vector3(0, 17.5, 0)], [0.06, 0.015], 6)
	var beacon := Craft.node(self, at + Vector3(0, 12.6, 0))
	beacon.name = "TowerBeaconCrystal"
	Craft.lathe(beacon, Craft.mat("glow", "#ffd466", 3.1), [Vector2(0.0, -0.75), Vector2(0.46, 0.0), Vector2(0.0, 0.92)], Vector3.ZERO, 6)
	_floating_crystals.append([beacon, at.y + 12.6, 0.8])
	_glow(at + Vector3(0, 12.9, 0), "#ffd066", 4.2, 22.0)
	_pillar(root, at, 3.5, 9.0)
	_glow(at + look * 4.4 + Vector3(0, 5.2, 0), "#ffb14d", 3.4, 13.0)
	# Muralha quebrada dos dois lados.
	for run: Array in [[Vector2(c.x - 5, c.y - 1), Vector2(c.x - 21, c.y - 4), 3.4], [Vector2(c.x + 4.5, c.y - 3), Vector2(c.x + 21, c.y - 12), 3.0]]:
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var steps := int(a.distance_to(b) / 1.35)
		for i in steps:
			var p := a.lerp(b, (i + 0.5) / steps)
			var gap := i in [int(steps * 0.55), int(steps * 0.55) + 1]
			var tall := (0.9 if gap else float(run[2]) + sin(i * 1.7) * 0.35)
			if SnowMap.trail_at(p.x + SnowMap.CENTER.x, p.y + SnowMap.CENTER.y) < 3.4:
				continue   # a trilha passa pela brecha
			var spot := _w(p.x, p.y)
			var yaw := rad_to_deg(-atan2(b.y - a.y, b.x - a.x))
			for k in int(tall / 0.6):
				Craft.block(root, Kit.mat(RUIN_STONES[_rng.randi() % 4], 0.6), Vector3(1.38, 0.58, 1.3), spot + Vector3(0, 0.15 + k * 0.6, 0), Vector3(0, yaw + _rng.randf_range(-2, 2), 0), 0.09)
			if not gap:
				Craft.block(root, Kit.mat(SNOW), Vector3(1.5, 0.34, 1.55), spot + Vector3(0, 0.05 + int(tall / 0.6) * 0.6, 0), Vector3(0, yaw, 0), 0.15)
				if i % 3 == 0:
					Craft.block(root, Kit.mat(RUIN_STONES[1]), Vector3(0.8, 0.8, 1.2), spot + Vector3(0, 0.5 + int(tall / 0.6) * 0.6, 0), Vector3(0, yaw, 0), 0.1)
			_drift(root, spot + Vector3(0, -0.1, 0.9), Vector3(1.1, 0.5, 0.8))
			Craft.solid(Craft.node(root, spot, deg_to_rad(yaw)), Vector3(0, tall * 0.5, 0), Vector3(1.4, tall, 1.3))
	_torch(root, _w(c.x + 5.6, c.y + 7.0), 1.5)
	_torch(root, _w(c.x - 4.4, c.y + 6.4), 1.5)
	for side: float in [-1.0, 1.0]:
		var bp := _w(c.x + side * 4.2, c.y + 3.2)
		Craft.tube(root, Kit.mat("#5c3d28", 0.2), [bp + Vector3(0, -0.2, 0), bp + Vector3(0, 4.4, 0)], 0.09, 6)
		Craft.tube(root, Kit.mat("#5c3d28", 0.4), [bp + Vector3(-0.6, 4.2, 0), bp + Vector3(0.6, 4.2, 0)], 0.055, 5)
		_ribbon([bp + Vector3(0, 4.15, 0.05), bp + Vector3(0, 3.0, 0.20), bp + Vector3(0, 1.85, 0.34)], Vector3(1, 0, 0), 0.82, "#a32e2e", "#e5be58", 0.12)
	Craft.bake(root)
	_title(at + Vector3(4, 3.4, 4), "Torre da Lanterna / Lantern Tower")
	_solid_spots.append([c, 9.0])


# --- Picos de Gelo ----------------------------------------------------------------------

func _ice_peaks() -> void:
	var c := SnowMap.CRYSTALS
	var root := _part("IcePeaks")
	# Coroa de lascas: altas atrás (norte e oeste), baixas na frente.
	for s: Array in [[-10, -15, 12.5], [0, -18, 15.0], [11, -16, 11.0], [-18, -8, 9.5], [-20, 3, 7.0], [19, -9, 7.5], [-14, 11, 3.2], [21, 4, 3.0], [15, 13, 2.2], [-5, 15, 1.7]]:
		_ice_at(root, c.x + float(s[0]), c.y + float(s[1]), s[2], 6)
	# Jardim de cristais entre a coroa e o anel, sem fechar a trilha.
	for i in 26:
		var a := i * 2.4
		var far := lerpf(7.8, 19.0, sqrt((i + 0.5) / 26.0))
		var p := c + Vector2(cos(a), sin(a)) * far
		if SnowMap.trail_at(p.x + SnowMap.CENTER.x, p.y + SnowMap.CENTER.y) < 3.6:
			continue
		if i % 4 == 3:
			_mesh(root, Ice.plates(_rng.randi() % 9000, 6), Kit.mat("#ffffff", 0.35, 1.0, 0.10), _w(p.x, p.y, -0.05), _rng.randf() * TAU, 1.5)
			_pillar(root, _w(p.x, p.y, -0.4), 1.0, 1.6)
		else:
			_ice_at(root, p.x, p.y, _rng.randf_range(1.3, 3.0) * (1.25 if p.y < c.y else 0.85), 5)
	# Terraços hexagonais baixos, dá para subir por fora em rampa de neve.
	var st := Kit.start()
	for t: Array in [[-9.5, -5.0, 2.0, 0.55], [-12.4, -2.6, 2.1, 1.1], [10.0, -5.0, 2.1, 0.5], [12.8, -2.4, 1.9, 1.0]]:
		var at := _w(c.x + float(t[0]), c.y + float(t[1]))
		Kit.prism(st, at, t[2], t[3], _rng, Color("#4c5f7c"), Color("#8093ad"), 0.24, 6, 0.95)
		_pillar(root, at, float(t[2]) * 0.95, float(t[3]) + 0.2)
	_mesh(root, Kit.done(st), Kit.mat("#ffffff", 0.9), Vector3.ZERO)
	# No meio, um anel de pedras em volta da lasca que brilha.
	var heart := Kit.start()
	Kit.shard(heart, Vector3.ZERO, 1.0, 5.2, Vector3(0.25, 0, 0.1), _rng, false)
	for i in 5:
		var a := TAU * i / 5.0
		Kit.shard(heart, Vector3(cos(a), 0, sin(a)) * 1.15, 0.42, _rng.randf_range(1.2, 2.2), Vector3(cos(a), 0, sin(a)) * 0.6, _rng, false)
	_mesh(root, Kit.done(heart), Kit.mat("#c9f4ff", 0.0, 1.0, 0.85), _w(c.x, c.y))
	_pillar(root, _w(c.x, c.y), 1.5, 4.0)
	for i in 9:
		var a := TAU * i / 9.0
		var at := _w(c.x + cos(a) * 5.4, c.y + sin(a) * 5.4)
		var tall := _rng.randf_range(0.9, 2.3)
		var ring := Kit.start()
		Kit.prism(ring, Vector3.ZERO, 0.50, tall, _rng, Color("#3d4f6b"), Color("#8296b2"), 0.20, 5, 0.70, Vector3(-cos(a), 0, -sin(a)) * tall * 0.12)
		Kit.shard(ring, Vector3(cos(a) * 0.45, 0, sin(a) * 0.45), 0.16, tall * 0.55, Vector3(cos(a), 0, sin(a)) * 0.2, _rng, false)
		_mesh(root, Kit.done(ring), Kit.mat("#ffffff", 0.8, 0.0), at)
		Craft.solid(root, at + Vector3(0, tall * 0.4, 0), Vector3(0.9, tall, 0.9))
	_glow(_w(c.x, c.y, 3.0), "#6fe0ff", 3.6, 15.0)
	Craft.bake(root)
	_title(_w(c.x, c.y, 6.8), "Picos de Gelo / Ice Peaks")
	_solid_spots.append([c, 12.0])


# --- Cabana, enseada e lago -----------------------------------------------------------------

func _buried_cabin() -> void:
	var c := SnowMap.CABIN
	_cabin(c.x, c.y, 0.5, 5.4, 4.6, 2.5, false, 1.25)
	var root := _part("CabinSnow")
	for d: Array in [[-3.2, -1.0, 3.2, 1.7, 2.8], [2.0, -3.2, 3.6, 1.5, 2.2], [-3.6, 2.4, 2.4, 0.9, 1.8], [4.2, 1.0, 2.0, 0.8, 2.4]]:
		_drift(root, _w(c.x + float(d[0]), c.y + float(d[1]), -0.2), Vector3(d[2], d[3], d[4]))
	_sled(root, c.x - 1.0, c.y + 7.0, 1.9)
	# Lampião acolhedor e fumaça leve na cabana isolada na neve.
	var post := _w(c.x + 3.6, c.y + 4.4)
	Craft.lamp_post(root, post, _w(c.x, c.y))
	_glow(post + Vector3(0, 2.8, 0), "#ffb85a", 2.2, 10.5)
	var smoke := Craft._puffs(self, _w(c.x - 1.1, c.y - 0.6, 4.8), Color(0.86, 0.90, 0.96, 0.36), 10, 0.34, 0.9, 5.2)
	smoke.visibility_range_end = 90.0
	Craft.bake(root)
	_title(_w(c.x, c.y, 5.4), "Cabana Soterrada / Buried Cabin")


func _cove() -> void:
	var b := SnowMap.BAY
	var plane := PlaneMesh.new()
	plane.size = (SnowMap.BAY_R + Vector2(7, 7)) * 2.0
	plane.subdivide_width = 40
	plane.subdivide_depth = 34
	var mat := ShaderMaterial.new()
	mat.shader = Water
	mat.set_shader_parameter("water_center", b + SnowMap.CENTER)
	mat.set_shader_parameter("water_radii", SnowMap.BAY_R + Vector2(6.5, 6.5))
	mat.set_shader_parameter("current", 0.25)
	mat.set_shader_parameter("wave_height", 0.02)
	mat.set_shader_parameter("deep_color", Color("#0b7f97"))
	mat.set_shader_parameter("shallow_color", Color("#4fdcd2"))
	var water := _mesh(self, plane, mat, Vector3(b.x + SnowMap.CENTER.x, SnowMap.WATER_Y, b.y + SnowMap.CENTER.y))
	water.name = "CoveWater"
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Placas de gelo boiando.
	var root := _part("Floes")
	var st := Kit.start()
	for i in 13:
		var a := _rng.randf() * TAU
		var k := sqrt(_rng.randf()) * 0.72
		var at := b + Vector2(cos(a) * SnowMap.BAY_R.x, sin(a) * SnowMap.BAY_R.y) * k
		var r := _rng.randf_range(0.8, 2.3)
		var spot := Vector3(at.x + SnowMap.CENTER.x, -0.32, at.y + SnowMap.CENTER.y)
		Kit.prism(st, spot, r, 0.44, _rng, Color("#3fb0d8"), Color("#a9e6f4"), 0.15, 7, 0.96)
		_pillar(root, spot + Vector3(0, -0.3, 0), r * 0.92, 0.82)
	_mesh(root, Kit.done(st), Kit.mat("#ffffff", 1.0, 0.7, 0.08), Vector3.ZERO)
	for s: Array in [[-23, -11, 1.5], [-6, -22, 2.0], [12, -21, 2.6], [22, -14, 2.4], [-17, 17, 1.4]]:
		_ice_at(root, b.x + float(s[0]), b.y + float(s[1]), float(s[2]) * 1.5, 5)
	# Icebergs dramáticos emoldurando a enseada ártica (estilo fiorde nórdico).
	for berg: Array in [[114.5, 49.0, 6.2], [110.0, 74.5, 5.4], [91.0, 39.5, 4.8], [119.5, 62.5, 4.5]]:
		_ice_at(root, float(berg[0]), float(berg[1]), float(berg[2]), 6)
	Craft.bake(root)
	_title(_w(91.0, 49.0, 2.8), "Enseada Turquesa / Turquoise Cove")


# --- Cais do Gelo (Enseada Turquesa) --------------------------------------------------------

## Cais de madeira nórdico com guindaste, bandeiras rubras e dois dracares de vela vermelha.
func _ice_harbor() -> void:
	var root := _part("IceHarbor")
	var start := Vector2(71.5, 65.5)
	var dir := Vector2(14.5, -2.8).normalized()
	var yaw := -atan2(dir.y, dir.x)
	var deck_y := 0.88
	var pier := Craft.node(root, Vector3(start.x + SnowMap.CENTER.x, deck_y, start.y + SnowMap.CENTER.y), yaw)
	var length := 14.8
	var width := 3.4
	# Tábuas do cais e rampa suave de entrada na margem.
	var planks := int(length / 0.44)
	for i in planks:
		var x := 0.25 + i * 0.44
		Craft.block(pier, Kit.mat(LOGS[i % 3], 0.34), Vector3(0.40, 0.14, width + _rng.randf_range(-0.08, 0.08)), Vector3(x, 0.0, _rng.randf_range(-0.04, 0.04)), Vector3(0, _rng.randf_range(-1.0, 1.0), 0), 0.03)
	for sz: float in [-width * 0.44, width * 0.44]:
		Craft.tube(pier, Kit.mat(LOGS[1], 0.15), [Vector3(0.0, -0.14, sz), Vector3(length, -0.14, sz)], 0.13, 6)
	for i in 5:
		var px := 1.2 + i * 3.25
		for sz: float in [-width * 0.48, width * 0.48]:
			var tall := 1.05 if (i == 0 or i == 4) else 0.72
			Craft.tube(pier, Kit.mat("#5c3d28", 0.28), [Vector3(px, -3.2, sz), Vector3(px, tall, sz)], [0.19, 0.16], 7)
			if i == 0 or i == 4:
				_drift(pier, Vector3(px, tall + 0.05, sz), Vector3(0.22, 0.10, 0.22))
		Craft.tube(pier, Kit.mat("#5c3d28", 0.05), [Vector3(px, -0.35, -width * 0.46), Vector3(px, -1.65, width * 0.46)], 0.08, 5)
	# Rampa de acesso na margem oeste.
	var ramp := Craft.node(pier, Vector3(-1.35, -0.02, 0.0))
	ramp.rotation.z = 0.14
	for k in 5:
		Craft.block(ramp, Kit.mat(LOGS[k % 3], 0.35), Vector3(0.46, 0.14, width), Vector3(-0.9 + k * 0.48, 0.0, 0.0), Vector3.ZERO, 0.03)
	Craft.solid(ramp, Vector3(0.0, -0.12, 0.0), Vector3(2.8, 0.35, width))
	Craft.solid(pier, Vector3(length * 0.5, -0.12, 0.0), Vector3(length, 0.35, width))
	# Guindaste de carga no fim do cais.
	var crane := Craft.node(pier, Vector3(length - 2.2, 0.08, -0.95), -0.35)
	Craft.tube(crane, Kit.mat("#5a3b26", 0.25), [Vector3(0, 0, 0), Vector3(0, 3.6, 0)], 0.15, 7)
	Craft.tube(crane, Kit.mat("#5a3b26", 0.35), [Vector3(0, 2.5, 0), Vector3(2.4, 3.85, 0)], 0.11, 6)
	Craft.tube(crane, Kit.mat("#5a3b26", 0.2), [Vector3(0, 1.2, 0), Vector3(1.25, 3.2, 0)], 0.08, 5)
	Craft.tube(crane, Craft.mat("cloth", "#c9b386"), [Vector3(2.25, 3.78, 0), Vector3(2.25, 1.55, 0)], 0.025, 4)
	Craft.block(crane, Kit.mat("#8b633c", 0.35), Vector3(0.95, 0.85, 0.95), Vector3(2.25, 1.15, 0), Vector3(0, 18, 0), 0.05)
	# Barris, caixotes e lampiões no cais.
	Craft.barrel(pier, Vector3(2.4, 0.08, -1.05))
	Craft.barrel(pier, Vector3(3.35, 0.08, -1.15))
	Craft.block(pier, Kit.mat("#855b38", 0.4), Vector3(1.05, 0.85, 0.95), Vector3(6.8, 0.50, -1.0), Vector3(0, 14, 0), 0.05)
	Craft.sack(pier, Vector3(7.5, 0.12, -0.7))
	Craft.lamp_post(pier, Vector3(1.4, 0.08, 1.25), Vector3(5.0, 0.08, 0.0))
	Craft.lamp_post(pier, Vector3(length - 0.8, 0.08, 1.2), Vector3(length - 4.0, 0.08, 0.0))
	_glow(pier.global_transform * Vector3(1.4, 3.0, 1.2), "#ffb454", 2.4, 11.0)
	_glow(pier.global_transform * Vector3(length - 0.8, 3.0, 1.1), "#ffb454", 2.6, 12.0)
	# Estandartes rubros nórdicos na boca do cais.
	for sz: float in [-2.35, 2.35]:
		var fp := pier.global_transform * Vector3(-1.4, 0.0, sz)
		var gfp := Vector3(fp.x, SnowMap.height_at(fp.x, fp.z), fp.z)
		Craft.tube(root, Kit.mat("#4e3424", 0.25), [gfp + Vector3(0, -0.3, 0), gfp + Vector3(0, 4.9, 0)], 0.1, 6)
		Craft.tube(root, Kit.mat("#4e3424", 0.4), [gfp + Vector3(-0.65, 4.7, 0), gfp + Vector3(0.65, 4.7, 0)], 0.055, 5)
		_ribbon([gfp + Vector3(0, 4.65, 0.06), gfp + Vector3(0, 3.3, 0.24), gfp + Vector3(0, 1.95, 0.42)], Vector3(1, 0, 0), 0.92, "#a82828", "#e8be56", 0.14)
	# Dois dracares nórdicos de vela vermelha (um atracado no cais, outro singrando na enseada).
	_longboat(root, Vector3(81.0 + SnowMap.CENTER.x, SnowMap.WATER_Y, 67.7 + SnowMap.CENTER.y), atan2(dir.x, dir.y), true)
	_longboat(root, Vector3(92.5 + SnowMap.CENTER.x, SnowMap.WATER_Y, 72.2 + SnowMap.CENTER.y), -0.58, false)
	Craft.bake(root)
	_solid_spots.append([SnowMap.DOCK, 10.0])
	_title(_w(73.5, 66.0, 3.8), "Cais do Gelo / Ice Harbor")


## Dracar nórdico com proa curva, escudos no costado e vela rubra com faixa dourada.
func _longboat(root: Node3D, at: Vector3, yaw: float, moored: bool) -> void:
	var n := Craft.node(root, at, yaw)
	var hull := Kit.mat("#694127", 0.22)
	var trim := Kit.mat("#4a2d1b", 0.15)
	# Quilha e proas elevadas.
	Craft.tube(n, trim, [Vector3(0, 0.0, -3.5), Vector3(0, 0.02, 0.0), Vector3(0, 0.0, 3.5)], 0.18, 7)
	Craft.tube(n, trim, [Vector3(0, 0.05, 3.2), Vector3(0, 0.72, 4.15), Vector3(0, 1.75, 4.55), Vector3(0, 2.35, 4.35), Vector3(0, 2.25, 4.05)], [0.22, 0.17, 0.13, 0.10, 0.05], 7)
	Craft.tube(n, trim, [Vector3(0, 0.05, -3.2), Vector3(0, 0.65, -4.05), Vector3(0, 1.55, -4.35), Vector3(0, 1.95, -4.15)], [0.20, 0.15, 0.11, 0.05], 7)
	# Costado arqueado dos dois lados.
	for s: float in [-1.0, 1.0]:
		var pts := [Vector3(0, 0.35, -3.45), Vector3(s * 0.92, 0.45, -1.9), Vector3(s * 1.18, 0.50, 0.0), Vector3(s * 0.92, 0.45, 1.9), Vector3(0, 0.42, 3.5)]
		Craft.tube(n, hull, pts, [0.16, 0.24, 0.28, 0.24, 0.16], 7)
		Craft.tube(n, trim, [Vector3(0, 0.68, -3.35), Vector3(s * 1.05, 0.78, -1.8), Vector3(s * 1.30, 0.82, 0.0), Vector3(s * 1.05, 0.78, 1.8), Vector3(0, 0.72, 3.4)], 0.085, 6)
		# Escudos redondos pintados no costado.
		for k in 4:
			var sz := -1.65 + k * 1.10
			var sx := s * (1.28 - absf(sz) * 0.11)
			var sh := Craft.lathe(n, Craft.mat("cloth", "#a62b2b" if k % 2 == 0 else "#d6a846"), [Vector2(0.0, 0.0), Vector2(0.32, 0.0), Vector2(0.32, 0.06), Vector2(0.0, 0.08)], Vector3(sx, 0.74, sz), 10)
			sh.rotation.z = -s * PI * 0.5
	# Convés e bancos de remo.
	Craft.block(n, Kit.mat("#7b5031", 0.25), Vector3(1.9, 0.12, 5.2), Vector3(0, 0.32, 0.0), Vector3.ZERO, 0.04)
	for bz: float in [-1.7, -0.55, 0.6, 1.75]:
		Craft.block(n, Kit.mat(LOGS[0], 0.18), Vector3(1.95, 0.09, 0.26), Vector3(0, 0.62, bz), Vector3.ZERO, 0.02)
	# Mastro e vela vermelha enfunada.
	Craft.tube(n, Kit.mat("#5a3b26", 0.1), [Vector3(0, 0.3, 0.2), Vector3(0, 5.4, 0.2)], [0.12, 0.075], 7)
	var yard_y := 4.75 if not moored else 4.25
	Craft.tube(n, Kit.mat("#5a3b26", 0.2), [Vector3(-2.1, yard_y, 0.32), Vector3(2.1, yard_y, 0.32)], 0.06, 6)
	var sail_drop := 2.95 if not moored else 2.25
	var billow := 0.85 if not moored else 0.42
	for strip in 5:
		var x0 := -1.85 + strip * 0.74
		var x1 := x0 + 0.75
		var tone := "#a82929" if strip % 2 == 0 else "#e0c482"
		Craft.cloth(n, Craft.mat("cloth", tone), [
			[Vector3(x0, yard_y, 0.34), Vector3(x1, yard_y, 0.34)],
			[Vector3(x0, yard_y - sail_drop * 0.5, 0.34 + billow), Vector3(x1, yard_y - sail_drop * 0.5, 0.34 + billow)],
			[Vector3(x0, yard_y - sail_drop, 0.42), Vector3(x1, yard_y - sail_drop, 0.42)],
		])
	# Lampião na proa.
	Craft.ball(n, Craft.mat("glow", "#ffc45e", 2.2), Vector3(0, 1.55, 3.85), 0.14)
	_glow(n.global_transform * Vector3(0, 1.75, 3.85), "#ffb454", 1.8, 9.5)
	Craft.solid(n, Vector3(0, 0.8, 0), Vector3(2.6, 1.8, 7.6))


# --- Santuário da Aurora (Círculo Megalítico no Planalto Noroeste) --------------------------

func _aurora_sanctuary() -> void:
	var c := SnowMap.SANCTUARY
	var at := _w(c.x, c.y)
	var root := _part("AuroraSanctuary")
	# Estrado circular baixo com rampa suave em volta.
	Craft.lathe(root, Kit.mat("#6f7b8e", 0.32), [Vector2(0.0, -0.25), Vector2(6.2, -0.25), Vector2(6.0, 0.14), Vector2(5.4, 0.28), Vector2(0.0, 0.28)], at, 24)
	_mound(at, 6.25, 5.4, 0.28)
	# Círculo rúnico brilhante gravado no centro do estrado.
	var inlay_mesh := PlaneMesh.new()
	inlay_mesh.size = Vector2(9.8, 9.8)
	var inlay_mat := ShaderMaterial.new()
	inlay_mat.shader = InlayShader
	inlay_mat.set_shader_parameter("charge", 0.92)
	var inlay := _mesh(self, inlay_mesh, inlay_mat, at + Vector3(0, 0.31, 0))
	inlay.name = "AuroraRunicInlay"
	inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Anel megalítico de 9 monólitos esculpidos (abertura ampla a sudeste, voltada para a trilha).
	var stone_dark := ["#586378", "#667287", "#4f5a6e", "#707b90"]
	var rune_mat := Kit.mat("#48f2c2", 0.0, 0.8, 1.15)
	var ring_r := 9.3
	for i in 10:
		var a := TAU * i / 10.0
		# Abertura da entrada a sudeste (ângulo próximo de PI * 0.25).
		if absf(wrapf(a - PI * 0.25, -PI, PI)) < 0.56:
			continue
		var mp := Vector2(c.x + cos(a) * ring_r, c.y + sin(a) * ring_r)
		var mpos := _w(mp.x, mp.y)
		var tall := 5.8 if (i == 6 or i == 7) else (4.2 + sin(i * 2.1) * 1.15)
		var lean := 0.16 if i == 3 else _rng.randf_range(-0.04, 0.04)
		var mn := Craft.node(root, mpos, -a + PI * 0.5)
		mn.rotation.z = lean
		Craft.block(mn, Kit.mat(stone_dark[i % 4], 0.85), Vector3(1.55, tall, 1.15), Vector3(0, tall * 0.48, 0), Vector3(_rng.randf_range(-2, 2), _rng.randf_range(-3, 3), 0), 0.16)
		Craft.block(mn, Kit.mat(stone_dark[(i + 1) % 4], 0.9), Vector3(1.85, 0.55, 1.4), Vector3(0, 0.22, 0), Vector3.ZERO, 0.12)
		_drift(mn, Vector3(0, tall + 0.02, 0), Vector3(0.85, 0.28, 0.65))
		# Faixa rúnica brilhante voltada para o altar central.
		Craft.block(mn, rune_mat, Vector3(0.24, tall * 0.52, 0.08), Vector3(0, tall * 0.48, 0.58), Vector3.ZERO, 0.02)
		Craft.solid(mn, Vector3(0, tall * 0.48, 0), Vector3(1.6, tall, 1.25))
	# Arquitrave (trilito estilo Stonehenge) ligando dois monólitos ao norte.
	var a1 := TAU * 6 / 10.0
	var a2 := TAU * 7 / 10.0
	var p1 := _w(c.x + cos(a1) * ring_r, c.y + sin(a1) * ring_r, 5.95)
	var p2 := _w(c.x + cos(a2) * ring_r, c.y + sin(a2) * ring_r, 5.95)
	var lintel_mid := (p1 + p2) * 0.5
	var lintel_yaw := -atan2(p2.z - p1.z, p2.x - p1.x)
	var ln := Craft.node(root, lintel_mid, lintel_yaw)
	Craft.block(ln, Kit.mat("#687489", 0.92), Vector3(p1.distance_to(p2) + 2.1, 1.15, 1.55), Vector3.ZERO, Vector3.ZERO, 0.16)
	_drift(ln, Vector3(0, 0.68, 0), Vector3(p1.distance_to(p2) * 0.52 + 0.6, 0.34, 0.72))
	# Pedra caída ao lado de fora do círculo.
	var fell := Craft.node(root, _w(c.x - 10.5, c.y + 6.5, 0.35), 0.7)
	fell.rotation.x = 0.22
	Craft.block(fell, Kit.mat("#5e6a7e", 0.92), Vector3(1.4, 1.1, 3.6), Vector3.ZERO, Vector3.ZERO, 0.16)
	Craft.solid(fell, Vector3.ZERO, Vector3(1.5, 1.2, 3.6))
	# Altar central e cristal flutuante da Aurora.
	Craft.lathe(root, Kit.mat("#606c80", 0.45), [Vector2(0.0, 0.24), Vector2(1.9, 0.24), Vector2(1.55, 0.85), Vector2(1.2, 1.38), Vector2(0.0, 1.38)], at, 8)
	Craft.solid(root, at + Vector3(0, 1.1, 0), Vector3(2.4, 2.2, 2.4))
	var prism := Craft.node(self, at + Vector3(0, 3.35, 0))
	prism.name = "AuroraHeartCrystal"
	Craft.lathe(prism, Kit.mat("#4cf8cc", 0.0, 1.0, 1.35), [Vector2(0.0, -1.35), Vector2(0.62, -0.15), Vector2(0.45, 0.55), Vector2(0.0, 1.55)], Vector3.ZERO, 6)
	for k in 3:
		var ka := TAU * k / 3.0
		var sub := Craft.lathe(prism, Kit.mat("#6cdfff", 0.0, 1.0, 1.2), [Vector2(0.0, -0.45), Vector2(0.20, 0.0), Vector2(0.0, 0.55)], Vector3(cos(ka) * 1.15, sin(ka) * 0.22, sin(ka) * 1.15), 5)
		sub.rotation = Vector3(0.25, ka, -0.2)
	_floating_crystals.append([prism, at.y + 3.35, 0.0])
	var heart_light := _glow(at + Vector3(0, 3.8, 0), "#46f5c8", 2.8, 19.0)
	_aurora_lights.append([heart_light, 2.6, 5.2])
	# Dois braseiros rúnicos gélidos flanqueando a entrada sudeste.
	for side: float in [-1.0, 1.0]:
		var ba := PI * 0.25 + side * 0.44
		var bp := _w(c.x + cos(ba) * 10.6, c.y + sin(ba) * 10.6)
		Craft.lathe(root, Kit.mat("#636f84", 0.55), [Vector2(0.72, -0.2), Vector2(0.52, 1.2), Vector2(0.84, 1.38), Vector2(0.58, 1.52), Vector2(0.0, 1.35)], bp, 8)
		Craft.ball(root, Craft.mat("glow", "#46f2c8", 2.4), bp + Vector3(0, 1.62, 0), 0.34, Vector3(0.95, 1.45, 0.95))
		Craft.solid(root, bp + Vector3(0, 0.8, 0), Vector3(1.3, 1.6, 1.3))
		_glow(bp + Vector3(0, 2.1, 0), "#4ef0c8", 2.1, 10.5)
	# Cristais baixos espalhados na orla.
	for sp: Array in [[-11.5, -5.5, 1.1], [10.5, -7.0, 1.0], [-4.5, -12.5, 1.25]]:
		_crystals(root, _w(c.x + float(sp[0]), c.y + float(sp[1])), float(sp[2]), false)
	Craft.bake(root)
	_solid_spots.append([c, 15.0])
	_title(at + Vector3(0, 6.8, 0), "Santuário da Aurora / Aurora Sanctuary")


# --- Acampamento dos Batedores (Sudoeste da Enseada / Clareira Leste) -----------------------

func _scout_camp() -> void:
	var c := SnowMap.CAMP
	var at := _w(c.x, c.y)
	var root := _part("ScoutCamp")
	# Fogueira central com caldeirão em tripé e troncos de assento.
	for i in 10:
		var a := TAU * i / 10.0
		Craft.block(root, Kit.mat("#798393", 0.55), Vector3(0.48, 0.36, 0.40), at + Vector3(cos(a) * 1.05, 0.12, sin(a) * 1.05), Vector3(0, -rad_to_deg(a), 0), 0.1)
	_fire(at + Vector3(0, 0.18, 0), 1.15)
	_glow(at + Vector3(0, 1.65, 0), "#ffa03e", 3.4, 15.0)
	Craft.solid(root, at + Vector3(0, 0.55, 0), Vector3(1.8, 1.1, 1.8))
	for i in 3:
		var a := TAU * i / 3.0 + 0.3
		Craft.tube(root, Kit.mat(LOGS[0], 0.1), [at + Vector3(cos(a) * 1.05, 0.0, sin(a) * 1.05), at + Vector3(0, 1.95, 0)], 0.055, 5)
	Craft.lathe(root, Craft.mat("iron", "#2d3036"), [Vector2(0.0, 0.65), Vector2(0.42, 0.72), Vector2(0.48, 1.02), Vector2(0.36, 1.16), Vector2(0.0, 1.12)], at, 10)
	for a: float in [0.8, 2.3, 4.4]:
		var bp := _w(c.x + cos(a) * 3.2, c.y + sin(a) * 3.2)
		var along := Vector3(-sin(a), 0, cos(a)) * 1.05
		_log_bench(root, bp, along, 0.28)
	# Três tendas árticas com faixa rubra voltadas para a fogueira.
	_tent(root, c.x - 5.2, c.y + 4.4, 2.45, 3.6, 3.2)
	_tent(root, c.x + 5.6, c.y + 4.2, -2.35, 3.4, 3.0)
	_tent(root, c.x + 6.8, c.y - 2.6, -1.25, 3.1, 2.8)
	# Torre de vigia em estacas de madeira a oeste da fogueira.
	var wt := Craft.node(root, _w(c.x - 7.4, c.y - 1.8), 0.35)
	var deck_h := 3.9
	for sx: float in [-1.25, 1.25]:
		for sz: float in [-1.25, 1.25]:
			Craft.tube(wt, Kit.mat(LOGS[1], 0.22), [Vector3(sx * 1.12, -0.35, sz * 1.12), Vector3(sx, deck_h + 2.1, sz)], [0.16, 0.13], 7)
	Craft.tube(wt, Kit.mat(LOGS[0], 0.12), [Vector3(-1.28, 0.3, 1.28), Vector3(1.22, deck_h - 0.1, 1.22)], 0.08, 5)
	Craft.tube(wt, Kit.mat(LOGS[0], 0.12), [Vector3(1.28, 0.3, 1.28), Vector3(-1.22, deck_h - 0.1, 1.22)], 0.08, 5)
	Craft.block(wt, Kit.mat(LOGS[2], 0.28), Vector3(3.15, 0.22, 3.15), Vector3(0, deck_h, 0), Vector3.ZERO, 0.04)
	for side in 4:
		var rn := Craft.node(wt, Vector3(0, deck_h + 0.55, 0), side * PI * 0.5)
		Craft.block(rn, Kit.mat(LOGS[0], 0.35), Vector3(3.0, 0.14, 0.14), Vector3(0, 0.36, 1.48), Vector3.ZERO, 0.02)
		Craft.block(rn, Kit.mat(LOGS[1], 0.2), Vector3(3.0, 0.12, 0.12), Vector3(0, -0.05, 1.48), Vector3.ZERO, 0.02)
	# Telhado piramidal de madeira escura com coroa de neve + lampião + flâmula rubra.
	Craft.lathe(wt, Kit.mat("#68432a", 0.25), [Vector2(2.45, deck_h + 1.95), Vector2(1.25, deck_h + 3.15), Vector2(0.0, deck_h + 4.10)], Vector3.ZERO, 4)
	Craft.lathe(wt, Kit.mat(SNOW), [Vector2(1.55, deck_h + 2.85), Vector2(0.75, deck_h + 3.55), Vector2(0.0, deck_h + 4.18)], Vector3(0, 0.08, 0), 4)
	Craft.ball(wt, Craft.mat("glow", "#ffc764", 2.4), Vector3(1.18, deck_h + 1.55, 1.18), 0.16)
	_glow(wt.global_transform * Vector3(1.3, deck_h + 1.6, 1.3), "#ffae48", 2.6, 14.0)
	var peak := wt.global_transform * Vector3(0, deck_h + 4.1, 0)
	Craft.tube(root, Kit.mat("#4e3424", 0.15), [peak, peak + Vector3(0, 2.1, 0)], 0.06, 5)
	_ribbon([peak + Vector3(0, 1.95, 0), peak + Vector3(1.4, 1.75, 0.3), peak + Vector3(2.8, 1.55, 0.55)], Vector3(0, 1, 0), 0.55, "#b12a2a", "#e8be56", 0.16)
	Craft.solid(wt, Vector3(0, deck_h * 0.5, 0), Vector3(2.8, deck_h, 2.8))
	# Estandartes rubros marcando a entrada norte do acampamento.
	for bp_off: Array in [[-1.8, -7.2], [5.8, -6.5]]:
		var bp := _w(c.x + float(bp_off[0]), c.y + float(bp_off[1]))
		Craft.tube(root, Kit.mat("#4e3424", 0.25), [bp + Vector3(0, -0.3, 0), bp + Vector3(0, 4.4, 0)], 0.09, 6)
		Craft.tube(root, Kit.mat("#4e3424", 0.35), [bp + Vector3(-0.58, 4.2, 0), bp + Vector3(0.58, 4.2, 0)], 0.05, 5)
		_ribbon([bp + Vector3(0, 4.15, 0.06), bp + Vector3(0, 2.95, 0.22), bp + Vector3(0, 1.75, 0.36)], Vector3(1, 0, 0), 0.80, "#a82828", "#e8be56", 0.14)
	_sled(root, c.x - 1.5, c.y + 7.2, 1.2)
	_woodpile(root, c.x + 2.9, c.y + 8.4, 0.4)
	Craft.barrel(root, _w(c.x - 3.6, c.y - 4.4))
	Craft.barrel(root, _w(c.x - 2.6, c.y - 4.8))
	Craft.bake(root)
	_solid_spots.append([c, 13.5])
	_title(at + Vector3(0, 5.2, 0), "Acampamento dos Batedores / Scout Camp")


## Tenda de expedição invernal com lona nevada, faixa rubra e brilho morno na entrada.
func _tent(root: Node3D, x: float, z: float, yaw: float, w: float, d: float) -> void:
	var n := Craft.node(root, _w(x, z), yaw)
	var h := 2.45
	Tent.canvas(n, w, h, d, Craft.mat("cloth", "#a67f58"), Craft.mat("cloth", "#a32828"), Craft.mat("cloth", "#4a3526"), Kit.mat("#5a3b26", 0.2), Kit.mat(SNOW))
	# Pele no chão, saco de dormir e lampião pendurado lá dentro.
	Craft.ball(n, Craft.mat("cloth", "#d8cbb4"), Vector3(0, 0.07, d * 0.28), 0.5, Vector3(1.0, 0.08, 0.8))
	Craft.tube(n, Craft.mat("cloth", "#8e2f2a"), [Vector3(-w * 0.2, 0.2, -d * 0.3), Vector3(-w * 0.2, 0.2, d * 0.16)], 0.16, 9)
	Craft.tube(n, Craft.mat("cloth", "#cdb98c"), [Vector3(0, h, d * 0.3), Vector3(0, h - 0.5, d * 0.3)], 0.012, 4)
	Craft.ball(n, Craft.mat("glow", "#ffbe5a", 2.0), Vector3(0, h - 0.6, d * 0.3), 0.1, Vector3(0.9, 1.25, 0.9))
	# Varas cruzadas na cumeeira (silhueta nórdica).
	for sz: float in [-d * 0.5, d * 0.5]:
		for s: float in [-1.0, 1.0]:
			Craft.tube(n, Kit.mat("#5a3b26", 0.2), [Vector3(s * w * 0.52, -0.1, sz), Vector3(-s * 0.28, h + 0.52, sz)], 0.065, 5)
	Craft.tube(n, Kit.mat("#5a3b26", 0.35), [Vector3(0, h + 0.05, -d * 0.56), Vector3(0, h + 0.05, d * 0.56)], 0.075, 6)
	_night_light(n.global_transform * Vector3(0, 1.1, d * 0.65), 6.5)
	Craft.solid(n, Vector3(0, h * 0.42, 0), Vector3(w * 0.92, h * 0.85, d * 0.92))


# --- Aurora Boreal e Névoas Árticas ---------------------------------------------------------

func _auroras() -> void:
	var root := _part("Auroras")
	# 1. Santuário da Aurora: cortinas baixas e médias abraçando os monólitos (enquadradas na câmera isométrica!).
	var s := SnowMap.SANCTUARY
	_aurora_curtain(root, [
		_w(s.x - 13, s.y + 1, 1.8), _w(s.x - 8, s.y - 8, 2.0), _w(s.x - 1, s.y - 10, 2.2),
		_w(s.x + 8, s.y - 8, 2.0), _w(s.x + 12, s.y + 1, 1.8),
	], 9.5, 1.35, 0.0, Color("#0cf596"), Color("#14d4ff"), Color("#9c44ff"))
	_aurora_curtain(root, [
		_w(s.x - 11, s.y - 4, 3.8), _w(s.x - 3, s.y - 12, 4.2), _w(s.x + 6, s.y - 11, 4.0), _w(s.x + 13, s.y - 3, 3.6),
	], 11.0, 1.15, 2.1, Color("#24f5ba"), Color("#38c6ff"), Color("#bc54ff"))
	_aurora_reflection(root, _w(s.x, s.y, 0.34), Vector2(22.0, 22.0), 0.2, 1.15, 0.4)
	var sl := _glow(_w(s.x, s.y - 4.0, 7.5), "#3ef5bd", 2.0, 30.0)
	_aurora_lights.append([sl, 1.8, 4.4])

	# 2. Lago Espelhado: cortinas sobre o gelo norte/central + grande reflexo colorido no espelho de gelo.
	var l := SnowMap.LAKE
	_aurora_curtain(root, [
		Vector3(l.x - 24 + SnowMap.CENTER.x, SnowMap.ICE_Y + 1.2, l.y - 6 + SnowMap.CENTER.y),
		Vector3(l.x - 10 + SnowMap.CENTER.x, SnowMap.ICE_Y + 1.5, l.y - 12 + SnowMap.CENTER.y),
		Vector3(l.x + 5 + SnowMap.CENTER.x, SnowMap.ICE_Y + 1.7, l.y - 12 + SnowMap.CENTER.y),
		Vector3(l.x + 19 + SnowMap.CENTER.x, SnowMap.ICE_Y + 1.4, l.y - 7 + SnowMap.CENTER.y),
	], 11.0, 1.25, 1.2, Color("#0cf598"), Color("#18d4ff"), Color("#8e48ff"))
	_aurora_curtain(root, [
		Vector3(l.x - 19 + SnowMap.CENTER.x, SnowMap.ICE_Y + 2.2, l.y - 1 + SnowMap.CENTER.y),
		Vector3(l.x - 4 + SnowMap.CENTER.x, SnowMap.ICE_Y + 2.6, l.y - 6 + SnowMap.CENTER.y),
		Vector3(l.x + 13 + SnowMap.CENTER.x, SnowMap.ICE_Y + 2.2, l.y - 3 + SnowMap.CENTER.y),
	], 9.5, 0.95, 3.8, Color("#1ef5b4"), Color("#30caff"), Color("#b050ff"))
	_aurora_reflection(root, Vector3(l.x + SnowMap.CENTER.x, SnowMap.ICE_Y + 0.05, l.y + SnowMap.CENTER.y), Vector2(62.0, 40.0), 0.08, 1.25, 1.5)
	var ll := _glow(Vector3(l.x + SnowMap.CENTER.x, SnowMap.ICE_Y + 6.5, l.y - 2.0 + SnowMap.CENTER.y), "#3aeec8", 1.5, 34.0)
	_aurora_lights.append([ll, 1.4, 3.8])

	# 3. Picos de Gelo: cortinas luminosas coroando o anel de cristais.
	var p := SnowMap.CRYSTALS
	_aurora_curtain(root, [
		_w(p.x - 13, p.y + 3, 1.4), _w(p.x - 5, p.y - 4, 1.8), _w(p.x + 5, p.y - 5, 1.9), _w(p.x + 14, p.y + 2, 1.5),
	], 11.0, 1.35, 3.4, Color("#14f5a8"), Color("#28d2ff"), Color("#a44cff"))
	_aurora_curtain(root, [
		_w(p.x - 16, p.y - 5, 3.6), _w(p.x, p.y - 11, 4.2), _w(p.x + 16, p.y - 4, 3.6),
	], 12.5, 1.15, 0.9, Color("#24f5c2"), Color("#3cd6ff"), Color("#b858ff"))
	_aurora_reflection(root, _w(p.x, p.y, 0.12), Vector2(24.0, 22.0), -0.15, 1.1, 3.1)
	var pl := _glow(_w(p.x, p.y - 3.0, 8.0), "#46e8ff", 1.8, 30.0)
	_aurora_lights.append([pl, 1.6, 4.2])

	# 4. Paredão do Cervo: véu esmeralda-ciano erguendo-se logo acima da falésia de gelo.
	var m := SnowMap.MURAL
	_aurora_curtain(root, [
		_w(m.x - 12, m.y - 9, 3.8), _w(m.x - 2, m.y - 6, 4.2), _w(m.x + 9, m.y - 9, 3.8),
	], 10.5, 1.15, 4.5, Color("#1ef5b4"), Color("#38d6ff"), Color("#8e54ff"))

	# 5. Enseada Turquesa / Cais do Gelo: aurora sobre as águas e icebergs do fiorde.
	var b := SnowMap.BAY
	_aurora_curtain(root, [
		Vector3(b.x - 18 + SnowMap.CENTER.x, 1.9, b.y - 9 + SnowMap.CENTER.y),
		Vector3(b.x - 4 + SnowMap.CENTER.x, 2.4, b.y - 14 + SnowMap.CENTER.y),
		Vector3(b.x + 12 + SnowMap.CENTER.x, 2.0, b.y - 8 + SnowMap.CENTER.y),
	], 10.5, 1.1, 5.2, Color("#14f5a4"), Color("#28d4ff"), Color("#944eff"))
	_aurora_reflection(root, Vector3(b.x - 4.0 + SnowMap.CENTER.x, SnowMap.WATER_Y + 0.06, b.y + 2.0 + SnowMap.CENTER.y), Vector2(36.0, 28.0), -0.2, 0.95, 5.0)


## Cortina 3D ondulada de Aurora Boreal (inclinada suavemente para ser visível na câmera isométrica).
func _aurora_curtain(root: Node3D, points: Array, height: float, strength: float, phase: float, col_low: Color, col_mid: Color, col_high: Color) -> void:
	var segs_u := 44
	var segs_v := 6
	var curve: Array[Vector3] = []
	for i in segs_u + 1:
		var t := float(i) / segs_u * (points.size() - 1)
		var k := mini(int(t), points.size() - 2)
		var u := t - k
		var p0: Vector3 = points[maxi(k - 1, 0)]
		var p1: Vector3 = points[k]
		var p2: Vector3 = points[k + 1]
		var p3: Vector3 = points[mini(k + 2, points.size() - 1)]
		curve.append(p1.cubic_interpolate(p2, p0, p3, u))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tilt := Vector3(-0.24, 1.0, -0.24).normalized() * height
	for iu in segs_u:
		var u0 := float(iu) / segs_u
		var u1 := float(iu + 1) / segs_u
		for iv in segs_v:
			var v0 := float(iv) / segs_v
			var v1 := float(iv + 1) / segs_v
			var a := curve[iu] + tilt * v0
			var b := curve[iu + 1] + tilt * v0
			var c := curve[iu] + tilt * v1
			var d := curve[iu + 1] + tilt * v1
			st.set_uv(Vector2(u0, v0)); st.set_normal(Vector3.UP); st.add_vertex(a)
			st.set_uv(Vector2(u1, v0)); st.set_normal(Vector3.UP); st.add_vertex(b)
			st.set_uv(Vector2(u0, v1)); st.set_normal(Vector3.UP); st.add_vertex(c)
			st.set_uv(Vector2(u1, v0)); st.set_normal(Vector3.UP); st.add_vertex(b)
			st.set_uv(Vector2(u1, v1)); st.set_normal(Vector3.UP); st.add_vertex(d)
			st.set_uv(Vector2(u0, v1)); st.set_normal(Vector3.UP); st.add_vertex(c)
	var mat := ShaderMaterial.new()
	mat.shader = AuroraShader
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("phase", phase)
	mat.set_shader_parameter("reflect_mode", 0.0)
	mat.set_shader_parameter("color_low", col_low)
	mat.set_shader_parameter("color_mid", col_mid)
	mat.set_shader_parameter("color_high", col_high)
	_aurora_mats.append(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	root.add_child(mi)


## Reflexo suave de aurora pairando rente ao gelo ou estrado rúnico.
func _aurora_reflection(root: Node3D, at: Vector3, size: Vector2, yaw: float, strength: float, phase: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	var mat := ShaderMaterial.new()
	mat.shader = AuroraShader
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("phase", phase)
	mat.set_shader_parameter("reflect_mode", 1.0)
	_aurora_mats.append(mat)
	var mi := _mesh(root, plane, mat, at, yaw)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 180.0


## Névoa baixa gelada nos vales, cachoeira congelada, forte e santuário.
func _frost_mists() -> void:
	var root := _part("FrostMists")
	var spots: Array = [
		[_w(-4.0, -64.0, 0.9), Vector2(26.0, 22.0), Color("#bfe8ff"), 0.42],
		[_w(SnowMap.SANCTUARY.x, SnowMap.SANCTUARY.y, 0.75), Vector2(26.0, 26.0), Color("#8cf5de"), 0.36],
		[_w(SnowMap.CASTLE.x, SnowMap.CASTLE.y, 0.85), Vector2(28.0, 26.0), Color("#a8c8e8"), 0.34],
		[Vector3(SnowMap.LAKE.x + SnowMap.CENTER.x, SnowMap.ICE_Y + 0.55, SnowMap.LAKE.y - 10.0 + SnowMap.CENTER.y), Vector2(46.0, 28.0), Color("#b4e6f8"), 0.30],
	]
	for sp: Array in spots:
		var plane := PlaneMesh.new()
		plane.size = sp[1] as Vector2
		var mat := ShaderMaterial.new()
		mat.shader = MistShader
		mat.set_shader_parameter("tone", sp[2] as Color)
		mat.set_shader_parameter("strength", float(sp[3]))
		_mist_mats.append(mat)
		var mi := _mesh(root, plane, mat, sp[0] as Vector3)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 150.0


func _lake_dressing() -> void:
	var root := _part("Lake")
	# Buraco de pesca com banquinho, varas e lampião.
	var hole := _w(-8, 38)
	Craft.lathe(root, Craft.mat("glass", "#0c5570"), [Vector2(0, 0.02), Vector2(0.62, 0.02)], hole, 16)
	Craft.tube(root, Kit.mat(SNOW), Craft.circle_points(Vector3(0, 0.05, 0), 0.74, 0.0, TAU, 16), 0.15, 6, hole)
	Craft.block(root, Kit.mat(LOGS[2], 0.2), Vector3(0.8, 0.1, 0.45), hole + Vector3(-1.5, 0.48, 0.2), Vector3(0, 80, 0), 0.03)
	for s: float in [-0.28, 0.28]:
		Craft.block(root, Kit.mat(LOGS[1], 0.0), Vector3(0.35, 0.45, 0.08), hole + Vector3(-1.5, 0.23, 0.2 + s), Vector3.ZERO, 0.02)
	Craft.tube(root, Kit.mat(LOGS[0], 0.0), [hole + Vector3(-1.0, 0.1, -0.5), hole + Vector3(-0.1, 1.2, -0.1), hole + Vector3(0.25, 1.35, 0)], [0.045, 0.03, 0.015], 5)
	Craft.tube(root, Craft.mat("cloth", "#e8eef4"), [hole + Vector3(0.25, 1.35, 0), hole + Vector3(0.1, 0.05, 0.02)], 0.008, 3)
	Craft.barrel(root, hole + Vector3(-1.4, 0, -1.4), 0.7, true)
	Craft.lamp_post(root, _w(-12.0, 35.5), hole)
	_night_light(_w(-12.0, 35.5, 3.1), 10.0)
	# Passarela/mirante de madeira avançando sobre a margem oeste do lago.
	var jetty := Craft.node(root, Vector3(-22.5 + SnowMap.CENTER.x, SnowMap.ICE_Y + 0.36, 33.5 + SnowMap.CENTER.y), 0.08)
	for i in 16:
		Craft.block(jetty, Kit.mat(LOGS[i % 3], 0.35), Vector3(0.42, 0.12, 2.6), Vector3(0.3 + i * 0.45, 0.0, 0.0), Vector3.ZERO, 0.03)
	for px: float in [0.6, 3.4, 6.8]:
		for sz: float in [-1.18, 1.18]:
			Craft.tube(jetty, Kit.mat(LOGS[1], 0.25), [Vector3(px, -0.65, sz), Vector3(px, 0.92, sz)], 0.09, 6)
	for sz: float in [-1.18, 1.18]:
		Craft.tube(jetty, Kit.mat(LOGS[0], 0.35), [Vector3(0.6, 0.85, sz), Vector3(6.8, 0.85, sz)], 0.06, 5)
	Craft.lamp_post(jetty, Vector3(6.6, 0.06, -1.05), Vector3(2.0, 0.06, 0.0))
	_glow(jetty.global_transform * Vector3(6.6, 2.95, -1.0), "#ffbb5c", 2.1, 10.5)
	Craft.solid(jetty, Vector3(3.6, -0.1, 0.0), Vector3(7.4, 0.32, 2.6))
	# Pedras rúnicas de aurora na margem norte do lago.
	for rs: Array in [[-5.0, 9.5, 2.1], [11.5, 8.2, 2.4], [25.0, 13.5, 1.9]]:
		var rp := _w(float(rs[0]), float(rs[1]))
		var rh: float = float(rs[2])
		Craft.block(root, Kit.mat("#606e84", 0.85), Vector3(0.95, rh, 0.8), rp + Vector3(0, rh * 0.45, 0), Vector3(0, 18, 0), 0.12)
		Craft.block(root, Kit.mat("#4bf2c4", 0.0, 0.8, 1.15), Vector3(0.18, rh * 0.5, 0.12), rp + Vector3(0.15, rh * 0.5, 0.38), Vector3(0, 18, 0), 0.02)
		Craft.solid(root, rp + Vector3(0, rh * 0.45, 0), Vector3(1.0, rh, 0.9))
	# Placas soltas e lascas na margem.
	for s: Array in [[-30, 18, 2.4], [-26, 48, 1.8], [30, 6, 2.6], [46, 24, 1.8], [22, 57, 1.6], [-15, 4, 2.2], [12, -22, 2.0], [-18, -34, 2.4], [6, -50, 1.8]]:
		if SnowMap.trail_at(float(s[0]), float(s[1]) + SnowMap.CENTER.y) > 4.0:
			var spot := Vector2(s[0], s[1])
			# A lasca de (-26, 48) nascia na boca do iglu: sai de lá, mas o lugar continua
			# contado no mesmo ponto para o resto da mata não mudar.
			var stand := Vector2(-32.5, 45.5) if spot == Vector2(-26, 48) else spot
			_ice_at(root, stand.x, stand.y, float(s[2]) * 1.2, 5)
			_solid_spots[-1][0] = spot
	Craft.bake(root)
	_title(_w(8, 54, 2.6), "Lago Espelhado / Mirror Lake")


# --- Mata, rochas e capim ---------------------------------------------------------------------

## Livre de trilha, gelo, água, ladeira e dos lugares montados.
func _open(p: Vector2, margin: float) -> bool:
	var x := p.x + SnowMap.CENTER.x
	var z := p.y + SnowMap.CENTER.y
	if SnowMap.trail_at(x, z) < 1.9 + margin or SnowMap.ice_at(x, z) < 0.8 + margin * 0.6:
		return false
	if SnowMap.height_at(x, z) < 0.45 or WorldTerrain.normal_at(x, z).y < 0.86:
		return false
	for s: Array in _solid_spots:
		if p.distance_to(s[0]) < float(s[1]) + margin * 0.4:
			return false
	return true


## Lugares onde a mata sorteada atravessava uma construção: (x, raio, z).
const BUILT: Array[Vector3] = [Vector3(-91.0, 3.2, -823.6), Vector3(-65.1, 2.6, -769.2), Vector3(-118.8, 2.6, -803.3), Vector3(-99.8, 2.6, -928.4), Vector3(-26.2, 3.8, -814.2),
	Vector3(-113.0, 4.2, -843.0), Vector3(-90.3, 4.0, -879.3)]


func _wilds() -> void:
	_solid_spots.append([SnowMap.ALTAR, 11.0])   # boca do Altar do Inverno (cave_ice.gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 60622
	var woods := FastNoiseLite.new()
	woods.seed = 4101
	woods.frequency = 0.019
	var leaf := Kit.mat("#ffffff", 0.12, 0.0, 0.0, 0.07)
	var frost := Kit.mat("#ffffff", 0.4, 0.0, 0.05, 0.10)
	var stone := Kit.mat("#ffffff", 0.9)
	var blade := Kit.mat("#ffffff", 0.0, 0.0, 0.06, 0.05)
	var kinds := {}   # nome: [malha, material, alcance, sombra, raio da colisão]
	for i in 4:
		kinds["pine%d" % i] = [Kit.pine(100 + i, [8.6, 7.0, 10.2, 5.4][i], [2.35, 2.1, 2.5, 1.75][i], [8, 7, 9, 6][i]), leaf, 130.0, true, 0.42]
	for i in 2:
		kinds["sapling%d" % i] = [Kit.pine(140 + i, 2.6 + i * 0.7, 1.05 + i * 0.15, 5), leaf, 90.0, true, 0.0]
	for i in 3:
		kinds["frost%d" % i] = [Kit.frost_tree(200 + i, 6.6 + i * 0.9), frost, 130.0, true, 0.38]
	for i in 2:
		kinds["bare%d" % i] = [Kit.bare_tree(300 + i, 6.0 + i), stone, 110.0, true, 0.3]
	for i in 4:
		kinds["rock%d" % i] = [Kit.rocks(400 + i, 1.5, 3 + i % 3, 0.75 + i * 0.12), stone, 130.0, true, 1.35]
	# Pack de inverno: árvores mortas, bétulas secas, pedras quebradas, toco e tronco.
	var broken := Kit.mat("#ffffff", 0.35)
	for piece: String in ["dead0", "dead1", "dead2", "dead3", "dead4", "birch0", "birch1", "birch2"]:
		kinds[piece] = [Kit.pack(piece), broken, 120.0, true, 0.32]
	for i in 5:
		kinds["boulder%d" % i] = [Kit.pack("boulder%d" % i), broken, 120.0, true, 1.0]
	kinds["stump"] = [Kit.pack("stump"), broken, 100.5, true, 0.55]
	for i in 2:
		kinds["ice%d" % i] = [Kit.shards(500 + i, 2.4, 5), Kit.mat("#ffffff", 0.8, 1.0, 0.10), 120.0, true, 0.8]
		kinds["bush%d" % i] = [Kit.bush(600 + i), leaf, 70.0, true, 0.0]
		kinds["pebble%d" % i] = [Kit.rocks(700 + i, 0.42, 3, 0.6), stone, 60.0, false, 0.0]
	kinds["grass0"] = [Kit.frost_grass(800), blade, 46.0, false, 0.0]
	kinds["grass1"] = [Kit.frost_grass(801), blade, 46.0, false, 0.0]
	kinds["flower"] = [Kit.frost_grass(802, true), blade, 46.0, false, 0.0]
	var chunks := {}
	var put := func(kind: String, p: Vector2, size: float) -> void:
		var key := "%s|%d|%d" % [kind, floori(p.x / 40.0), floori(p.y / 40.0)]
		if not chunks.has(key):
			chunks[key] = []
		var up := Vector3.UP.lerp(WorldTerrain.normal_at(p.x, p.y + SnowMap.CENTER.y), 0.25 if float(kinds[kind][2]) > 100.0 else 0.9).normalized()
		var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
		(chunks[key] as Array).append(Transform3D(basis.scaled(Vector3.ONE * size), _w(p.x, p.y, -0.06 if float(kinds[kind][2]) > 100.0 else -0.06 + 0.8 * SnowMap.depth_at(p.x + SnowMap.CENTER.x, p.y + SnowMap.CENTER.y))))
	# Árvores e pedras numa grade sorteada.
	var x := -140.0
	while x < 140.0:
		var z := -160.0
		while z < 160.0:
			var p := Vector2(x + rng.randf_range(-1.8, 1.8), z + rng.randf_range(-1.8, 1.8))
			z += 4.4
			var roll := rng.randf()
			var pick := rng.randi()
			var size := rng.randf_range(0.82, 1.2)
			var dense := woods.get_noise_2d(p.x, p.y)
			# Matas fechadas: oeste e sudoeste de pinheiro; o nordeste, de geada.
			var west := clampf((-20.0 - p.x) / 60.0, 0.0, 1.0) * clampf((p.y + 90.0) / 60.0, 0.0, 1.0)
			var chance := clampf(0.20 + dense * 0.75 + west * 0.28, 0.02, 0.78)
			var icy := p.y < -62.0 or (p.x > 40.0 and p.y < 10.0)
			if roll < chance:
				if not _open(p, 2.0):
					continue
				if pick % 13 == 5:
					put.call("dead%d" % (pick / 13 % 5), p, size)
				elif icy and pick % 7 == 3:
					put.call("birch%d" % (pick / 7 % 3), p, size)
				elif icy:
					put.call(("frost%d" % (pick % 3)) if pick % 5 < 3 else ("pine%d" % (pick % 4)), p, size)
				else:
					put.call(("frost%d" % (pick % 3)) if pick % 11 == 0 else (("sapling%d" % (pick % 2)) if pick % 6 == 0 else ("pine%d" % (pick % 4))), p, size)
			elif roll > 0.955 and _open(p, 2.6):
				put.call(("ice%d" % (pick % 2)) if icy and pick % 2 == 0 else (("boulder%d" % (pick / 4 % 5)) if pick % 4 < 2 else ("rock%d" % (pick % 4))), p, rng.randf_range(0.7, 1.5))
			elif roll > 0.925 and _open(p, 2.0):
				put.call(["dead0", "dead1", "dead2", "dead3", "dead4", "bare0", "bare1", "stump", "birch1", "stump"][pick % 10], p, size)
		x += 4.4
	# Moitas, capim e pedrinhas, em grupos.
	for i in 1500:
		var p := Vector2(rng.randf_range(-126, 126), rng.randf_range(-146, 146))
		if not _open(p, 0.2):
			continue
		var roll := rng.randf()
		if roll < 0.22:
			put.call("bush%d" % (i % 2), p, rng.randf_range(0.7, 1.35))
		elif roll < 0.36:
			for k in 3:
				put.call("pebble%d" % (k % 2), p + Vector2(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.9, 0.9)), rng.randf_range(0.5, 1.3))
		else:
			for k in rng.randi_range(3, 7):
				var q := p + Vector2(rng.randfn(0, 1.1), rng.randfn(0, 1.1))
				if _open(q, -0.4):
					put.call("flower" if roll > 0.93 else "grass%d" % (k % 2), q, rng.randf_range(0.8, 1.6))
	var root := _part("SnowWilds")
	var body := StaticBody3D.new()
	body.name = "SnowWildsBody"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	var wilds := get_tree().get_first_node_in_group("wilds")
	for key: String in chunks:
		var kind := key.get_slice("|", 0)
		var res := "stone" if kind.begins_with("rock") or kind.begins_with("boulder") else \
				("wood" if kind.trim_suffix(kind[-1]) in ["pine", "frost", "bare", "dead", "birch"] or kind == "stump" else "")
		var info: Array = kinds[kind]
		# O sorteio não muda; só não nasce o que cairia dentro de uma construção.
		var frames: Array = (chunks[key] as Array).filter(func(t: Transform3D) -> bool:
			return float(info[4]) <= 0.0 or not BUILT.any(func(b: Vector3) -> bool: return Vector2(t.origin.x - b.x, t.origin.z - b.z).length() < b.y))
		if frames.is_empty():
			continue
		# Origem no meio do bloco, para o corte por distância valer bloco a bloco.
		var mid := Vector3((float(key.get_slice("|", 1)) + 0.5) * 40.0 + SnowMap.CENTER.x, 0, (float(key.get_slice("|", 2)) + 0.5) * 40.0 + SnowMap.CENTER.y)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = info[0]
		mm.instance_count = frames.size()
		for i in frames.size():
			var t: Transform3D = frames[i]
			var col: CollisionShape3D = null
			if float(info[4]) > 0.0:
				var shape := CylinderShape3D.new()
				shape.radius = float(info[4]) * t.basis.x.length()
				shape.height = 4.0
				col = CollisionShape3D.new()
				col.shape = shape
				col.position = t.origin + Vector3(0, 1.6, 0)
				body.add_child(col)
			if not res.is_empty() and wilds != null:
				wilds.call("adopt", "snow_%s|%d" % [key, i], res, t, mid, mm, i, col, float(info[4]) * t.basis.x.length() + 1.25,
						2 if kind == "stump" else (3 if kind.begins_with("dead") else 4), kind == "stump")
			t.origin -= mid
			mm.set_instance_transform(i, t)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = info[1]
		node.position = mid
		node.visibility_range_end = float(info[2])
		if not bool(info[3]):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
