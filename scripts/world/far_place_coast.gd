extends "res://scripts/world/far_place.gd"
## Novos pontos de interesse da Costa das Marés:
##  1) Enseada do Naufrágio (praia oeste): galeão encalhado, mastro quebrado,
##     abrigo de madeira à deriva, fogueira, redes, pesca e baú.
##  2) Acampamento das Marés (praia centro-oeste): três cabanas coloridas,
##     fogueira central com cordão de bandeirinhas, píer de pesca, barcos na
##     areia, castelo de areia, poça de maré e baú.
##  3) Mirante dos Rochedos (praia leste): promontório rochoso com escadaria,
##     arco de pedra salgada, braseiro costeiro, mirante com luneta apontada
##     para a Ilha dos Náufragos, rochedos no mar, enseada de pesca e baú.


func _build() -> void:
	_shipwreck_cove()
	await WorldBuild.breathe()
	_tide_camp()
	await WorldBuild.breathe()
	_sea_stack_overlook()
	await WorldBuild.breathe()


# ==============================================================================
# 1. ENSEADA DO NAUFRÁGIO / SHIPWRECK COVE (Praia Oeste)
# ==============================================================================

func _shipwreck_cove() -> void:
	var c := FarMap.WRECK
	_wreck_galleon(Vector2(c.x - 1.5, c.y + 6.0))
	_wreck_camp(Vector2(c.x + 9.0, c.y - 8.5))
	_wreck_shore_rocks(c)
	_chest("ShipwreckCoveCache", _g(c.x - 6.5, c.y - 3.5, 0.04), 0.55, 14,
		"Abrir o baú do naufrágio · 14 essências / Open the shipwreck chest · 14 essence")
	var fish := FishingSpot.new()
	fish.name = "ShipwreckFishing"
	fish.position = _g(c.x - 13.5, c.y + 5.5, 0.06)
	fish.water_dir = Vector3(-0.2, 0.0, 1.0).normalized()
	add_child(fish)
	_title(_g(c.x + 1.0, c.y - 2.0, 3.6), "Enseada do Naufrágio / Shipwreck Cove")


## Galeão encalhado e adernado na areia molhada, com mastro partido e vela rasgada.
func _wreck_galleon(at2: Vector2) -> void:
	var hull_at := _g(at2.x, at2.y, 0.55)
	var hull := _boat(hull_at, 0.62, 13.5, "#6b4730", "#3a6e7c", "full")
	hull.name = "BeachedGalleon"
	hull.rotation.z = 0.24
	hull.rotation.x = -0.06
	_boats.erase(hull)

	var root := _part("WreckDebris")
	var wood := Craft.mat("wood", "#6b4c33")
	var pale := Craft.mat("wood", "#9c7b55")
	var iron := Craft.mat("iron", "#3d4248")
	var rope := Craft.mat("cloth", "#c8b282")

	# Mastro caído na areia ao lado do casco, com verga atravessada.
	var mast_a := _g(at2.x + 4.5, at2.y - 4.2, 0.25)
	var mast_b := _g(at2.x + 11.2, at2.y - 1.5, 0.16)
	Craft.tube(root, wood, [mast_a, mast_a.lerp(mast_b, 0.5) + Vector3(0, 0.08, 0), mast_b], [0.22, 0.18, 0.12], 9)
	Craft.tube(root, wood, [mast_b + Vector3(-1.4, 0.12, -2.1), mast_b + Vector3(1.2, 0.10, 2.2)], 0.09, 7)
	Craft.solid(root, mast_a.lerp(mast_b, 0.5), Vector3(6.2, 0.7, 0.8))

	# Vela caída e rasgada presa à verga (balança com o vento do mar).
	var sail_path := [
		mast_b + Vector3(-0.6, 0.24, -1.5),
		mast_b + Vector3(-0.1, 0.34, -0.4),
		mast_b + Vector3(0.4, 0.26, 0.7),
		mast_b + Vector3(0.9, 0.18, 1.8),
	]
	_ribbon(sail_path, Vector3(0.85, 0.15, -0.45), 1.9, "#e4d8bc", "#3a6e7c", 0.07)

	# Âncora de ferro meio enterrada na areia seca.
	var anc := _g(at2.x + 10.0, at2.y - 5.0, 0.08)
	var anc_n := Craft.node(root, anc, -0.5)
	anc_n.rotation.z = 0.25
	Craft.tube(anc_n, iron, [Vector3(0, 0, -0.8), Vector3(0, 0.35, 1.3)], 0.1, 7)
	Craft.tube(anc_n, iron, [Vector3(-0.65, 0.32, 1.05), Vector3(0.65, 0.32, 1.05)], 0.075, 6)
	Craft.tube(anc_n, iron, Craft.arc_points(Vector3(-0.85, 0.12, -0.3), Vector3(0, 0.02, -1.05), Vector3(0.85, 0.12, -0.3), 10), 0.09, 7)
	Craft.tube(anc_n, iron, Craft.circle_points(Vector3(0, 0.38, 1.48), 0.2, 0.0, TAU, 12), 0.04, 5)
	Craft.solid(anc_n, Vector3(0, 0.3, 0.2), Vector3(1.5, 0.6, 2.0))

	# Carga espalhada pelo naufrágio: caixotes, barris, tábuas quebradas e cordas.
	for sp: Array in [
		[at2.x - 5.2, at2.y - 6.0, 0.3, 0.95], [at2.x - 4.1, at2.y - 6.5, 1.1, 0.8],
		[at2.x + 5.8, at2.y - 7.4, -0.4, 0.9], [at2.x + 7.0, at2.y - 6.9, 0.7, 0.72],
	]:
		_crate(root, _g(sp[0], sp[1], 0.02), sp[2], sp[3])
	for bp: Vector2 in [Vector2(at2.x - 6.3, at2.y - 5.2), Vector2(at2.x + 4.8, at2.y - 7.8), Vector2(at2.x + 8.0, at2.y - 6.2)]:
		var p := _g(bp.x, bp.y, 0.02)
		Craft.barrel(root, p)
		Craft.solid(root, p + Vector3(0, 0.46, 0), Vector3(0.75, 0.92, 0.75))
	for i in 5:
		var px := at2.x + 1.5 + float(i) * 1.15
		var pz := at2.y - 6.6 + sin(float(i) * 1.4) * 1.2
		Craft.block(root, pale, Vector3(0.42, 0.1, 2.3), _g(px, pz, 0.06),
			Vector3(_rng.randf_range(-4, 4), _rng.randf_range(-35, 35), _rng.randf_range(-5, 5)), 0.03)
	_coil(root, _g(at2.x + 3.2, at2.y - 7.0, 0.04))
	Craft.tube(root, rope, [_g(at2.x + 10.0, at2.y - 3.6, 0.18), _g(at2.x + 6.2, at2.y - 2.6, 0.14), _g(at2.x + 2.4, at2.y - 0.8, 0.6)], 0.04, 5)
	Craft.bake(root)


## Abrigo de madeira à deriva, rede entre palmeiras e fogueira de resgate.
func _wreck_camp(at2: Vector2) -> void:
	var root := _part("WreckCamp")
	var wood := Craft.mat("wood", "#78583c")
	var dark := Craft.mat("wood", "#533b28")
	var canvas := Craft.mat("cloth", "#dfd2b4")
	var trim := Craft.mat("cloth", "#386b7a")

	# Abrigo inclinado de lona de vela sobre troncos à deriva.
	var shelter := Craft.node(root, _g(at2.x, at2.y), -0.35)
	for x: float in [-2.1, 2.1]:
		Craft.tube(shelter, wood, [Vector3(x, -0.2, -1.4), Vector3(x, 2.6, -1.4)], [0.1, 0.08], 7)
		Craft.tube(shelter, wood, [Vector3(x, -0.2, 1.4), Vector3(x, 1.75, 1.4)], [0.09, 0.075], 7)
		Craft.solid(shelter, Vector3(x, 1.1, -1.4), Vector3(0.24, 2.2, 0.24))
		Craft.solid(shelter, Vector3(x, 0.85, 1.4), Vector3(0.24, 1.7, 0.24))
	Craft.tube(shelter, dark, [Vector3(-2.35, 2.55, -1.4), Vector3(2.35, 2.55, -1.4)], 0.075, 7)
	Craft.tube(shelter, dark, [Vector3(-2.35, 1.7, 1.4), Vector3(2.35, 1.7, 1.4)], 0.07, 7)
	var rows: Array = []
	for j in 9:
		var v := j / 8.0
		var line: Array = []
		for i in 13:
			var u := i / 12.0
			var p := Vector3(lerpf(-2.25, 2.25, u), lerpf(2.58, 1.72, v), lerpf(-1.55, 1.55, v))
			p.y -= sin(u * PI) * sin(v * PI) * 0.28
			line.append(p)
		rows.append(line)
	Craft.cloth(shelter, canvas, rows)
	# Mesa de cartas náuticas e bancos de caixote sob o abrigo.
	Craft.block(shelter, wood, Vector3(1.9, 0.1, 1.0), Vector3(-0.3, 0.78, -0.1), Vector3.ZERO, 0.03)
	for lx: float in [-0.8, 0.2]:
		Craft.block(shelter, dark, Vector3(0.12, 0.78, 0.85), Vector3(lx, 0.39, -0.1))
	Craft.block(shelter, Craft.mat("cloth", "#f2e5c2"), Vector3(1.1, 0.02, 0.65), Vector3(-0.3, 0.85, -0.1), Vector3(0, 8, 0), 0.005)
	Craft.solid(shelter, Vector3(-0.3, 0.45, -0.1), Vector3(1.95, 0.9, 1.05))
	Craft.sack(shelter, Vector3(1.3, 0.0, -0.6), 1.1)
	Craft.sack(shelter, Vector3(1.65, 0.0, -0.15), 0.95)

	# Fogueira praiana com pedras e toras de assento.
	var fire_p := _g(at2.x - 4.6, at2.y + 3.2, 0.03)
	_beach_fire(root, fire_p, 0.65)
	for bench: Array in [[Vector3(-1.8, 0.16, 1.4), 0.6], [Vector3(1.9, 0.16, 1.3), -0.7]]:
		var bp: Vector3 = fire_p + bench[0]
		var bn := Craft.node(root, bp, bench[1])
		Craft.tube(bn, wood, [Vector3(-1.1, 0.06, 0), Vector3(1.1, 0.06, 0)], 0.2, 7)
		Craft.solid(bn, Vector3(0, 0.12, 0), Vector3(2.2, 0.4, 0.45))

	# Duas palmeiras com rede de descanso esticada entre elas (fundo norte-oeste).
	var p1 := _g(at2.x - 6.6, at2.y - 3.6, -0.05)
	var p2 := _g(at2.x - 2.6, at2.y - 5.4, -0.05)
	_palm(root, p1, 3.8, 6.2)
	_palm(root, p2, 0.6, 5.8)
	_hammock(root, p1 + Vector3(0, 1.55, 0), p2 + Vector3(0, 1.55, 0), trim)
	_net_rack(root, _g(at2.x + 4.4, at2.y + 2.8), 1.1)
	Craft.lamp_post(root, _g(at2.x - 2.2, at2.y + 4.6), fire_p)
	Craft.bake(root)


func _wreck_shore_rocks(c: Vector2) -> void:
	var root := _part("WreckRocks")
	# Espigão rochoso oeste protegendo a enseada e dando ponto firme de pesca.
	for sp: Array in [
		[c.x - 15.5, c.y + 2.5, 1.4], [c.x - 16.8, c.y + 6.0, 1.7], [c.x - 14.5, c.y + 9.2, 1.5],
		[c.x - 11.2, c.y + 10.5, 1.2], [c.x - 18.5, c.y + 11.5, 2.1],
		[c.x + 15.5, c.y + 9.5, 1.4], [c.x + 18.0, c.y + 6.2, 1.1],
	]:
		var at := _g(sp[0], sp[1], -0.25)
		_rock(root, at, float(sp[2]))
		Craft.solid(root, at + Vector3(0, 0.5, 0), Vector3(1.4, 1.5, 1.4) * float(sp[2]))
	for palm: Array in [[c.x - 11.5, c.y - 9.5, 1.8, 6.4], [c.x - 16.0, c.y - 5.0, 4.1, 5.8], [c.x + 15.5, c.y - 4.0, 5.4, 6.2]]:
		_palm(root, _g(palm[0], palm[1], -0.05), palm[2], palm[3])
	Craft.bake(root)


# ==============================================================================
# 2. ACAMPAMENTO DAS MARÉS / TIDE CAMP (Praia Centro-Oeste)
# ==============================================================================

func _tide_camp() -> void:
	var c := FarMap.BEACH_CAMP
	_tide_jetty(c)
	_tide_cabanas(c)
	_tide_shore_details(c)
	_chest("TideCampCache", _g(c.x + 10.0, c.y + 3.5, 0.04), -0.7, 10,
		"Abrir o baú da praia · 10 essências / Open the beach chest · 10 essence")
	var fish := FishingSpot.new()
	fish.name = "TideCampFishing"
	fish.position = Vector3(c.x, DECK_Y + 0.05, c.y + 20.0)
	fish.water_dir = Vector3.BACK
	add_child(fish)
	_title(_g(c.x, c.y - 1.5, 3.4), "Acampamento das Marés / Tide Camp")


## Píer rústico de pesca entrando nas águas rasas turquesa.
func _tide_jetty(c: Vector2) -> void:
	var root := _part("TideJetty")
	var pile := Craft.mat("wood", "#5e4533")
	var z_start := c.y + 7.5   # 313.5
	var z_end := c.y + 20.5    # 326.5
	var length := z_end - z_start
	_deck(root, Vector3(c.x, 0, (z_start + z_end) * 0.5), 3.2, length, false)
	# Rampa da areia para o tablado.
	var ramp := Craft.node(root, Vector3(c.x, (DECK_Y + _g(c.x, z_start - 1.5).y) * 0.5 + 0.02, z_start - 1.1))
	ramp.rotation.x = deg_to_rad(-8.0)
	Craft.solid(ramp, Vector3(0, -0.06, 0), Vector3(3.2, 0.16, 2.6))
	for i in 5:
		Craft.block(ramp, Craft.mat("wood", "#b38756"), Vector3(3.2, 0.1, 0.46), Vector3(0, 0.0, -1.0 + i * 0.5), Vector3.ZERO, 0.02)
	# Estacas com corda nas laterais do píer.
	for sx: float in [-1.5, 1.5]:
		var tops: Array[Vector3] = []
		for z: float in [z_start + 1.0, z_start + 4.5, z_start + 8.0, z_start + 11.5]:
			_pile(root, pile, Vector3(c.x + sx, 0, z), 1.32 + _rng.randf() * 0.15)
			tops.append(Vector3(c.x + sx, 1.18, z))
		_rope_rail(root, tops)
	Craft.lamp_post(root, Vector3(c.x - 1.25, DECK_Y, z_start + 5.5), Vector3(c.x, 0, z_start + 5.5))
	Craft.lamp_post(root, Vector3(c.x + 1.25, DECK_Y, z_end - 2.0), Vector3(c.x, 0, z_end - 2.0))
	Craft.barrel(root, Vector3(c.x - 1.05, DECK_Y, z_end - 1.1), 0.85)
	_coil(root, Vector3(c.x + 0.95, DECK_Y + 0.04, z_start + 9.0))
	_basket_of(root, Vector3(c.x + 1.0, DECK_Y, z_end - 3.6), 0.38, ["#8fb0bd", "#a9bfc7"])
	Craft.bake(root)


## Três cabanas praianas coloridas em arco em volta da fogueira central e bandeirinhas.
func _tide_cabanas(c: Vector2) -> void:
	var root := _part("TideCabanas")
	var fire_at := _g(c.x, c.y + 0.5, 0.03)
	_beach_fire(root, fire_at, 0.72)

	# Bancos de tora em volta da fogueira.
	var log_mat := Craft.mat("wood", "#886445")
	for a_deg: float in [-135.0, -45.0, 45.0, 135.0]:
		var a := deg_to_rad(a_deg)
		var b_at := fire_at + Vector3(cos(a) * 2.5, 0.14, sin(a) * 2.5)
		var bn := Craft.node(root, b_at, -a)
		Craft.tube(bn, log_mat, [Vector3(0, 0.06, -0.85), Vector3(0, 0.06, 0.85)], 0.19, 7)
		Craft.solid(bn, Vector3(0, 0.12, 0), Vector3(0.42, 0.38, 1.75))

	# Três cabanas de lona listrada/colorida abertas para a fogueira e para o mar.
	_beach_cabana(root, _g(c.x - 8.5, c.y - 2.5), 0.45, "#c8523b", "#f0e3c6")
	_beach_cabana(root, _g(c.x - 2.0, c.y - 7.0), 0.06, "#d99a36", "#f2e7cc")
	_beach_cabana(root, _g(c.x + 8.5, c.y - 2.5), -0.45, "#348a86", "#e8e3d2")

	# Mastros de bandeirinhas ao redor do acampamento.
	var post_wood := Craft.mat("wood", "#6b4c33")
	var posts: Array[Vector3] = []
	for pp: Vector2 in [Vector2(c.x - 6.8, c.y + 3.2), Vector2(c.x - 6.4, c.y - 6.6), Vector2(c.x + 5.8, c.y - 6.6), Vector2(c.x + 6.8, c.y + 3.2)]:
		var foot := _g(pp.x, pp.y)
		Craft.tube(root, post_wood, [foot - Vector3(0, 0.25, 0), foot + Vector3(0, 3.6, 0)], [0.11, 0.08], 7)
		Craft.solid(root, foot + Vector3(0, 1.2, 0), Vector3(0.32, 2.4, 0.32))
		posts.append(foot + Vector3(0, 3.45, 0))
	for pair: Array in [[0, 1], [1, 2], [2, 3]]:
		_pennants(root, posts[pair[0]], posts[pair[1]], ["#d9573f", "#f0c240", "#38a39c", "#f3ead4"], 0.65)
	Craft.bake(root)


func _beach_cabana(root: Node3D, at: Vector3, yaw: float, main_hex: String, stripe_hex: String) -> void:
	var n := Craft.node(root, at, yaw)
	var pole := Craft.mat("wood", "#78583c")
	var mat_a := Craft.mat("cloth", main_hex)
	var mat_b := Craft.mat("cloth", stripe_hex)
	for x: float in [-1.8, 1.8]:
		for z: float in [-1.35, 1.35]:
			var h := 2.65 if z < 0.0 else 2.2
			Craft.tube(n, pole, [Vector3(x, -0.2, z), Vector3(x, h + 0.14, z)], [0.075, 0.055], 7)
			Craft.solid(n, Vector3(x, 1.0, z), Vector3(0.2, 2.0, 0.2))
	# Teto em faixas alternadas com barriga leve.
	for band in 5:
		var u0 := float(band) / 5.0
		var u1 := float(band + 1) / 5.0
		var rows: Array = []
		for j in 7:
			var v := j / 6.0
			var line: Array = []
			for k in 4:
				var u := lerpf(u0, u1, k / 3.0)
				var p := Vector3(lerpf(-2.0, 2.0, u), lerpf(2.68, 2.22, v), lerpf(-1.55, 1.55, v))
				p.y -= sin(u * PI) * sin(v * PI) * 0.22 + sin(u * PI) * 0.10
				line.append(p)
			rows.append(line)
		Craft.cloth(n, mat_a if band % 2 == 0 else mat_b, rows)
	# Esteira de palha no chão, mesinha baixa e cesto de frutas.
	Craft.block(n, Craft.mat("cloth", "#d6be86"), Vector3(2.9, 0.05, 1.9), Vector3(0, 0.04, 0.1), Vector3.ZERO, 0.01)
	Craft.block(n, Craft.mat("wood", "#966d46"), Vector3(1.1, 0.08, 0.7), Vector3(0.4, 0.42, -0.15), Vector3.ZERO, 0.02)
	for lx: float in [0.0, 0.8]:
		Craft.block(n, pole, Vector3(0.08, 0.42, 0.56), Vector3(lx, 0.21, -0.15))
	_basket_of(n, Vector3(-0.95, 0.06, -0.3), 0.34, ["#e87838", "#f0c840", "#d44b3c"])
	Craft.solid(n, Vector3(0.4, 0.25, -0.15), Vector3(1.1, 0.5, 0.7))


## Botes na areia, castelo de areia, palmeiras, varal e poça de maré rochosa.
func _tide_shore_details(c: Vector2) -> void:
	for b_spec: Array in [
		[Vector2(c.x - 10.5, c.y + 7.8), 0.65, 4.3, "#8a6642", "#c8523b", 0.22],
		[Vector2(c.x + 11.5, c.y + 7.2), -0.55, 4.5, "#785a3e", "#348a86", -0.20],
	]:
		var p2: Vector2 = b_spec[0]
		var boat := _boat(_g(p2.x, p2.y, 0.38), b_spec[1], b_spec[2], b_spec[3], b_spec[4], "row")
		boat.rotation.z = b_spec[5]
		_boats.erase(boat)

	var root := _part("TideShoreDetails")
	# Castelo de areia com bandeirinhas perto da água.
	var sc := _g(c.x + 5.2, c.y + 6.6, 0.0)
	var sand_m := Craft.mat("", "#d9c290")
	Craft.block(root, sand_m, Vector3(1.25, 0.48, 1.25), sc + Vector3(0, 0.24, 0), Vector3(0, 14, 0), 0.06)
	for sx: float in [-0.55, 0.55]:
		for sz: float in [-0.55, 0.55]:
			var tower_at := sc + Vector3(sx, 0, sz)
			Craft.lathe(root, sand_m, [Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.2, 0.62), Vector2(0.24, 0.66), Vector2(0.0, 0.68)], tower_at, 10)
	Craft.lathe(root, sand_m, [Vector2(0.0, 0.45), Vector2(0.28, 0.45), Vector2(0.22, 0.92), Vector2(0.0, 1.12)], sc, 10)
	Craft.tube(root, Craft.mat("wood", "#6b4c33"), [sc + Vector3(0, 1.05, 0), sc + Vector3(0, 1.48, 0)], 0.018, 5)
	Craft.block(root, Craft.mat("cloth", "#d9573f"), Vector3(0.26, 0.16, 0.02), sc + Vector3(0.13, 1.38, 0), Vector3.ZERO, 0.005)

	# Poça de maré rochosa a leste do píer com pedras e estrelas-do-mar coloridas.
	for rp: Array in [
		[c.x + 13.5, c.y + 11.5, 1.3], [c.x + 15.8, c.y + 13.0, 1.6],
		[c.x + 11.8, c.y + 14.2, 1.0], [c.x + 14.2, c.y + 15.6, 1.2],
		[c.x - 14.5, c.y + 10.5, 1.2],
	]:
		var at := _g(rp[0], rp[1], -0.22)
		_rock(root, at, float(rp[2]))
		Craft.solid(root, at + Vector3(0, 0.45, 0), Vector3(1.3, 1.3, 1.3) * float(rp[2]))
	for i in 5:
		var a := TAU * float(i) / 5.0
		var sp := _g(c.x + 13.6 + cos(a) * 1.4, c.y + 13.2 + sin(a) * 1.2, 0.08)
		Craft.ball(root, Craft.mat("", ["#e8684c", "#e8a83c", "#d66898"][i % 3]), sp, 0.16, Vector3(1.4, 0.32, 1.4))

	# Palmeiras emoldurando o fundo do acampamento (mantendo o sul/leste limpo para a câmera).
	for palm: Array in [
		[c.x - 13.0, c.y - 5.5, 2.2, 6.5], [c.x - 9.2, c.y - 9.8, 4.0, 5.8],
		[c.x + 2.5, c.y - 10.8, 0.9, 6.6], [c.x + 12.2, c.y - 7.5, 5.2, 6.0],
		[c.x + 14.8, c.y - 1.5, 1.4, 5.6],
	]:
		_palm(root, _g(palm[0], palm[1], -0.05), palm[2], palm[3])
	_net_rack(root, _g(c.x - 13.8, c.y + 2.8), 1.3)
	_fish_rack(root, _g(c.x + 13.6, c.y + 2.2))
	Craft.bake(root)


# ==============================================================================
# 3. MIRANTE DOS ROCHEDOS / SEA-STACK OVERLOOK (Praia Leste)
# ==============================================================================

func _sea_stack_overlook() -> void:
	var c := FarMap.HEADLAND
	var top_c := Vector2(c.x + 2.0, c.y + 7.0)  # (106, 321), topo em y = 2.6
	_overlook_stairs_and_terrace(top_c)
	_overlook_arch_and_deck(top_c)
	_overlook_sea_stacks_and_cove(c, top_c)
	_chest("SeaStackCache", Vector3(top_c.x + 3.5, FarMap.HEADLAND_H + 0.08, top_c.y - 0.5), -0.65, 14,
		"Abrir o baú dos rochedos · 14 essências / Open the sea-stack chest · 14 essence")
	var fish := FishingSpot.new()
	fish.name = "SeaStackFishing"
	fish.position = _g(c.x - 12.5, c.y + 12.5, 0.06)
	fish.water_dir = Vector3(0.0, 0.0, 1.0)
	add_child(fish)
	_title(Vector3(top_c.x, FarMap.HEADLAND_H + 4.4, top_c.y - 2.0), "Mirante dos Rochedos / Sea-Stack Overlook")


func _overlook_stairs_and_terrace(top_c: Vector2) -> void:
	var root := _part("OverlookTerrace")
	var stones := ["#9c9484", "#8b8476", "#aba28f", "#7d776a"]
	var top_y := FarMap.HEADLAND_H

	# Escadaria de pedra subindo da praia norte (z=307.5) para o platô (z=313.5).
	var low_y := WorldTerrain.height_at(top_c.x - 3.5, top_c.y - 13.5)
	var count := ceili((top_y - low_y) / 0.22)
	var z_low := top_c.y - 13.5   # 307.5
	var z_top := top_c.y - 7.5    # 313.5
	var sx_mid := top_c.x - 3.5   # 102.5
	var run := (z_top - z_low) / float(count)
	for i in count:
		var y := low_y + (float(i) + 0.5) * (top_y - low_y) / float(count)
		Craft.block(root, _stone(stones), Vector3(3.6, 0.42, run + 0.14),
			Vector3(sx_mid, y - 0.14, z_low + (float(i) + 0.5) * run),
			Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1.5, 1.5), 0), 0.05)
	var slope := Craft.node(root, Vector3(sx_mid, (top_y + low_y) * 0.5, (z_top + z_low) * 0.5))
	slope.rotation.x = -atan2(top_y - low_y, z_top - z_low)
	Craft.solid(slope, Vector3(0, -0.10, 0), Vector3(3.8, 0.36, Vector2(z_top - z_low, top_y - low_y).length() + 0.4))

	# Lajes soltas no topo do promontório formando o pátio do mirante.
	for ring in 4:
		var r := float(ring) * 1.8
		var n := maxi(1, int(TAU * r / 1.85))
		for i in n:
			var a := TAU * float(i) / float(n) + float(ring) * 0.4
			var lx := top_c.x + cos(a) * r
			var lz := top_c.y + sin(a) * r
			var slab := Craft.lathe(root, _stone(stones),
				[Vector2(0.0, -0.2), Vector2(0.85, -0.2), Vector2(0.85, 0.04), Vector2(0.76, 0.09), Vector2(0.0, 0.1)],
				Vector3(lx, top_y, lz), 7)
			slab.rotation.y = _rng.randf() * TAU

	# Mureta baixa quebrada no perímetro leste/norte do platô (lado sul aberto para a vista!).
	for i in 10:
		var a := lerpf(-1.05, 0.85, float(i) / 9.0)
		var mx := top_c.x + cos(a) * 7.2
		var mz := top_c.y + sin(a) * 6.8
		var mh := 0.85 + (i % 3) * 0.18
		Craft.block(root, _stone(stones), Vector3(1.2, mh, 0.85),
			Vector3(mx, top_y + mh * 0.5, mz), Vector3(0, -rad_to_deg(a) + 90.0, 0), 0.1)
		Craft.solid(root, Vector3(mx, top_y + mh * 0.5, mz), Vector3(1.2, mh + 0.3, 0.9))
	Craft.bake(root)


## Arco de pedra antiga, braseiro costeiro e deck de madeira com luneta.
func _overlook_arch_and_deck(top_c: Vector2) -> void:
	var root := _part("OverlookArchAndDeck")
	var top_y := FarMap.HEADLAND_H
	var stones := ["#9c9484", "#8b8476", "#aba28f"]

	# Arco de pedra salgada emoldurando a chegada no topo da escada.
	var arch_pos := Vector3(top_c.x - 1.5, top_y, top_c.y - 5.2)
	var arch_n := Craft.node(root, arch_pos, 0.25)
	for side: float in [-1.0, 1.0]:
		for row in 5:
			Craft.block(arch_n, _stone(stones), Vector3(1.15, 0.68, 1.15),
				Vector3(side * 2.25, 0.35 + float(row) * 0.66, 0), Vector3(0, _rng.randf_range(-3, 3), 0), 0.08)
		Craft.solid(arch_n, Vector3(side * 2.25, 1.8, 0), Vector3(1.2, 3.6, 1.2))
	_voussoirs(arch_n, Vector3(0, 3.2, 0), 1.8, 1.1, 0.0, PI)
	_ivy(arch_n, [[Vector3(-2.3, 2.2, 0.6), Vector3(0, 0, 1), 0.7, 1.2], [Vector3(2.2, 2.6, 0.6), Vector3(0, 0, 1), 0.7, 1.0]], 20.0, "#f3d262")

	# Braseiro monumental na ponta sul do mirante (farol auxiliar dos pescadores).
	_torch(root, Vector3(top_c.x + 1.4, top_y, top_c.y + 5.2), 2.1, true)
	Craft.lamp_post(root, Vector3(top_c.x - 5.4, top_y, top_c.y - 3.6), Vector3(top_c.x, top_y, top_c.y))

	# Deck de madeira projetado a sudoeste apontando para a Ilha dos Náufragos (78, 394).
	var deck_at := Vector3(top_c.x - 5.2, top_y, top_c.y + 2.8)
	var deck := Craft.node(root, deck_at, -0.35)
	var wood_tones := [Craft.mat("wood", "#b38756"), Craft.mat("wood", "#9e7347"), Craft.mat("wood", "#bf9462")]
	var post_mat := Craft.mat("wood", "#5f4330")
	for i in 8:
		Craft.block(deck, wood_tones[i % 3], Vector3(4.2, 0.14, 0.54),
			Vector3(0, 0.04, -2.0 + float(i) * 0.58), Vector3(0, _rng.randf_range(-1.2, 1.2), 0), 0.02)
	Craft.solid(deck, Vector3(0, -0.05, 0), Vector3(4.3, 0.25, 4.8))
	for x: float in [-1.9, 1.9]:
		Craft.tube(deck, post_mat, [Vector3(x, -3.2, 2.1), Vector3(x, 1.15, 2.1)], [0.16, 0.12], 8)
		Craft.tube(deck, post_mat, [Vector3(x, -2.4, -1.8), Vector3(x, 1.1, -1.8)], [0.15, 0.12], 8)
		Craft.solid(deck, Vector3(x, 0.6, 2.1), Vector3(0.3, 1.2, 0.3))
	_rope_rail(deck, [Vector3(-1.9, 1.0, -1.8), Vector3(-1.9, 1.0, 2.1), Vector3(1.9, 1.0, 2.1), Vector3(1.9, 1.0, -1.8)])

	# Luneta de latão sobre tripé de madeira apontada para a Ilha dos Náufragos!
	var spy := Craft.node(deck, Vector3(-0.2, 0.1, 1.15), 0.25)
	for i in 3:
		var a := TAU * float(i) / 3.0
		Craft.tube(spy, post_mat, [Vector3(cos(a) * 0.42, 0.0, sin(a) * 0.42), Vector3(0, 1.28, 0)], 0.045, 6)
	var brass := Craft.mat("iron", "#d4a242")
	var scope := Craft.lathe(spy, brass, [
		Vector2(0.0, -0.45), Vector2(0.06, -0.45), Vector2(0.08, -0.1),
		Vector2(0.11, 0.35), Vector2(0.14, 0.65), Vector2(0.11, 0.65), Vector2(0.0, 0.6),
	], Vector3(0, 1.38, 0), 12)
	scope.rotation.x = PI * 0.5 + 0.14
	Craft.solid(spy, Vector3(0, 0.7, 0), Vector3(0.7, 1.4, 0.7))

	# Barril e caixotes do vigia no deck.
	Craft.barrel(deck, Vector3(1.25, 0.1, -0.9), 0.85)
	_crate(deck, Vector3(1.2, 0.1, 0.2), 0.3, 0.7)
	Craft.bake(root)


## Rochedos no mar (sea-stacks), abrigo de conchas e enseada de pesca ao pé do promontório.
func _overlook_sea_stacks_and_cove(c: Vector2, top_c: Vector2) -> void:
	var root := _part("SeaStacksAndCove")
	# Blocos rochosos abraçando a encosta do promontório.
	for i in 18:
		var a := lerpf(-0.4, PI + 0.5, float(i) / 17.0)
		var r := 8.8 + (i % 3) * 1.4
		var rx := top_c.x + cos(a) * r
		var rz := top_c.y + sin(a) * r
		var sz := _rng.randf_range(1.2, 2.2)
		var at := _g(rx, rz, -0.4)
		_rock(root, at, sz)
		Craft.solid(root, at + Vector3(0, sz * 0.55, 0), Vector3(1.3, 1.5, 1.3) * sz)

	# Grandes rochedos/pilares saindo do mar turquesa (sea-stacks) à frente do mirante!
	for stack: Array in [
		[top_c.x + 12.0, top_c.y + 15.0, 3.2, 4.4],
		[top_c.x - 11.0, top_c.y + 17.5, 2.5, 3.2],
		[top_c.x + 4.5, top_c.y + 23.0, 3.6, 5.2],
		[top_c.x + 19.0, top_c.y + 8.5, 2.3, 2.9],
	]:
		var s_at := Vector3(stack[0], -1.8, stack[1])
		var w := float(stack[2])
		var h := float(stack[3])
		var mi := MeshInstance3D.new()
		mi.mesh = Stylized.rock(_rng.randi() % 3, Vector3(w, h, w * 0.88), false, Color("#cfc4ae"))
		mi.position = s_at
		mi.rotation.y = _rng.randf() * TAU
		root.add_child(mi)
		# Pedras menores na base do rochedo.
		for k in 2:
			_rock(root, s_at + Vector3(_rng.randf_range(-w * 0.6, w * 0.6), 0.3, _rng.randf_range(-w * 0.6, w * 0.6)), _rng.randf_range(0.9, 1.4))
		Craft.solid(root, s_at + Vector3(0, h * 0.5, 0), Vector3(w * 0.85, h, w * 0.85))

	# Pequeno refúgio praiano a oeste do promontório com toldo, redes e cestos de conchas.
	var cove_p := _g(c.x - 11.0, c.y + 6.5)
	_beach_cabana(root, cove_p, 0.35, "#4a6f92", "#ede3cc")
	_net_rack(root, _g(c.x - 15.2, c.y + 9.0), 0.8)
	_basket_of(root, _g(c.x - 9.0, c.y + 9.2), 0.42, ["#f2e6cf", "#e88a6a", "#d9c290"])
	var cove_boat := _boat(_g(c.x - 16.5, c.y + 12.2, 0.38), 0.85, 4.2, "#8a6a46", "#4a6f92", "row")
	cove_boat.rotation.z = 0.24
	_boats.erase(cove_boat)

	for palm: Array in [
		[c.x - 9.0, c.y - 6.0, 2.0, 6.2], [c.x - 15.5, c.y + 1.5, 3.4, 5.8],
		[c.x + 12.0, c.y - 5.5, 0.5, 6.4], [c.x + 15.8, c.y + 1.0, 4.9, 5.6],
	]:
		_palm(root, _g(palm[0], palm[1], -0.05), palm[2], palm[3])
	Craft.bake(root)


# ==============================================================================
# Auxiliares praianos
# ==============================================================================

func _beach_fire(root: Node3D, at: Vector3, flame_size: float) -> void:
	var stone := Craft.mat("stone", "#8e8677")
	var wood := Craft.mat("wood", "#5e412c")
	for i in 10:
		var a := TAU * float(i) / 10.0
		Craft.ball(root, stone, at + Vector3(cos(a) * 0.92, 0.08, sin(a) * 0.92), 0.2, Vector3(1.15, 0.72, 0.95))
	for i in 6:
		var a := TAU * float(i) / 6.0
		Craft.tube(root, wood, [at + Vector3(cos(a) * 0.65, 0.04, sin(a) * 0.65), at + Vector3(-cos(a) * 0.15, 0.45, -sin(a) * 0.15)], [0.09, 0.07], 6)
	Craft.solid(root, at + Vector3(0, 0.3, 0), Vector3(1.4, 0.6, 1.4))
	_fire(at + Vector3(0, 0.18, 0), flame_size)
	_glow(at + Vector3(0, 1.25, 0), "#ff9f42", 2.4, 11.0)


func _hammock(root: Node3D, a: Vector3, b: Vector3, mat: Material) -> void:
	var rope := Craft.mat("cloth", "#c9b384")
	var dir := (b - a).normalized()
	var across := Vector3(-dir.z, 0, dir.x).normalized() * 0.48
	var p_start := a.lerp(b, 0.16)
	var p_end := a.lerp(b, 0.84)
	Craft.tube(root, rope, [a, p_start], 0.025, 5)
	Craft.tube(root, rope, [b, p_end], 0.025, 5)
	var rows: Array = []
	for i in 11:
		var t := float(i) / 10.0
		var sag := sin(t * PI)
		var mid := p_start.lerp(p_end, t) - Vector3(0, sag * 0.58, 0)
		var w := across * (0.25 + sag * 0.85)
		rows.append([mid - w + Vector3(0, 0.12 * sag, 0), mid, mid + w + Vector3(0, 0.12 * sag, 0)])
	Craft.cloth(root, mat, rows)


func _basket_of(root: Node3D, at: Vector3, r: float, colors: Array) -> void:
	Craft.lathe(root, Craft.mat("wood", "#c08a4a"),
		[Vector2(0.0, 0.0), Vector2(r * 0.75, 0.0), Vector2(r, r * 1.1), Vector2(r * 1.12, r * 1.15),
		Vector2(r * 1.12, r * 1.35), Vector2(r * 0.9, r * 1.35), Vector2(r * 0.85, r), Vector2(0.0, r)], at, 14)
	Craft.tube(root, Craft.mat("wood", "#8a5a30"), Craft.circle_points(at + Vector3(0, r * 0.65, 0), r * 0.94, 0.0, TAU, 14), r * 0.08, 5)
	for i in 7:
		var a := TAU * float(i) / 6.0
		var d := Vector3.ZERO if i == 6 else Vector3(cos(a), 0, sin(a)) * r * 0.5
		Craft.ball(root, Craft.mat("", colors[i % colors.size()]), at + d + Vector3(0, r * (1.45 if i == 6 else 1.22), 0), r * 0.34)
