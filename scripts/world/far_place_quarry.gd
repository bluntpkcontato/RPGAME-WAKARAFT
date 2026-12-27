extends "res://scripts/world/far_place.gd"
## Mina Desabada (antiga pedreira cinza, x=38, z=-36) + Vila Destruída dos Mineiros
## (toda a faixa cinza-clara da serra entre z=-64 e z=-158, até a Passagem Gélida):
##  - Boca da galeria soterrada, trilhos retorcidos, vagonetes tombados, galpão e guindaste;
##  - Grande fundição desabada e viaduto/calha de minério destruída (z ≈ -76);
##  - Vilarejo arrasado dos mineiros: alojamentos com telhados caídos, refeitório em ruínas,
##    casa do capataz esmagada por um deslizamento, poço quebrado, carroça tombada e baú (z ≈ -100);
##  - Cratera de cristal, torre/posto de sondagem destruído e braseiro de aviso (z ≈ -136).


func _build() -> void:
	_collapsed_portal()
	await WorldBuild.breathe()
	_rails_and_carts()
	await WorldBuild.breathe()
	_smashed_shed()
	await WorldBuild.breathe()
	_broken_hoist_and_camp()
	await WorldBuild.breathe()
	_ridge_foundry_and_chute()
	await WorldBuild.breathe()
	_ridge_destroyed_village()
	await WorldBuild.breathe()
	_ridge_crystal_crater_and_outpost()
	await WorldBuild.breathe()
	_chest("CollapsedMineCache", _g(32.2, -41.0, 0.04), 0.75, 12,
		"Abrir o baú dos mineiros · 12 essências / Open the miners' chest · 12 essence")
	_chest("ShatteredRidgeCache", _g(43.2, -100.8, 0.04), -0.9, 14,
		"Abrir o cofre da vila destruída · 14 essências / Open the ruined village chest · 14 essence")
	_title(_g(38.5, -43.5, 4.8), "Mina Desabada / Collapsed Mine")
	await WorldBuild.breathe()
	_title(_g(33.0, -98.0, 4.6), "Vila dos Mineiros (Ruínas) / Miners' Ruins")
	await WorldBuild.breathe()


# --- 1. Boca da Mina Soterrada (x=38.5, z=-45.5) ------------------------------

func _collapsed_portal() -> void:
	var root := _part("CollapsedPortal")
	var at := _g(38.5, -45.5)
	var wood := Craft.mat("wood", "#5e402a")
	var charred := Craft.mat("wood", "#3c2a1e")
	var stones := ["#6d6c69", "#5c5b59", "#7d7a73"]
	var iron := Craft.mat("iron", "#3b3e44")

	for side: float in [-1.0, 1.0]:
		for row in 4:
			Craft.block(root, _stone(stones), Vector3(1.5 - float(row) * 0.1, 0.85, 1.8),
				at + Vector3(side * 3.45, 0.42 + float(row) * 0.82, 0.2),
				Vector3(0, _rng.randf_range(-4, 4), side * float(row) * 1.2), 0.1)
		Craft.solid(root, at + Vector3(side * 3.45, 1.7, 0.2), Vector3(1.6, 3.4, 2.0))

	Craft.block(root, wood, Vector3(0.42, 4.1, 0.42), at + Vector3(-2.4, 2.0, 0.85), Vector3(3, 0, -4), 0.04)
	Craft.block(root, charred, Vector3(0.42, 2.8, 0.42), at + Vector3(2.35, 1.35, 0.95), Vector3(-6, 8, 16), 0.04)
	Craft.block(root, wood, Vector3(3.1, 0.42, 0.44), at + Vector3(-1.1, 3.82, 0.85), Vector3(0, 0, -9), 0.04)
	Craft.block(root, charred, Vector3(2.8, 0.40, 0.42), at + Vector3(1.45, 2.95, 1.05), Vector3(5, -6, -26), 0.04)
	Craft.block(root, wood, Vector3(0.24, 1.4, 0.24), at + Vector3(-1.85, 3.35, 0.85), Vector3(0, 0, -45), 0.03)
	Craft.block(root, Craft.mat("wood", "#8c653f"), Vector3(2.4, 0.26, 0.08), at + Vector3(-1.3, 1.45, 1.35), Vector3(0, 8, 12), 0.02)
	Craft.block(root, Craft.mat("wood", "#785535"), Vector3(2.2, 0.24, 0.08), at + Vector3(0.9, 1.15, 1.6), Vector3(0, -10, -16), 0.02)

	var rubble_specs := [
		[-1.6, -0.3, 1.8, 2.4], [0.0, -0.6, 2.5, 3.1], [1.7, -0.2, 2.1, 2.6],
		[-0.8, 0.6, 1.4, 1.8], [0.8, 0.7, 1.6, 2.0], [2.4, 0.9, 1.3, 1.5],
		[-2.6, 1.1, 1.1, 1.3], [0.1, 1.6, 1.0, 1.1],
	]
	for sp: Array in rubble_specs:
		var mi := MeshInstance3D.new()
		mi.mesh = Stylized.rock(_rng.randi() % 3, Vector3(float(sp[2]), float(sp[3]), float(sp[2]) * 0.92), false, Color("#9a9790"))
		mi.position = Vector3(at.x + float(sp[0]), at.y - 0.25, at.z + float(sp[1]))
		mi.rotation.y = _rng.randf() * TAU
		root.add_child(mi)
	Craft.solid(root, at + Vector3(0.0, 1.6, 0.2), Vector3(5.6, 3.2, 3.0))

	_crystals(root, at + Vector3(0.6, 1.2, 1.1), 0.75, true)
	_crystals(root, at + Vector3(-1.5, 0.6, 1.5), 0.55, false)

	Craft.tube(root, iron, [at + Vector3(-2.4, 3.35, 0.85), at + Vector3(-2.4, 3.35, 1.65)], 0.04, 5)
	Craft.tube(root, iron, [at + Vector3(-2.4, 3.35, 1.65), at + Vector3(-2.4, 2.85, 1.65)], 0.025, 5)
	Craft.block(root, Craft.mat("glow", "#ffaa44", 1.9), Vector3(0.24, 0.34, 0.24), at + Vector3(-2.4, 2.68, 1.65), Vector3(6, 18, -8), 0.03)
	_glow(at + Vector3(-2.4, 2.6, 1.85), "#ff9e42", 2.2, 10.0)
	Craft.bake(root)


# --- 2. Trilhos Retorcidos e Vagonetes Tombados -------------------------------

func _rails_and_carts() -> void:
	var root := _part("MineRailsAndCarts")
	var tie_mat := Craft.mat("wood", "#593e2a")
	var rail_mat := Craft.mat("iron", "#4d525c")

	var track: Array[Vector2] = [
		Vector2(38.5, -43.2), Vector2(38.1, -40.5), Vector2(37.4, -37.8),
		Vector2(36.4, -35.0), Vector2(35.6, -32.2), Vector2(35.2, -29.2),
	]
	_build_rail_run(root, track, tie_mat, rail_mat, 2)
	_build_rail_run(root, [Vector2(39.4, -42.6), Vector2(41.6, -41.5), Vector2(43.8, -40.2)], tie_mat, rail_mat, -1)

	var crash_rock := _g(37.5, -37.2, -0.15)
	_rock(root, crash_rock, 1.05)
	Craft.solid(root, crash_rock + Vector3(0, 0.45, 0), Vector3(1.2, 1.1, 1.2))

	_minecart(root, _g(34.2, -33.6, 0.42), 0.55, true)
	var ore_copper := Craft.mat("", "#d07a3c")
	var ore_iron := Craft.mat("iron", "#767d87")
	var ore_crystal := Craft.mat("glow", "#46d0f5", 0.9)
	for i in 12:
		var a := float(i) * 0.65
		var d := 0.9 + float(i % 4) * 0.45
		var sp := _g(34.2 + cos(a) * d + 0.6, -33.6 + sin(a) * d, 0.08)
		var m := ore_crystal if i % 4 == 0 else (ore_copper if i % 2 == 0 else ore_iron)
		Craft.ball(root, m, sp, _rng.randf_range(0.11, 0.22), Vector3(1.2, 0.72, 0.95))

	_minecart(root, _g(43.2, -40.5, 0.22), -0.85, false)
	var crush := _g(43.5, -40.7, 0.45)
	_rock(root, crush, 0.95)
	Craft.solid(root, _g(43.2, -40.5, 0.6), Vector3(1.8, 1.3, 1.6))
	Craft.bake(root)


func _build_rail_run(root: Node3D, pts: Array[Vector2], tie_mat: Material, rail_mat: Material, kink_idx: int) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var seg_len := a.distance_to(b)
		var ties := maxi(2, int(seg_len / 0.85))
		for k in ties:
			var t := (float(k) + 0.5) / float(ties)
			var p2 := a.lerp(b, t)
			var broken := (i == kink_idx and k == 1)
			Craft.block(root, tie_mat, Vector3(1.28, 0.09, 0.18),
				_g(p2.x, p2.y, 0.04),
				Vector3(0, -rad_to_deg(atan2(dir.y, dir.x)) + 90.0 + (18.0 if broken else _rng.randf_range(-3, 3)), 0), 0.015)
		for s: float in [-0.46, 0.46]:
			var p0 := _g(a.x + side.x * s, a.y + side.y * s, 0.11)
			var p1 := _g(b.x + side.x * s, b.y + side.y * s, 0.11)
			if i == kink_idx and s > 0.0:
				var mid := p0.lerp(p1, 0.5) + Vector3(0.18, 0.48, 0.0)
				Craft.tube(root, rail_mat, [p0, mid, p1 + Vector3(0.25, 0.16, 0.0)], 0.04, 6)
			else:
				Craft.tube(root, rail_mat, [p0, p1], 0.04, 6)


func _minecart(root: Node3D, at: Vector3, yaw: float, tipped: bool) -> void:
	var n := Craft.node(root, at, yaw)
	if tipped:
		n.rotation.z = 1.28
		n.rotation.x = 0.15
	var wood := Craft.mat("wood", "#6e4c32")
	var iron := Craft.mat("iron", "#3d424a")
	Craft.block(n, wood, Vector3(1.12, 0.1, 1.65), Vector3(0, 0.24, 0), Vector3.ZERO, 0.02)
	for sx: float in [-0.56, 0.56]:
		Craft.block(n, wood, Vector3(0.09, 0.68, 1.68), Vector3(sx, 0.58, 0), Vector3(0, 0, sx * -14.0), 0.02)
		Craft.block(n, iron, Vector3(0.12, 0.08, 1.72), Vector3(sx * 1.08, 0.90, 0), Vector3.ZERO, 0.01)
	for sz: float in [-0.82, 0.82]:
		Craft.block(n, wood, Vector3(1.18, 0.68, 0.09), Vector3(0, 0.58, sz), Vector3(sz * 10.0, 0, 0), 0.02)
	for sx: float in [-0.54, 0.54]:
		for sz: float in [-0.5, 0.5]:
			if tipped and sx > 0.0 and sz > 0.0:
				continue
			var wheel := Craft.lathe(n, iron, [Vector2(0.0, -0.04), Vector2(0.22, -0.04), Vector2(0.22, 0.04), Vector2(0.0, 0.04)], Vector3(sx, 0.16, sz), 12)
			wheel.rotation.z = PI * 0.5
	Craft.solid(n, Vector3(0, 0.45, 0), Vector3(1.25, 0.95, 1.75))


# --- 3. Galpão Destruído & Fornalha Fria (Pedreira Baixa) ---------------------

func _smashed_shed() -> void:
	var root := _part("SmashedShed")
	var at := _g(29.8, -35.8)
	var shed := Craft.node(root, at, 0.22)
	var wood := Craft.mat("wood", "#694930")
	var broken := Craft.mat("wood", "#8c6642")
	var stone := Craft.mat("stone", "#686662")
	var iron := Craft.mat("iron", "#3d4148")

	for i in 5:
		Craft.block(shed, broken, Vector3(3.4, 0.08, 0.52),
			Vector3(_rng.randf_range(-0.2, 0.2), 0.05, -1.3 + float(i) * 0.65),
			Vector3(0, _rng.randf_range(-4, 4), 0), 0.015)

	Craft.tube(shed, wood, [Vector3(-1.7, 0, -1.6), Vector3(-1.8, 2.75, -1.6)], [0.13, 0.1], 7)
	Craft.tube(shed, wood, [Vector3(1.7, 0, -1.6), Vector3(1.85, 2.45, -1.6)], [0.13, 0.1], 7)
	Craft.tube(shed, wood, [Vector3(-1.7, 0, 1.5), Vector3(-1.6, 1.15, 1.5)], [0.12, 0.09], 7)
	Craft.tube(shed, wood, [Vector3(1.7, 0, 1.5), Vector3(1.9, 0.72, 1.5)], [0.12, 0.09], 7)
	Craft.solid(shed, Vector3(-1.7, 1.2, -1.6), Vector3(0.4, 2.4, 0.4))
	Craft.solid(shed, Vector3(1.7, 1.2, -1.6), Vector3(0.4, 2.4, 0.4))
	Craft.block(shed, wood, Vector3(4.1, 0.16, 0.16), Vector3(0.0, 2.52, -1.6), Vector3(0, 0, -5), 0.02)
	Craft.block(shed, broken, Vector3(3.8, 0.12, 1.65), Vector3(-0.2, 1.65, -0.35), Vector3(32, -4, -12), 0.02)
	Craft.block(shed, broken, Vector3(2.2, 0.10, 0.9), Vector3(1.1, 0.45, 0.9), Vector3(18, 24, 14), 0.02)

	Craft.block(shed, wood, Vector3(1.8, 0.12, 0.82), Vector3(-0.55, 0.75, -0.7), Vector3(0, 4, -8), 0.02)
	for lx: float in [-1.25, 0.15]:
		Craft.block(shed, wood, Vector3(0.14, 0.76, 0.7), Vector3(lx, 0.36, -0.7))
	Craft.solid(shed, Vector3(-0.55, 0.45, -0.7), Vector3(1.85, 0.9, 0.9))
	var pick := Craft.node(shed, Vector3(-0.3, 0.85, -0.7), 0.5)
	pick.rotation.z = -0.35
	Craft.tube(pick, broken, [Vector3(0, 0, 0), Vector3(0, 0.95, 0)], 0.035, 6)
	Craft.tube(pick, iron, [Vector3(-0.36, 0.08, 0), Vector3(0, 0.16, 0), Vector3(0.36, 0.08, 0)], [0.02, 0.06, 0.02], 6)

	var furn := _g(29.0, -39.6)
	Craft.block(root, stone, Vector3(1.9, 1.5, 1.6), furn + Vector3(0, 0.75, 0), Vector3(0, 14, 0), 0.1)
	Craft.block(root, Craft.mat("stone", "#4a4846"), Vector3(1.05, 1.7, 1.05), furn + Vector3(-0.15, 2.2, -0.15), Vector3(0, 14, -4), 0.08)
	Craft.block(root, Craft.mat("", "#222020"), Vector3(0.75, 0.65, 0.2), furn + Vector3(0.15, 0.42, 0.78), Vector3(0, 14, 0), 0.02)
	Craft.ball(root, Craft.mat("glow", "#d95b24", 0.9), furn + Vector3(0.15, 0.25, 0.75), 0.18, Vector3(1.4, 0.5, 0.8))
	Craft.solid(root, furn + Vector3(0, 1.1, 0), Vector3(2.0, 2.2, 1.7))

	_crate(root, _g(27.8, -32.8, 0.02), 0.6, 0.85)
	Craft.barrel(root, _g(32.5, -37.2, 0.02), 0.9)
	Craft.solid(root, _g(32.5, -37.2, 0.45), Vector3(0.75, 0.9, 0.75))
	Craft.bake(root)


# --- 4. Guindaste Partido & Fogueira Abandonada -------------------------------

func _broken_hoist_and_camp() -> void:
	var root := _part("BrokenHoist")
	var at := _g(45.6, -34.2)
	var n := Craft.node(root, at, -0.65)
	var wood := Craft.mat("wood", "#66462e")
	var iron := Craft.mat("iron", "#3b3e45")
	var rope := Craft.mat("cloth", "#c2aa7c")

	Craft.block(n, Craft.mat("stone", "#6d6a64"), Vector3(1.4, 0.45, 1.4), Vector3(0, 0.22, 0), Vector3.ZERO, 0.08)
	Craft.tube(n, wood, [Vector3(0, 0.3, 0), Vector3(-0.35, 3.85, 0.25)], [0.2, 0.15], 8)
	Craft.tube(n, wood, [Vector3(-0.25, 3.35, 0.2), Vector3(-2.6, 1.85, 0.5)], [0.13, 0.1], 7)
	Craft.tube(n, wood, [Vector3(-0.15, 1.8, 0.1), Vector3(-1.35, 2.6, 0.35)], 0.09, 6)
	Craft.tube(n, rope, [Vector3(-2.55, 1.85, 0.5), Vector3(-2.7, 0.45, 0.65), Vector3(-2.1, 0.1, 1.2)], 0.03, 5)
	Craft.lathe(n, iron, [Vector2(0.05, -0.05), Vector2(0.18, -0.04), Vector2(0.12, 0.0), Vector2(0.18, 0.04), Vector2(0.05, 0.05)], Vector3(-2.5, 1.75, 0.5), 10)
	Craft.solid(n, Vector3(0, 1.8, 0), Vector3(1.2, 3.6, 1.2))
	_crate(root, _g(44.2, -32.2, 0.02), 0.35, 0.9)
	Craft.barrel(root, _g(46.8, -32.0, 0.02), 0.88)
	Craft.solid(root, _g(46.8, -32.0, 0.44), Vector3(0.75, 0.88, 0.75))

	for i in 4:
		var p := _g(45.8, -37.2 + float(i) * 0.38, 0.18)
		Craft.tube(root, wood, [p + Vector3(-1.2, 0, 0), p + Vector3(1.2, 0, 0.15)], 0.16, 7)
	Craft.solid(root, _g(45.8, -36.6, 0.3), Vector3(2.5, 0.65, 1.6))

	var pit := _g(42.5, -29.2, 0.02)
	for i in 8:
		var a := TAU * float(i) / 8.0
		Craft.ball(root, Craft.mat("stone", "#52504d"), pit + Vector3(cos(a) * 0.68, 0.08, sin(a) * 0.68), 0.16)
	Craft.ball(root, Craft.mat("", "#232120"), pit + Vector3(0, 0.06, 0), 0.45, Vector3(1.0, 0.25, 1.0))
	Craft.tube(root, Craft.mat("wood", "#2c221b"), [pit + Vector3(-0.4, 0.08, -0.2), pit + Vector3(0.35, 0.14, 0.25)], 0.07, 6)
	Craft.bake(root)


# ==============================================================================
# 5. SERRA CINZA SUL (z ≈ -84..-66): GRANDE FUNDIÇÃO & VIADUTO DE MINÉRIO
# ==============================================================================

func _ridge_foundry_and_chute() -> void:
	var root := _part("RidgeFoundryAndChute")
	var stones := ["#7b7974", "#686762", "#8e8b84"]
	var wood := Craft.mat("wood", "#5e412c")
	var plank := Craft.mat("wood", "#876342")
	var charred := Craft.mat("wood", "#33261d")
	var iron := Craft.mat("iron", "#3d4047")

	# A) Grande Fundição Destruída (lado oeste da estrada, em 21, -78).
	var f_at := _g(21.0, -78.0)
	var foundry := Craft.node(root, f_at, 0.15)
	# Fundação funda (-1.4 m) para nunca flutuar na encosta da serra.
	Craft.block(foundry, _stone(stones), Vector3(6.8, 1.6, 5.4), Vector3(0, -0.7, 0), Vector3.ZERO, 0.08)
	# Muros de pedra rachados em U (sul aberto para a câmera e para entrar).
	_ruin_wall_seg(foundry, Vector3(0, 0, -2.4), Vector3(6.4, 2.8, 0.75), stones, 3)
	_ruin_wall_seg(foundry, Vector3(-3.0, 0, -0.4), Vector3(0.75, 2.4, 4.2), stones, 3)
	_ruin_wall_seg(foundry, Vector3(3.0, 0, -1.0), Vector3(0.75, 1.6, 2.8), stones, 2)
	Craft.solid(foundry, Vector3(0, 1.4, -2.4), Vector3(6.4, 2.8, 0.85))
	Craft.solid(foundry, Vector3(-3.0, 1.2, -0.4), Vector3(0.85, 2.4, 4.2))
	Craft.solid(foundry, Vector3(3.0, 0.9, -1.0), Vector3(0.85, 1.8, 2.8))
	# Duas chaminés industriais: uma de pé rachada, outra quebrada ao meio com tijolos no chão.
	Craft.block(foundry, Craft.mat("stone", "#52504d"), Vector3(1.5, 5.4, 1.5), Vector3(-2.1, 2.5, -2.2), Vector3(0, 0, -3), 0.09)
	Craft.block(foundry, Craft.mat("stone", "#4a4846"), Vector3(1.5, 2.8, 1.5), Vector3(1.8, 1.2, -2.2), Vector3(4, 6, 8), 0.09)
	Craft.block(foundry, Craft.mat("stone", "#52504d"), Vector3(1.4, 1.2, 1.4), Vector3(2.8, 0.45, 0.6), Vector3(24, 32, -16), 0.09)
	# Caldeirão de fundição rachado com restos de escória e vigas queimadas caídas.
	Craft.lathe(foundry, iron, [Vector2(0.0, 0.0), Vector2(0.85, 0.0), Vector2(1.05, 0.65), Vector2(0.95, 1.05), Vector2(0.8, 1.05), Vector2(0.75, 0.4), Vector2(0.0, 0.4)], Vector3(-0.3, 0.1, -0.4), 14)
	Craft.ball(foundry, Craft.mat("glow", "#e86426", 1.1), Vector3(-0.3, 0.58, -0.4), 0.55, Vector3(1.0, 0.35, 1.0))
	Craft.block(foundry, charred, Vector3(5.6, 0.24, 0.24), Vector3(-0.2, 2.2, -1.1), Vector3(12, 18, -22), 0.03)
	Craft.block(foundry, charred, Vector3(4.4, 0.22, 0.22), Vector3(0.8, 0.95, 0.8), Vector3(-8, -26, 14), 0.03)
	_glow(f_at + Vector3(-0.3, 1.5, -0.3), "#ff7b36", 1.8, 8.5)

	# B) Viaduto & Calha de Minério Destroçada (lado leste da estrada, em 42.5, -76.5).
	var c_at := _g(42.5, -76.5)
	var chute := Craft.node(root, c_at, -0.22)
	Craft.block(chute, _stone(stones), Vector3(5.2, 2.2, 1.8), Vector3(0, 0.2, -2.4), Vector3.ZERO, 0.1)
	Craft.solid(chute, Vector3(0, 1.1, -2.4), Vector3(5.2, 2.2, 1.8))
	# Cavaletes altos de madeira descendo a encosta, com o do meio partido.
	for i in 3:
		var z := -1.0 + float(i) * 2.8
		var tall := lerpf(3.4, 1.5, float(i) / 2.0)
		var tilt := 18.0 if i == 1 else 0.0
		for sx: float in [-1.1, 1.1]:
			Craft.tube(chute, wood, [Vector3(sx, -1.2, z), Vector3(sx * 0.9, tall, z)], 0.14, 7)
		Craft.block(chute, wood, Vector3(2.8, 0.2, 0.22), Vector3(0, tall - 0.15, z), Vector3(0, 0, tilt), 0.03)
		Craft.solid(chute, Vector3(0, tall * 0.5, z), Vector3(2.4, tall, 0.6))
	# Tábuas e trilho caídos descendo pela calha.
	for k in 7:
		var t := float(k) / 6.0
		Craft.block(chute, plank, Vector3(2.1, 0.12, 0.65),
			Vector3(sin(float(k) * 1.3) * 0.25, lerpf(3.3, 0.55, t), lerpf(-1.2, 5.2, t)),
			Vector3(24, _rng.randf_range(-10, 10), _rng.randf_range(-8, 8)), 0.02)
	_minecart(root, _g(44.2, -70.0, 0.35), 1.1, true)
	_crate(root, _g(39.0, -72.0, 0.02), 0.4, 0.9)
	_rock(root, _g(38.0, -79.5, -0.2), 1.3)
	Craft.bake(root)


# ==============================================================================
# 6. VILAREJO ARRASADO DOS MINEIROS (z ≈ -118..-90)
# ==============================================================================

func _ridge_destroyed_village() -> void:
	var root := _part("RidgeDestroyedVillage")
	var stones := ["#84827d", "#706e69", "#97948c"]
	var wood := Craft.mat("wood", "#5e402b")
	var roof := Craft.mat("wood", "#783f2e")
	var charred := Craft.mat("wood", "#38291f")

	# 1) Alojamento Oeste destruído (21.5, -98.0) — telhado afundado, porta torta.
	_ruined_miner_house(root, _g(21.5, -98.0), 0.32, 4.8, 3.8, stones, wood, roof, false)

	# 2) Grande Refeitório / Taverna em Ruínas (45.0, -98.5) — leste da estrada, onde fica o cofre!
	_ruined_miner_house(root, _g(45.0, -98.5), -0.45, 6.2, 4.6, stones, wood, roof, true)
	# Estandarte rasgado da guilda dos mineiros balançando na parede da taverna.
	var ban_a := _g(42.2, -96.4, 3.4)
	_ribbon([ban_a, ban_a + Vector3(0, -0.8, 0.1), ban_a + Vector3(0.05, -1.7, 0.18)], Vector3(1, 0, 0.3), 0.72, "#9c382c", "#d9b45a", 0.09)

	# 3) Casa do Capataz esmagada por um grande deslizamento de rocha (22.0, -114.5).
	var boss_at := _g(22.0, -114.5)
	_ruined_miner_house(root, boss_at, 0.18, 5.2, 4.2, stones, wood, charred, false)
	# Rocha gigante que desceu a serra e atravessou a casa!
	var landslide := MeshInstance3D.new()
	landslide.mesh = Stylized.rock(1, Vector3(3.6, 3.0, 3.2), false, Color("#a39f96"))
	landslide.position = boss_at + Vector3(-0.6, 0.4, -1.2)
	landslide.rotation = Vector3(0.15, 0.9, -0.2)
	root.add_child(landslide)
	Craft.solid(root, boss_at + Vector3(-0.6, 1.5, -1.2), Vector3(3.0, 2.8, 2.8))

	# 4) Praça Quebrada: poço desabado (27.8, -104.5), carroça tombada (37.2, -89.5) e lajes.
	var well := _g(27.8, -104.5)
	Craft.lathe(root, _stone(stones),
		[Vector2(0.0, -0.8), Vector2(1.25, -0.8), Vector2(1.2, 0.75), Vector2(0.92, 0.78), Vector2(0.9, 0.25), Vector2(0.0, 0.25)],
		well, 12)
	Craft.tube(root, wood, [well + Vector3(-1.05, 0.4, 0), well + Vector3(-1.25, 2.1, 0.15)], 0.1, 6)
	Craft.tube(root, wood, [well + Vector3(1.05, 0.4, 0), well + Vector3(1.15, 1.1, -0.1)], 0.1, 6)
	Craft.block(root, roof, Vector3(2.4, 0.12, 1.4), well + Vector3(-0.1, 1.55, 0.05), Vector3(18, 8, -28), 0.03)
	Craft.solid(root, well + Vector3(0, 0.6, 0), Vector3(2.4, 1.2, 2.4))

	_wrecked_wagon(root, _g(37.5, -89.2, 0.18), -0.65)
	for spot: Vector2 in [Vector2(30.5, -93.0), Vector2(34.5, -94.0), Vector2(31.8, -101.5), Vector2(35.8, -102.5), Vector2(33.2, -106.0)]:
		_flag(root, spot.x, spot.y, _rng.randf_range(0.75, 1.15), stones, 6)
	Craft.lamp_post(root, _g(28.5, -95.0), _g(33.0, -96.0))
	Craft.lamp_post(root, _g(38.0, -105.0), _g(33.0, -105.0))
	Craft.bake(root)


func _ruined_miner_house(root: Node3D, at: Vector3, yaw: float, w: float, d: float, stones: Array, wood: Material, roof: Material, has_tables: bool) -> void:
	var n := Craft.node(root, at, yaw)
	# Saia de fundação para acompanhar o relevo da encosta sem flutuar.
	Craft.block(n, _stone(stones), Vector3(w + 0.4, 1.8, d + 0.4), Vector3(0, -0.82, 0), Vector3.ZERO, 0.08)
	# Paredes quebradas (norte e oeste mais preservadas; sul aberto para visão isométrica).
	_ruin_wall_seg(n, Vector3(0, 0, -d * 0.46), Vector3(w, 2.6, 0.58), stones, 3)
	_ruin_wall_seg(n, Vector3(-w * 0.46, 0, -d * 0.08), Vector3(0.58, 2.3, d * 0.78), stones, 3)
	_ruin_wall_seg(n, Vector3(w * 0.46, 0, -d * 0.18), Vector3(0.58, 1.5, d * 0.56), stones, 2)
	Craft.solid(n, Vector3(0, 1.3, -d * 0.46), Vector3(w, 2.6, 0.7))
	Craft.solid(n, Vector3(-w * 0.46, 1.15, -d * 0.08), Vector3(0.7, 2.3, d * 0.8))
	Craft.solid(n, Vector3(w * 0.46, 0.85, -d * 0.18), Vector3(0.7, 1.7, d * 0.6))
	# Chaminé lateral parcialmente quebrada e vigas/telhado desabados.
	Craft.block(n, Craft.mat("stone", "#575552"), Vector3(1.1, 3.6, 1.0), Vector3(-w * 0.34, 1.7, -d * 0.46), Vector3(0, 0, -3), 0.07)
	Craft.block(n, roof, Vector3(w * 0.72, 0.14, d * 0.62), Vector3(-w * 0.14, 2.05, -d * 0.14), Vector3(26, -4, -18), 0.03)
	Craft.block(n, wood, Vector3(w * 0.85, 0.2, 0.2), Vector3(0.3, 1.05, 0.4), Vector3(8, 24, -22), 0.02)
	# Mobília tombada / destroços no chão.
	if has_tables:
		Craft.block(n, wood, Vector3(2.4, 0.12, 1.0), Vector3(-0.6, 0.55, 0.2), Vector3(14, 18, 28), 0.02)
		Craft.barrel(n, Vector3(1.8, 0.08, 0.8), 0.85)
		_crate(n, Vector3(-1.6, 0.08, 1.2), 0.4, 0.82)
	else:
		_crate(n, Vector3(0.8, 0.08, 0.5), 0.7, 0.78)
		Craft.barrel(n, Vector3(-1.1, 0.08, 0.9), 0.8)
	for i in 4:
		Craft.block(n, _stone(stones), Vector3(0.55, 0.38, 0.46),
			Vector3(_rng.randf_range(-w * 0.4, w * 0.4), 0.18, d * 0.45 + _rng.randf_range(-0.3, 0.8)),
			Vector3(6, float(i) * 41.0, -5), 0.07)


func _ruin_wall_seg(parent: Node3D, at: Vector3, dims: Vector3, stones: Array, tiers: int) -> void:
	var h_step := dims.y / float(tiers)
	for t in tiers:
		var shrink := float(t) * 0.32
		Craft.block(parent, _stone(stones),
			Vector3(maxf(dims.x - shrink, 0.55), h_step - 0.03, maxf(dims.z - shrink * 0.25, 0.52)),
			at + Vector3(0, (float(t) + 0.5) * h_step, 0), Vector3(0, _rng.randf_range(-2, 2), 0), 0.07)


func _wrecked_wagon(root: Node3D, at: Vector3, yaw: float) -> void:
	var n := Craft.node(root, at, yaw)
	var wood := Craft.mat("wood", "#785335")
	var dark := Craft.mat("wood", "#4c3220")
	var iron := Craft.mat("iron", "#3d4047")
	# Carroça tombada com uma roda solta e carga espalhada.
	var bed := Craft.node(n, Vector3(0, 0.48, 0))
	bed.rotation_degrees = Vector3(4, 0, -22)
	Craft.block(bed, wood, Vector3(1.65, 0.12, 3.1), Vector3.ZERO, Vector3.ZERO, 0.02)
	for sx: float in [-0.78, 0.78]:
		Craft.block(bed, wood, Vector3(0.1, 0.52, 3.1), Vector3(sx, 0.3, 0), Vector3.ZERO, 0.02)
	for r_spec: Array in [[Vector3(0.92, 0.48, -0.9), 0.0], [Vector3(0.92, 0.48, 0.9), 0.0], [Vector3(-1.85, 0.08, 0.5), 82.0]]:
		var wn := Craft.node(n, r_spec[0])
		wn.rotation_degrees.z = float(r_spec[1])
		Craft.tube(wn, iron, Craft.circle_points(Vector3.ZERO, 0.52, 0.0, TAU, 12).map(func(p: Vector3) -> Vector3: return Vector3(0, p.x, p.z)), 0.055, 5)
		for k in 4:
			var a := PI * float(k) / 4.0
			Craft.tube(wn, dark, [Vector3(0, -sin(a) * 0.5, -cos(a) * 0.5), Vector3(0, sin(a) * 0.5, cos(a) * 0.5)], 0.03, 4)
	_crate(n, Vector3(-1.35, 0.0, -1.2), 0.4, 0.75)
	Craft.barrel(n, Vector3(-1.45, 0.0, 1.45), 0.85)
	Craft.solid(n, Vector3(0, 0.65, 0), Vector3(2.0, 1.3, 3.2))


# ==============================================================================
# 7. SERRA CINZA NORTE (z ≈ -156..-124): CRATERA DE CRISTAL & POSTO DESTRUÍDO
# ==============================================================================

func _ridge_crystal_crater_and_outpost() -> void:
	var root := _part("RidgeCraterAndOutpost")
	var wood := Craft.mat("wood", "#5e412b")
	var stones := ["#7d7d78", "#696a66", "#91918b"]

	# A) Cratera do Tremor / Fenda de Cristal (18.5, -138.0, lado oeste da trilha).
	var cr := _g(18.5, -138.0)
	for i in 9:
		var a := TAU * float(i) / 9.0
		var r := 4.0 + (i % 2) * 1.1
		var p := _g(cr.x + cos(a) * r, cr.z + sin(a) * r, -0.3)
		var mi := MeshInstance3D.new()
		mi.mesh = Stylized.rock(i % 3, Vector3(2.2, 2.0, 1.9), false, Color("#a0a29d"))
		mi.position = p
		mi.rotation = Vector3(sin(a) * 0.35, a, -cos(a) * 0.35)
		root.add_child(mi)
		Craft.solid(root, p + Vector3(0, 0.9, 0), Vector3(1.7, 1.8, 1.6))
	# Núcleo de cristais azul-gelo partidos no meio da cratera + viga/broca quebrada!
	_crystals(root, cr + Vector3(0, 0.0, 0), 1.45, true)
	_crystals(root, _g(cr.x + 1.8, cr.z - 1.4), 0.85, false)
	_crystals(root, _g(cr.x - 1.9, cr.z + 1.5), 0.75, false)
	Craft.tube(root, wood, [cr + Vector3(-2.6, 0.1, 2.2), cr + Vector3(-0.6, 1.65, 0.4)], 0.14, 7)

	# B) Posto de Sondagem & Torre de Vigia Destruída (42.5, -131.5, leste da trilha).
	var op := _g(42.5, -131.5)
	var post := Craft.node(root, op, -0.35)
	Craft.block(post, _stone(stones), Vector3(4.2, 1.8, 4.2), Vector3(-1.4, -0.8, -1.2), Vector3.ZERO, 0.08)
	_ruin_wall_seg(post, Vector3(-1.4, 0, -3.0), Vector3(3.8, 3.2, 0.75), stones, 4)
	_ruin_wall_seg(post, Vector3(-3.0, 0, -1.2), Vector3(0.75, 2.5, 3.6), stones, 3)
	Craft.solid(post, Vector3(-1.4, 1.5, -3.0), Vector3(3.8, 3.0, 0.85))
	Craft.solid(post, Vector3(-3.0, 1.25, -1.2), Vector3(0.85, 2.5, 3.6))
	# Tripé de sondagem quebrado + tenda rasgada + caixotes de amostras.
	Craft.tube(post, wood, [Vector3(1.2, -0.3, -0.8), Vector3(2.2, 2.65, 0.0)], 0.1, 6)
	Craft.tube(post, wood, [Vector3(3.2, -0.3, -0.8), Vector3(2.2, 2.65, 0.0)], 0.1, 6)
	Craft.tube(post, wood, [Vector3(2.3, -0.3, 1.3), Vector3(2.2, 2.65, 0.0)], 0.1, 6)
	Craft.solid(post, Vector3(2.2, 1.2, 0.0), Vector3(1.6, 2.4, 1.6))
	_crate(root, _g(44.2, -129.0, 0.02), -0.5, 0.85)
	Craft.barrel(root, _g(39.8, -129.2, 0.02), 0.88)
	# Braseiro costeiro/serrano ainda aceso marcando a estrada fria até a Passagem Gélida.
	_torch(root, _g(37.2, -133.2), 1.85, true)

	# C) Ruínas menores na entrada norte da faixa cinza (21.5, -158.0 e 38.5, -156.5).
	for mark: Array in [[21.5, -158.0, 0.4], [38.5, -156.5, -0.5]]:
		var mp := _g(mark[0], mark[1])
		var mn := Craft.node(root, mp, mark[2])
		Craft.block(mn, _stone(stones), Vector3(2.8, 1.4, 0.72), Vector3(0, 0.3, 0), Vector3(0, 0, -6), 0.09)
		Craft.block(mn, _stone(stones), Vector3(1.3, 2.4, 0.78), Vector3(-1.1, 0.9, 0), Vector3(0, 0, 4), 0.09)
		Craft.solid(mn, Vector3(0, 1.0, 0), Vector3(2.8, 2.0, 0.9))
	Craft.bake(root)
