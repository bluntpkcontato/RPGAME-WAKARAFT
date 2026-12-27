extends RefCounted
## Visuais trabalhados dos depósitos de minério (cobre, ferro, cristal e cobre do deserto):
## rocha matriz escura e encorpada, veios metálicos chanfrados com contraste especular,
## pátina de oxidação no cobre e feixes de prismas hexagonais facetados com brilho nos cristais.
##
## Cada combinação (tipo, variante) é montada uma única vez e fundida em malhas em cache
## para manter poucas chamadas de desenho e custo mínimo na carga do mundo.

const LowPoly = preload("res://scripts/core/low_poly.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Stylized = preload("res://scripts/world/stylized_nature.gd")
const CRYSTAL_SHADER = preload("res://shaders/travel_crystal.gdshader")

const VARIANTS := 3

static var _mesh_cache := {}
static var _remains_cache := {}
static var _mat_cache := {}


## Monta o visual completo do depósito dentro de `parent` (normalmente o nó "Visual").
static func build(parent: Node3D, kind: String, index: int) -> void:
	var variant := posmod(index, VARIANTS)
	var entry := _get_variant(kind, variant)

	var root := Node3D.new()
	root.name = "OreDeposit"
	# Rotação determinística sem mexer no gerador compartilhado da fronteira.
	root.rotation.y = fposmod(float(index) * 2.399963, TAU)
	parent.add_child(root)

	var rock_mesh: ArrayMesh = entry["rock"]
	if rock_mesh != null:
		var rock_mi := MeshInstance3D.new()
		rock_mi.name = "HostRock"
		rock_mi.mesh = rock_mesh
		root.add_child(rock_mi)

	var vein_mesh: ArrayMesh = entry["vein"]
	if vein_mesh != null:
		var vein_mi := MeshInstance3D.new()
		vein_mi.name = "MineralVeins"
		vein_mi.mesh = vein_mesh
		root.add_child(vein_mi)

	if kind == "crystal":
		var light := OmniLight3D.new()
		light.name = "CrystalGlow"
		light.position = Vector3(0.0, 0.95, 0.0)
		light.light_color = Color("#5cecf2")
		light.light_energy = 1.05
		light.omni_range = 4.4
		light.omni_attenuation = 1.5
		light.distance_fade_enabled = true
		light.distance_fade_begin = 22.0
		light.distance_fade_length = 8.0
		root.add_child(light)


## Restos do depósito quando esgotado: rocha partida na cor da matriz + lascas do minério.
static func build_remains(parent: Node3D, kind: String) -> void:
	if not _remains_cache.has(kind):
		var temp := Node3D.new()
		_compose_remains(temp, kind)
		_remains_cache[kind] = _merge(temp)
		temp.free()
	var mi := MeshInstance3D.new()
	mi.name = "OreRemains"
	mi.mesh = _remains_cache[kind]
	parent.add_child(mi)


static func _get_variant(kind: String, variant: int) -> Dictionary:
	var key := "%s|%d" % [kind, variant]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var rock_root := Node3D.new()
	var vein_root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) ^ 0x51a7c3

	_build_host_rock(rock_root, kind, variant, rng)
	match kind:
		"copper":
			_build_copper_veins(vein_root, rng)
		"iron":
			_build_iron_veins(vein_root, rng)
		"crystal":
			_build_crystal_cluster(vein_root, rng)
		"sun_copper":
			_build_sun_copper_veins(vein_root, rng)
		_:
			_build_copper_veins(vein_root, rng)

	var entry := {
		"rock": _merge(rock_root),
		"vein": _merge(vein_root),
	}
	rock_root.free()
	vein_root.free()
	_mesh_cache[key] = entry
	return entry


# --- Rocha matriz ------------------------------------------------------------

static func _host_palette(kind: String) -> Dictionary:
	match kind:
		"copper":
			return {"tint": Color("#b5a08b"), "stone": "#78675a", "dark": "#5c4e44"}
		"iron":
			return {"tint": Color("#99a4b4"), "stone": "#646d7a", "dark": "#4b5360"}
		"crystal":
			return {"tint": Color("#7d84a6"), "stone": "#525772", "dark": "#3d4159"}
		"sun_copper":
			return {"tint": Color("#d99366"), "stone": "#9c5e3e", "dark": "#78442c"}
		_:
			return {"tint": Color("#b5ae9e"), "stone": "#787368", "dark": "#5c5850"}


static func _build_host_rock(root: Node3D, kind: String, variant: int, rng: RandomNumberGenerator) -> void:
	var pal := _host_palette(kind)
	var use_quaternius := Stylized.available() and ResourceLoader.exists(Stylized.BASE + "Rock_Medium_1.gltf")
	if use_quaternius:
		var main_size := Vector3(1.42, 0.78, 1.18)
		if kind == "iron":
			main_size = Vector3(1.48, 0.84, 1.22)
		elif kind == "crystal":
			main_size = Vector3(1.38, 0.70, 1.14)
		elif kind == "sun_copper":
			main_size = Vector3(1.44, 0.82, 1.24)
		var main_mi := MeshInstance3D.new()
		main_mi.mesh = Stylized.rock(variant, main_size, false, pal["tint"])
		main_mi.position = Vector3(0.0, -0.04, 0.0)
		root.add_child(main_mi)

		# Contraforte rochoso lateral para dar silhueta assimétrica e volume de afloramento.
		var side_mi := MeshInstance3D.new()
		var side_ang := rng.randf_range(0.4, 2.2)
		side_mi.mesh = Stylized.rock((variant + 1) % 3, Vector3(0.84, 0.56, 0.74), false, (pal["tint"] as Color).darkened(0.14))
		side_mi.position = Vector3(cos(side_ang) * 0.44, -0.05, sin(side_ang) * 0.34)
		side_mi.rotation = Vector3(rng.randf_range(-0.12, 0.12), side_ang + 1.1, rng.randf_range(-0.12, 0.12))
		root.add_child(side_mi)

		# Lascas menores ao pé do afloramento assentando o minério no solo.
		for k in 3:
			var a := side_ang + 1.9 + float(k) * 1.55 + rng.randf_range(-0.25, 0.25)
			var r := rng.randf_range(0.58, 0.80)
			var chip := MeshInstance3D.new()
			chip.mesh = Stylized.rock((variant + k + 2) % 3, Vector3(0.42, 0.26, 0.36) * rng.randf_range(0.85, 1.2), false, (pal["tint"] as Color).darkened(0.08))
			chip.position = Vector3(cos(a) * r, -0.03, sin(a) * r * 0.86)
			chip.rotation.y = rng.randf() * TAU
			root.add_child(chip)
	else:
		var stone_mat := _stone_mat(pal["stone"])
		var dark_mat := _stone_mat(pal["dark"])
		LowPoly.loft(root, stone_mat, [
			Vector4(-0.04, 0.78, 0.66, 0.0),
			Vector4(0.26, 0.72, 0.60, 0.02),
			Vector4(0.58, 0.50, 0.42, -0.03),
			Vector4(0.76, 0.24, 0.20, 0.0),
		], 7, float(variant) * 0.8)
		for k in 3:
			var a := float(k) * TAU / 3.0 + float(variant) * 0.7
			var sub := LowPoly.loft(root, dark_mat, [
				Vector4(-0.04, 0.42, 0.36, 0.0),
				Vector4(0.24, 0.34, 0.28, 0.0),
				Vector4(0.46, 0.12, 0.10, 0.0),
			], 6, a)
			sub.position = Vector3(cos(a) * 0.46, 0.0, sin(a) * 0.36)

	# Anel de pedra escura rachada ao redor do topo onde os veios rasgam a rocha.
	var collar_mat := _stone_mat(pal["dark"])
	for k in 4:
		var a := float(k) * TAU / 4.0 + rng.randf_range(-0.25, 0.25)
		var shard := _chunk_mesh(rng.randf_range(0.18, 0.26), rng.randf_range(0.22, 0.34), 5, rng)
		var mi := MeshInstance3D.new()
		mi.mesh = shard
		mi.material_override = collar_mat
		mi.position = Vector3(cos(a) * 0.34, 0.42, sin(a) * 0.28)
		mi.rotation = Vector3(sin(a) * 0.38, a, -cos(a) * 0.38)
		root.add_child(mi)


# --- Cobre: pepitas chanfradas metálicas + pátina esverdeada (azinhavre) -----

static func _build_copper_veins(root: Node3D, rng: RandomNumberGenerator) -> void:
	var bright := _metal_mat("copper_bright", "#f59d56", 0.80, 0.22, 0.14)
	var deep := _metal_mat("copper_deep", "#c96732", 0.74, 0.30, 0.07)
	var patina := _patina_mat("copper_patina", "#48b899")

	# Coroa de pepitas metálicas largas no alto do afloramento.
	_place_ore_chunk(root, bright, Vector3(0.05, 0.64, -0.04), Vector3(0.16, rng.randf() * TAU, -0.20), 0.28, 0.48, 6, rng)
	_place_ore_chunk(root, deep, Vector3(-0.24, 0.56, 0.16), Vector3(-0.24, rng.randf() * TAU, 0.34), 0.24, 0.42, 5, rng)
	_place_ore_chunk(root, bright, Vector3(0.26, 0.52, 0.18), Vector3(0.28, rng.randf() * TAU, -0.36), 0.20, 0.34, 5, rng)

	# Anel de veios rasgando bem para fora nos flancos da rocha.
	for i in 7:
		var a := float(i) * TAU / 7.0 + rng.randf_range(-0.20, 0.20)
		var r := rng.randf_range(0.46, 0.66)
		var y := rng.randf_range(0.32, 0.56)
		var mat := bright if i % 2 == 0 else deep
		var rad := rng.randf_range(0.16, 0.23)
		var h := rng.randf_range(0.30, 0.44)
		_place_ore_chunk(root, mat, Vector3(cos(a) * r, y, sin(a) * r * 0.86), Vector3(sin(a) * 0.64, a, -cos(a) * 0.64), rad, h, 5, rng)
		# Crosta de oxidação esverdeada (azinhavre) visível encostada nos veios.
		if i % 2 == 1:
			var crust := _chunk_mesh(rad * 1.05, h * 0.52, 5, rng)
			var cmi := MeshInstance3D.new()
			cmi.mesh = crust
			cmi.material_override = patina
			cmi.position = Vector3(cos(a) * (r + 0.08), y - 0.02, sin(a) * (r + 0.08) * 0.86)
			cmi.rotation = Vector3(sin(a) * 0.78, a + 0.4, -cos(a) * 0.78)
			root.add_child(cmi)

	# Lascas de cobre soltas no chão ao redor da base.
	for k in 3:
		var a := float(k) * 2.15 + rng.randf_range(0.1, 0.6)
		var r := rng.randf_range(0.72, 0.92)
		_place_ore_chunk(root, bright if k != 1 else deep, Vector3(cos(a) * r, 0.05, sin(a) * r * 0.86), Vector3(0.3, a, -0.4), 0.12, 0.18, 5, rng)


# --- Ferro: blocos angulares de aço-ferro e cristas de magnetita -------------

static func _build_iron_veins(root: Node3D, rng: RandomNumberGenerator) -> void:
	var steel := _metal_mat("iron_steel", "#c8d8e8", 0.88, 0.20, 0.13)
	var dark_ore := _metal_mat("iron_dark", "#74849a", 0.80, 0.30, 0.06)
	var gleam := _metal_mat("iron_gleam", "#e2eef8", 0.92, 0.16, 0.17)

	# Cristas centrais altas e pesadas irrompendo claramente do topo da rocha.
	_place_iron_slab(root, gleam, Vector3(-0.08, 0.78, -0.04), Vector3(0.38, 0.56, 0.28), Vector3(12, rng.randf_range(0, 60), -18))
	_place_iron_slab(root, steel, Vector3(0.24, 0.70, 0.16), Vector3(0.32, 0.48, 0.24), Vector3(-16, rng.randf_range(40, 120), 24))
	_place_iron_slab(root, dark_ore, Vector3(-0.28, 0.64, 0.22), Vector3(0.32, 0.40, 0.24), Vector3(20, rng.randf_range(80, 170), 30))
	_place_iron_slab(root, steel, Vector3(0.06, 0.66, -0.28), Vector3(0.28, 0.42, 0.22), Vector3(-24, rng.randf_range(120, 210), -14))

	# Veios laterais em cunhas metálicas saltando para fora das fendas da rocha.
	for i in 6:
		var a := float(i) * TAU / 6.0 + rng.randf_range(-0.18, 0.18)
		var r := rng.randf_range(0.50, 0.70)
		var y := rng.randf_range(0.36, 0.62)
		var mat := gleam if i % 3 == 0 else (steel if i % 3 == 1 else dark_ore)
		var sx := rng.randf_range(0.22, 0.32)
		var sy := rng.randf_range(0.32, 0.48)
		var sz := rng.randf_range(0.18, 0.26)
		_place_iron_slab(root, mat, Vector3(cos(a) * r, y, sin(a) * r * 0.86), Vector3(sx, sy, sz), Vector3(sin(a) * 42.0, rad_to_deg(a) + 25.0, -cos(a) * 38.0))

	# Fragmentos de ferro no chão ao pé da rocha.
	for k in 3:
		var a := float(k) * 2.05 + rng.randf_range(0.2, 0.8)
		var r := rng.randf_range(0.74, 0.94)
		_place_iron_slab(root, gleam if k % 2 == 0 else steel, Vector3(cos(a) * r, 0.08, sin(a) * r * 0.86), Vector3(0.18, 0.14, 0.16), Vector3(14, rad_to_deg(a), -18))


# --- Cristal: feixe dramático de prismas hexagonais luminosos ----------------

static func _build_crystal_cluster(root: Node3D, rng: RandomNumberGenerator) -> void:
	var mat := _crystal_shader_mat("crystal_aqua", Color("#0a3b68"), Color("#42e6e4"), Color("#eaffff"), 0.56)

	# Espinha central alta, ligeiramente inclinada para ler de longe.
	_place_crystal_spire(root, mat, Vector3(0.02, 0.48, -0.03), Vector3(0.10, rng.randf() * TAU, -0.14), 0.22, rng.randf_range(0.95, 1.15), rng)

	# Coroa de 6 prismas médios abrindo em leque.
	for i in 6:
		var a := float(i) * TAU / 6.0 + rng.randf_range(-0.22, 0.22)
		var r := rng.randf_range(0.26, 0.44)
		var tall := rng.randf_range(0.52, 0.84)
		var rad := tall * rng.randf_range(0.21, 0.26)
		var tilt := rng.randf_range(0.36, 0.64)
		_place_crystal_spire(root, mat, Vector3(cos(a) * r, rng.randf_range(0.34, 0.48), sin(a) * r * 0.86), Vector3(sin(a) * tilt, a, -cos(a) * tilt), rad, tall, rng)

	# 5 pontas menores rasgando os lados e o pé do afloramento.
	for i in 5:
		var a := float(i) * TAU / 5.0 + 0.5 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(0.48, 0.72)
		var tall := rng.randf_range(0.24, 0.42)
		var rad := tall * 0.28
		var tilt := rng.randf_range(0.52, 0.82)
		_place_crystal_spire(root, mat, Vector3(cos(a) * r, rng.randf_range(0.08, 0.24), sin(a) * r * 0.84), Vector3(sin(a) * tilt, a, -cos(a) * tilt), rad, tall, rng)


# --- Minério do Sol (Deserto de Azhar): cobre dourado + pontas de turquesa ---

static func _build_sun_copper_veins(root: Node3D, rng: RandomNumberGenerator) -> void:
	var copper := _metal_mat("sun_copper_gold", "#f09644", 0.82, 0.24, 0.10)
	var bronze := _metal_mat("sun_copper_deep", "#bf622a", 0.74, 0.32, 0.05)
	var jade := _crystal_shader_mat("sun_jade", Color("#0f5458"), Color("#3adbc6"), Color("#dcfff8"), 0.34)

	_place_ore_chunk(root, copper, Vector3(-0.08, 0.56, 0.04), Vector3(0.18, rng.randf() * TAU, -0.20), 0.24, 0.42, 6, rng)
	_place_crystal_spire(root, jade, Vector3(0.16, 0.48, -0.10), Vector3(-0.28, rng.randf() * TAU, 0.32), 0.16, 0.68, rng)

	for i in 6:
		var a := float(i) * TAU / 6.0 + rng.randf_range(-0.18, 0.18)
		var r := rng.randf_range(0.36, 0.56)
		if i % 2 == 0:
			_place_ore_chunk(root, copper if i % 4 == 0 else bronze, Vector3(cos(a) * r, rng.randf_range(0.28, 0.48), sin(a) * r * 0.85), Vector3(sin(a) * 0.55, a, -cos(a) * 0.55), rng.randf_range(0.14, 0.21), rng.randf_range(0.26, 0.40), 5, rng)
		else:
			_place_crystal_spire(root, jade, Vector3(cos(a) * r, rng.randf_range(0.24, 0.42), sin(a) * r * 0.85), Vector3(sin(a) * 0.52, a, -cos(a) * 0.52), rng.randf_range(0.11, 0.15), rng.randf_range(0.40, 0.58), rng)


# --- Restos quando esgotado --------------------------------------------------

static func _compose_remains(root: Node3D, kind: String) -> void:
	var pal := _host_palette(kind)
	var stone := _stone_mat(pal["stone"])
	var dark := _stone_mat(pal["dark"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind) ^ 0x2291a

	# Aglomerado irregular de pedregulhos partidos no chão (sem disco liso).
	for i in 7:
		var a := float(i) * TAU / 7.0 + rng.randf_range(-0.3, 0.3)
		var r := rng.randf_range(0.18, 0.52) if i > 0 else 0.05
		var rad := rng.randf_range(0.16, 0.28) if i < 3 else rng.randf_range(0.10, 0.18)
		var h := rng.randf_range(0.14, 0.24) if i < 3 else rng.randf_range(0.08, 0.15)
		var mi := MeshInstance3D.new()
		mi.mesh = _chunk_mesh(rad, h, 5, rng)
		mi.material_override = stone if i % 2 == 0 else dark
		mi.position = Vector3(cos(a) * r, 0.01, sin(a) * r * 0.86)
		mi.rotation = Vector3(rng.randf_range(-0.35, 0.35), a, rng.randf_range(-0.35, 0.35))
		root.add_child(mi)

	# Lascas minúsculas do minério que restou na cratera.
	var chip_mat: Material
	match kind:
		"copper":
			chip_mat = _metal_mat("copper_bright", "#ee944e", 0.78, 0.25, 0.09)
		"iron":
			chip_mat = _metal_mat("iron_steel", "#c4d3e3", 0.88, 0.22, 0.07)
		"crystal":
			chip_mat = _crystal_shader_mat("crystal_aqua", Color("#0a3b68"), Color("#42e6e4"), Color("#eaffff"), 0.48)
		_:
			chip_mat = stone
	for k in 3:
		var a := float(k) * 2.1 + 0.5
		var pos := Vector3(cos(a) * 0.24, 0.09, sin(a) * 0.20)
		if kind == "crystal":
			_place_crystal_spire(root, chip_mat, pos, Vector3(sin(a) * 0.45, a, -cos(a) * 0.45), 0.06, 0.18, rng)
		else:
			_place_ore_chunk(root, chip_mat, pos, Vector3(0.3, a, -0.3), 0.075, 0.12, 5, rng)


# --- Primitivas geométricas --------------------------------------------------

static func _place_ore_chunk(parent: Node3D, mat: Material, at: Vector3, rot: Vector3, radius: float, height: float, sides: int, rng: RandomNumberGenerator) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _chunk_mesh(radius, height, sides, rng)
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)


## Pepita / cristal bruto facetado com cintura irregular e topo chanfrado em ponta assimétrica.
static func _chunk_mesh(radius: float, height: float, sides: int, rng: RandomNumberGenerator) -> ArrayMesh:
	var base_ring: Array[Vector3] = []
	var mid_ring: Array[Vector3] = []
	var crown_ring: Array[Vector3] = []
	for i in sides:
		var a := TAU * float(i) / float(sides)
		var jitter := rng.randf_range(0.78, 1.24)
		var r0 := radius * 0.86 * jitter
		var r1 := radius * 1.06 * rng.randf_range(0.84, 1.18)
		var r2 := radius * 0.52 * jitter
		base_ring.append(Vector3(cos(a) * r0, -height * 0.22, sin(a) * r0))
		mid_ring.append(Vector3(cos(a) * r1, height * rng.randf_range(0.42, 0.58), sin(a) * r1))
		crown_ring.append(Vector3(cos(a) * r2, height * rng.randf_range(0.76, 0.88), sin(a) * r2))
	var tip := Vector3(rng.randf_range(-radius * 0.18, radius * 0.18), height, rng.randf_range(-radius * 0.18, radius * 0.18))
	var bottom := Vector3(0.0, -height * 0.24, 0.0)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0.0, height * 0.32, 0.0)
	for i in sides:
		var j := (i + 1) % sides
		_flat_tri(st, base_ring[i], base_ring[j], mid_ring[i], center)
		_flat_tri(st, base_ring[j], mid_ring[j], mid_ring[i], center)
		_flat_tri(st, mid_ring[i], mid_ring[j], crown_ring[i], center)
		_flat_tri(st, mid_ring[j], crown_ring[j], crown_ring[i], center)
		_flat_tri(st, crown_ring[i], crown_ring[j], tip, center)
		_flat_tri(st, bottom, base_ring[j], base_ring[i], center)
	return st.commit()


static func _place_iron_slab(parent: Node3D, mat: Material, at: Vector3, size: Vector3, euler_deg: Vector3) -> void:
	Craft.block(parent, mat, size, at, euler_deg, minf(size.x, minf(size.y, size.z)) * 0.24)


static func _place_crystal_spire(parent: Node3D, mat: Material, at: Vector3, rot: Vector3, radius: float, height: float, rng: RandomNumberGenerator) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _crystal_prism_mesh(radius, height, rng)
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)


## Prisma hexagonal facetado com cores por vértice compatíveis com travel_crystal.gdshader:
## COLOR.r = tom da faceta; COLOR.gba = distância às arestas visíveis.
static func _crystal_prism_mesh(radius: float, height: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tones := [0.32, 0.84, 0.48, 0.96, 0.26, 0.68]
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	var base_y := -height * 0.20
	for i in 6:
		var a := TAU * float(i) / 6.0
		var stretch := rng.randf_range(0.86, 1.16)
		var out := Vector3(cos(a), 0.0, sin(a)) * radius * stretch
		low.append(out * 0.94 + Vector3(0.0, base_y, 0.0))
		high.append(out * 0.80 + Vector3(0.0, height * (0.64 + 0.08 * float(i % 2)), 0.0))
	var tip := Vector3(rng.randf_range(-radius * 0.14, radius * 0.14), height, rng.randf_range(-radius * 0.14, radius * 0.14))
	var center := Vector3(0.0, height * 0.35, 0.0)
	for i in 6:
		var j := (i + 1) % 6
		var tone: float = tones[i]
		_crystal_facet(st, [tip, high[i], high[j]], minf(tone + 0.22, 1.0), -1, center)
		_crystal_facet(st, [high[i], low[i], low[j]], tone, 1, center)
		_crystal_facet(st, [high[i], low[j], high[j]], tone, 2, center)
	return st.commit()


static func _crystal_facet(st: SurfaceTool, points: Array, tone: float, hidden: int, center: Vector3) -> void:
	var a: Vector3 = points[0]
	var b: Vector3 = points[1]
	var c: Vector3 = points[2]
	var normal := (b - a).cross(c - a).normalized()
	var mid := (a + b + c) / 3.0
	var order := [0, 1, 2]
	if normal.dot(mid - center) < 0.0:
		normal = -normal
	else:
		order = [0, 2, 1]
	for k: int in order:
		var far := Vector3.ZERO
		far[k] = 1.0
		if hidden >= 0:
			far[hidden] = 1.0
		st.set_color(Color(tone, far.x, far.y, far.z))
		st.set_normal(normal)
		st.add_vertex(points[k])


static func _flat_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.length_squared() < 0.0001:
		return
	var mid := (a + b + c) / 3.0
	var verts: Array[Vector3]
	if n.dot(mid - center) < 0.0:
		n = -n
		verts = [a, b, c]
	else:
		verts = [a, c, b]
	for v: Vector3 in verts:
		st.set_normal(n)
		st.set_uv(Vector2(v.x + v.z, v.y))
		st.add_vertex(v)


# --- Materiais em cache ------------------------------------------------------

static func _stone_mat(hex: String) -> StandardMaterial3D:
	var key := "stone|" + hex
	if not _mat_cache.has(key):
		_mat_cache[key] = LowPoly.stone_material(hex)
	return _mat_cache[key]


static func _metal_mat(id: String, hex: String, metallic: float, roughness: float, emission: float) -> StandardMaterial3D:
	if _mat_cache.has(id):
		return _mat_cache[id]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.metallic = metallic
	m.roughness = roughness
	m.metallic_specular = 0.85
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = emission
	_mat_cache[id] = m
	return m


static func _patina_mat(id: String, hex: String) -> StandardMaterial3D:
	if _mat_cache.has(id):
		return _mat_cache[id]
	var m := LowPoly.stone_material(hex)
	m.roughness = 0.78
	_mat_cache[id] = m
	return m


static func _crystal_shader_mat(id: String, deep: Color, bright: Color, edge: Color, glow: float) -> ShaderMaterial:
	if _mat_cache.has(id):
		return _mat_cache[id]
	var m := ShaderMaterial.new()
	m.shader = CRYSTAL_SHADER
	m.set_shader_parameter("deep", deep)
	m.set_shader_parameter("bright", bright)
	m.set_shader_parameter("edge", edge)
	m.set_shader_parameter("glow", glow)
	_mat_cache[id] = m
	return m


# --- Fusão de malhas preservando normais, UVs e cores por vértice ------------

static func _collect(node: Node, xf: Transform3D, groups: Dictionary) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		var turn := xf.basis.inverse().transposed()
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			var arrays := mi.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var has_uv: bool = arrays[Mesh.ARRAY_TEX_UV] != null and not (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).is_empty()
			var has_col: bool = arrays[Mesh.ARRAY_COLOR] != null and not (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty()
			if not groups.has(mat):
				groups[mat] = {
					"v": PackedVector3Array(),
					"n": PackedVector3Array(),
					"uv": PackedVector2Array(),
					"c": PackedColorArray(),
					"has_col": has_col,
					"i": PackedInt32Array(),
				}
			var g: Dictionary = groups[mat]
			if has_col:
				g["has_col"] = true
			var verts: PackedVector3Array = g["v"]
			var norms: PackedVector3Array = g["n"]
			var uvs: PackedVector2Array = g["uv"]
			var cols: PackedColorArray = g["c"]
			var idxs: PackedInt32Array = g["i"]
			var base: int = verts.size()
			var src_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if has_uv else PackedVector2Array()
			var src_col: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if has_col else PackedColorArray()
			for i in points.size():
				verts.append(xf * points[i])
				norms.append((turn * normals[i]).normalized())
				uvs.append(src_uv[i] if has_uv else Vector2.ZERO)
				cols.append(src_col[i] if has_col else Color.WHITE)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			if indices == null or (indices as PackedInt32Array).is_empty():
				for i in points.size():
					idxs.append(base + i)
			else:
				for idx: int in indices:
					idxs.append(base + idx)
			g["v"] = verts
			g["n"] = norms
			g["uv"] = uvs
			g["c"] = cols
			g["i"] = idxs
	for child in node.get_children():
		_collect(child, xf * (child as Node3D).transform if child is Node3D else xf, groups)


static func _merge(root: Node3D) -> ArrayMesh:
	var groups := {}
	_collect(root, Transform3D.IDENTITY, groups)
	var mesh := ArrayMesh.new()
	for mat: Material in groups:
		var g: Dictionary = groups[mat]
		if (g["v"] as PackedVector3Array).is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g["v"]
		arrays[Mesh.ARRAY_NORMAL] = g["n"]
		arrays[Mesh.ARRAY_TEX_UV] = g["uv"]
		if bool(g["has_col"]):
			arrays[Mesh.ARRAY_COLOR] = g["c"]
		arrays[Mesh.ARRAY_INDEX] = g["i"]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh
