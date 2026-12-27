extends "res://scripts/world/village.gd"
## Porto da Foz: píer, capitania, armazém, farol, barcos e a gente do cais.
## Reaproveita as casas da vila (_house) e as peças de village_craft.gd.
## O tamanho do píer é o mesmo de WorldTerrain.is_water_walkway (topo em 0,55 m).

const FishingSpot = preload("res://scripts/world/fishing_spot.gd")
const FieldNpc = preload("res://scripts/world/field_quest_npc.gd")
const Resident = preload("res://scripts/world/route_villager.gd")
const PropModels = preload("res://scripts/world/prop_models.gd")
const DECK_Y := 0.55

var _boats: Array[Node3D] = []
var _sea_clock := 0.0
var _hull_mats := {}


func _ready() -> void:
	WorldBuild.begin(self)
	_rng.seed = 4410
	_quay()
	await WorldBuild.breathe()
	_pier()
	await WorldBuild.breathe()
	_town()
	await WorldBuild.breathe()
	_lighthouse(Vector3(44.2, WorldTerrain.QUAY_H, 321.5))
	await WorldBuild.breathe()
	_dressing()
	await WorldBuild.breathe()
	_fleet()
	await WorldBuild.breathe()
	await _people()
	var fishing := FishingSpot.new()
	fishing.name = "HarborFishing"
	fishing.position = Vector3(37, 0.60, 352)
	fishing.water_dir = Vector3.RIGHT
	add_child(fishing)
	WorldBuild.done(self)


# --- Cais de pedra ------------------------------------------------------------

## Praça calçada, muro de pedras, pilaretes e rochas no pé da água.
func _quay() -> void:
	var rect := WorldTerrain.QUAY
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "Paving"
	var plane := PlaneMesh.new()
	plane.size = rect.size + Vector2(0.0, 2.0)
	var paving := ShaderMaterial.new()
	paving.shader = preload("res://shaders/harbor_paving.gdshader")
	paving.set_shader_parameter("rect", Vector4(rect.position.x, rect.position.y - 1.0, rect.end.x, rect.end.y))
	plane.material = paving
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(rect.get_center().x, WorldTerrain.QUAY_H + 0.035, rect.get_center().y)
	add_child(floor_mesh)
	var root := Craft.node(self)
	root.name = "Quay"
	var tones := [Craft.mat("stone", "#8d8474"), Craft.mat("stone", "#7b7468"), Craft.mat("stone", "#9c9078")]
	var cap := Craft.mat("stone", "#a99c84")
	Craft.block(root, tones[1], Vector3(rect.size.x + 1.2, 3.6, 1.6), Vector3(rect.get_center().x, -0.86, rect.end.y + 0.9))
	Craft.solid(root, Vector3(rect.get_center().x, -0.8, rect.end.y + 0.9), Vector3(rect.size.x + 1.2, 3.6, 2.2))
	for side: float in [rect.position.x - 0.7, rect.end.x + 0.7]:
		Craft.block(root, tones[1], Vector3(1.5, 3.6, 15.0), Vector3(side, -0.86, rect.end.y - 6.2))
		Craft.solid(root, Vector3(side, -0.8, rect.end.y - 6.2), Vector3(1.5, 3.6, 15.0))
		for i in 12:
			Craft.block(root, cap, Vector3(1.75, 0.22, 1.2), Vector3(side, 1.02, rect.end.y - 13.2 + i * 1.25), Vector3(0, _rng.randf_range(-2, 2), 0), 0.05)
	# Pedras do muro em três fiadas e a fiada de cima, clara.
	var x := rect.position.x - 0.5
	while x < rect.end.x + 0.6:
		var w := _rng.randf_range(0.95, 1.55)
		Craft.block(root, cap, Vector3(w - 0.05, 0.24, 1.35), Vector3(x + w * 0.5, 1.03, rect.end.y + 1.25), Vector3(0, _rng.randf_range(-1.5, 1.5), 0), 0.05)
		x += w
	for row in 3:
		x = rect.position.x - 0.6
		while x < rect.end.x + 0.6:
			var w := _rng.randf_range(0.7, 1.5)
			Craft.block(root, tones[_rng.randi() % 3], Vector3(w - 0.06, 0.46, 0.34), Vector3(x + w * 0.5, 0.64 - row * 0.5, rect.end.y + 1.68 + _rng.randf() * 0.1), Vector3.ZERO, 0.07)
			x += w
	# Pilaretes de amarração com corda enrolada em alguns.
	var post := Craft.mat("iron", "#4a4d55")
	var rope := Craft.mat("cloth", "#c4a672")
	for i in 14:
		var at := Vector3(rect.position.x + 1.2 + i * 4.12, 1.04, rect.end.y + 0.35)
		if absf(at.x - 18.0) < 2.6 or absf(at.x - 36.0) < 2.3:
			continue
		Craft.lathe(root, post, [Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.2, 0.08), Vector2(0.15, 0.16), Vector2(0.14, 0.6), Vector2(0.2, 0.68), Vector2(0.2, 0.76), Vector2(0.12, 0.86), Vector2(0.0, 0.9)], at, 12)
		Craft.solid(root, at + Vector3(0, 0.45, 0), Vector3(0.45, 0.9, 0.45))
		if i % 3 == 0:
			for k in 4:
				Craft.tube(root, rope, Craft.circle_points(Vector3(0, 0.2 + k * 0.075, 0), 0.19), 0.04, 6, at)
	for i in 46:
		var at := Vector3(_rng.randf_range(rect.position.x - 2.0, rect.end.x + 2.0), 0.0, rect.end.y + 2.3 + _rng.randf() * 1.5)
		if absf(at.x - 18.0) < 3.4 or absf(at.x - 36.0) < 3.0 or absf(at.x - 8.0) < 2.4:
			continue
		_rock(root, at + Vector3(0, _rng.randf_range(-0.75, -0.15), 0), _rng.randf_range(0.5, 1.05))
	for i in 16:
		var side := rect.position.x - 1.8 if i % 2 == 0 else rect.end.x + 1.8
		_rock(root, Vector3(side + _rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.6, 0.0), rect.end.y - 0.7 * i + 1.0), _rng.randf_range(0.45, 0.9))
	Craft.bake(root)


func _rock(root: Node3D, at: Vector3, size: float) -> void:
	var rock := (load("res://assets/third_party/quaternius-nature/Rock_Medium_%d.gltf" % (1 + _rng.randi() % 3)) as PackedScene).instantiate() as Node3D
	root.add_child(rock)
	rock.position = at
	rock.rotation = Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3))
	rock.scale = Vector3.ONE * size
	for mi: MeshInstance3D in rock.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = Craft.mat("stone", "#6f6d69")


# --- Píer -------------------------------------------------------------------

func _pier() -> void:
	var root := Craft.node(self)
	root.name = "Pier"
	var pile := Craft.mat("wood", "#5a4131")
	_deck(root, Vector3(18, 0, 342), 4.4, 25.0, false)
	_deck(root, Vector3(36, 0, 340), 3.6, 21.0, false)
	_deck(root, Vector3(21, 0, 352), 4.4, 34.0, true)
	for spec: Array in [[18.0, 4.4], [36.0, 3.6]]:   # rampa do cais para as tábuas
		var ramp := Craft.node(root, Vector3(spec[0], 0.80, 329.4))
		ramp.rotation.x = deg_to_rad(9.5)
		Craft.solid(ramp, Vector3(0, -0.06, 0), Vector3(spec[1], 0.16, 3.4))
		for i in 6:
			Craft.block(ramp, Craft.mat("wood", "#ad7f4e"), Vector3(spec[1], 0.1, 0.52), Vector3(0, 0.0, -1.4 + i * 0.56), Vector3.ZERO, 0.02)
	# Estacas grossas com corda, como no desenho: altas de um lado e do outro.
	for spec: Array in [[15.8, [331, 334.5, 338, 341.5, 345, 348.5]], [20.2, [331, 334.5, 338, 341.5, 345, 348.5]], [34.2, [331.5, 336, 340.5, 345, 349]], [37.8, [331.5, 336, 340.5, 345]]]:
		var tops: Array[Vector3] = []
		for z: float in spec[1]:
			_pile(root, pile, Vector3(spec[0], 0, z), 1.35 + _rng.randf() * 0.2)
			tops.append(Vector3(spec[0], 1.22, z))
		_rope_rail(root, tops)
	var sea: Array[Vector3] = []
	for x: float in [4.2, 8.5, 13, 17.5, 22, 26.5, 31]:
		_pile(root, pile, Vector3(x, 0, 354.15), 1.35 + _rng.randf() * 0.2)
		sea.append(Vector3(x, 1.22, 354.15))
	_rope_rail(root, sea)
	for at: Vector3 in [Vector3(4.2, 0, 349.85), Vector3(13, 0, 349.85), Vector3(24.5, 0, 349.85), Vector3(30, 0, 349.85), Vector3(37.8, 0, 354.1)]:
		_pile(root, pile, at, 1.1)
	_crane(root, Vector3(26.6, DECK_Y, 350.9))
	Craft.lamp_post(root, Vector3(16.3, DECK_Y, 336.2), Vector3(18, 0, 336.2))
	Craft.lamp_post(root, Vector3(19.7, DECK_Y, 346.8), Vector3(18, 0, 346.8))
	Craft.lamp_post(root, Vector3(34.6, DECK_Y, 342.6), Vector3(36, 0, 342.6))
	Craft.lamp_post(root, Vector3(8.5, DECK_Y, 353.5), Vector3(8.5, 0, 351))
	for spot: Vector3 in [Vector3(13.4, DECK_Y, 353.2), Vector3(14.3, DECK_Y, 353.4), Vector3(13.8, DECK_Y, 352.5), Vector3(30.5, DECK_Y, 350.6)]:
		Craft.barrel(root, spot)
		Craft.solid(root, spot + Vector3(0, 0.46, 0), Vector3(0.75, 0.92, 0.75))
	_crate(root, Vector3(28.6, DECK_Y, 350.8), 0.3, 0.8)
	_crate(root, Vector3(29.55, DECK_Y, 350.7), 1.2, 0.7)
	_coil(root, Vector3(19.2, DECK_Y + 0.04, 333.4))
	_coil(root, Vector3(22.0, DECK_Y + 0.04, 353.2))
	Craft.bake(root)


## Tábuas tortas e desiguais sobre vigas; o colisor é liso.
func _deck(root: Node3D, center: Vector3, width: float, length: float, sideways: bool) -> void:
	var n := Craft.node(root, center, PI * 0.5 if sideways else 0.0)
	var tones := [Craft.mat("wood", "#b08455"), Craft.mat("wood", "#9c7248"), Craft.mat("wood", "#bd9363"), Craft.mat("wood", "#a67a4b")]
	Craft.solid(n, Vector3(0, 0.38, 0), Vector3(width, 0.34, length))
	for x: float in [-width * 0.38, 0.0, width * 0.38]:
		Craft.block(n, Craft.mat("wood", "#5f4330"), Vector3(0.26, 0.28, length), Vector3(x, 0.34, 0))
	var z := -length * 0.5
	while z < length * 0.5 - 0.1:
		var w := _rng.randf_range(0.42, 0.66)
		Craft.block(n, tones[_rng.randi() % 4], Vector3(width + _rng.randf_range(-0.1, 0.5), 0.1, w - 0.045),
				Vector3(_rng.randf_range(-0.12, 0.12), DECK_Y - 0.02 + (0.008 if sideways else 0.0), z + w * 0.5), Vector3(0, _rng.randf_range(-1.6, 1.6), _rng.randf_range(-0.3, 0.3)), 0.025)
		z += w


func _pile(root: Node3D, wood: Material, at: Vector3, top: float) -> void:
	Craft.lathe(root, wood, [Vector2(0.0, -3.6), Vector2(0.2, -3.6), Vector2(0.19, 0.4), Vector2(0.17, top - 0.06), Vector2(0.13, top), Vector2(0.0, top + 0.02)], at, 9)
	for y: float in [top - 0.2, top - 0.15]:
		Craft.lathe(root, Craft.mat("cloth", "#c4a672"), [Vector2(0.172, y - 0.03), Vector2(0.205, y), Vector2(0.172, y + 0.03)], at, 9)


func _rope_rail(root: Node3D, points: Array[Vector3]) -> void:
	for i in points.size() - 1:
		var mid := (points[i] + points[i + 1]) * 0.5 - Vector3(0, 0.62, 0)
		Craft.tube(root, Craft.mat("cloth", "#c4a672"), Craft.arc_points(points[i], mid, points[i + 1], 9), 0.028, 5)


func _coil(root: Node3D, at: Vector3) -> void:
	for i in 4:
		Craft.tube(root, Craft.mat("cloth", "#c4a672"), Craft.circle_points(Vector3(0, i * 0.055, 0), 0.30 - (i % 2) * 0.04), 0.035, 6, at)


func _crate(root: Node3D, at: Vector3, yaw: float, size: float) -> void:
	var n := Craft.node(root, at, yaw)
	PropModels.crate(n, size)
	Craft.solid(n, Vector3(0, size * 0.5, 0), Vector3.ONE * size)


## Guindaste de carga com um fardo pendurado sobre a água.
func _crane(root: Node3D, at: Vector3) -> void:
	var n := Craft.node(root, at)
	var wood := Craft.mat("wood", "#6b4c33")
	var iron := Craft.mat("iron", "#33353b")
	var rope := Craft.mat("cloth", "#c4a672")
	Craft.lathe(n, wood, [Vector2(0.0, 0.0), Vector2(0.55, 0.0), Vector2(0.5, 0.18), Vector2(0.2, 0.22), Vector2(0.17, 3.9), Vector2(0.0, 3.95)], Vector3.ZERO, 10)
	Craft.tube(n, wood, [Vector3(0, 3.5, 0.3), Vector3(0, 4.4, -2.6)], 0.12, 8)
	Craft.tube(n, wood, [Vector3(0, 1.7, 0), Vector3(0, 3.85, -0.95)], 0.09, 8)
	Craft.lathe(n, iron, [Vector2(0.05, -0.06), Vector2(0.17, -0.05), Vector2(0.12, 0.0), Vector2(0.17, 0.05), Vector2(0.05, 0.06)], Vector3(0, 4.32, -2.5), 12)
	Craft.tube(n, rope, [Vector3(0, 4.3, -2.6), Vector3(0, 2.5, -2.6)], 0.025, 5)
	Craft.tube(n, rope, [Vector3(0, 4.3, -2.45), Vector3(0, 3.9, 0.0), Vector3(0, 1.1, 0.24)], 0.022, 5)
	Craft.lathe(n, iron, [Vector2(0.0, 0.95), Vector2(0.2, 0.95), Vector2(0.2, 1.2), Vector2(0.0, 1.2)], Vector3(0, 0, 0.18), 10)
	_crate(n, Vector3(0, 1.45, -2.6), 0.5, 0.85)
	for x: float in [-0.4, 0.4]:
		Craft.tube(n, rope, [Vector3(x, 2.3, -2.6), Vector3(0, 2.62, -2.6)], 0.02, 4)
	Craft.solid(n, Vector3(0, 1.9, 0), Vector3(0.5, 3.8, 0.5))


# --- Praia ------------------------------------------------------------------

func _ground_top(at: Vector3, half: Vector2) -> Vector3:
	var top := -INF
	for x: float in [-1.0, 0.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			top = maxf(top, WorldTerrain.height_at(at.x + x * half.x, at.z + z * half.y))
	return Vector3(at.x, top + 0.06, at.z)


func _town() -> void:
	var y := WorldTerrain.QUAY_H + 0.08
	if available():
		_house(Vector3(0, y, 301.0), 2, 3, 0.0, "plaster", 2, "Capitania")
		_sign(Vector3(1.1, y + 2.55, 304.25), "Capitania")
		_house(Vector3(9.5, y, 300.5), 4, 3, 0.0, "plaster", 2, "Taverna")
		_balcony(Vector3(9.5, y, 303.5), 8.0)
		_house(Vector3(32, y, 300.5), 4, 3, 0.0, "brick", 1, "Armazém")
		_sign(Vector3(34.2, y + 2.55, 303.75), "Armazém")
		_house(Vector3(42, y, 301.0), 3, 3, 0.0, "plaster", 2, "Casa dos Marujos")
		for roof_of: Array in [["Capitania", "#5a7fae"], ["CasadosMarujos", "#5a7fae"], ["Taverna", "#a8432f"]]:
			_tint_roof(str(roof_of[0]), Color(roof_of[1]))
	# Casa do pescador: o chalé de telhado roxo do lote de modelos.
	var home := (load("res://assets/world/incoming_tripo/cottage_house.glb") as PackedScene).instantiate() as Node3D
	home.name = "FisherCottage"
	home.position = _ground_top(Vector3(-15, 0, 301), Vector2(2, 3)) - Vector3(0, 0.08, 0)
	home.rotation.y = 0.35
	add_child(home)
	Craft.solid(home, Vector3(0, 2, 0), Vector3(4.6, 4, 7.6))
	Craft.bake(Craft.stall(self, Vector3(24.6, y - 0.04, 303.2), 0.0, "#2f6f8f", "food"))


## Telhado em outra cor, para cada casa do porto ter a sua.
func _tint_roof(house_name: String, color: Color) -> void:
	for house: Node in get_children():
		if not str(house.name).begins_with(house_name):
			continue
		for mi: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i) as StandardMaterial3D
				if m != null and _is_tile(m.resource_name + " " + (m.albedo_texture.resource_path if m.albedo_texture != null else "")):
					var dyed := m.duplicate() as StandardMaterial3D
					dyed.albedo_color = color.lightened(0.25)
					if m.albedo_texture != null:   # tira o laranja da textura e fica só o desenho
						var gray := m.albedo_texture.get_image()
						if gray.is_compressed():
							gray.decompress()
						gray.clear_mipmaps()
						gray.adjust_bcs(1.45, 1.0, 0.0)
						gray.generate_mipmaps()
						dyed.albedo_texture = ImageTexture.create_from_image(gray)
					if mi.material_override != null:
						mi.material_override = dyed
					else:
						mi.set_surface_override_material(i, dyed)


func _is_tile(text: String) -> bool:
	return "rooftile" in text.to_lower().replace("_", "") or "roundtile" in text.to_lower().replace("_", "")


## Varanda da taverna: pilares, guarda-corpo em X, mesas embaixo e o peixe na placa.
func _balcony(at: Vector3, width: float) -> void:
	var root := Craft.node(self, at)
	root.name = "TavernBalcony"
	var dark := Craft.mat("wood", "#5b3d28")
	var plank := Craft.mat("wood", "#a5774a")
	var depth := 2.7
	var top := 3.0
	for i in 18:
		Craft.block(root, plank, Vector3(width / 18.0 - 0.03, 0.09, depth), Vector3(-width * 0.5 + (i + 0.5) * width / 18.0, top, depth * 0.5), Vector3.ZERO, 0.015)
	Craft.block(root, dark, Vector3(width + 0.3, 0.24, 0.22), Vector3(0, top - 0.14, depth - 0.1))
	for i in 4:
		var x := -width * 0.5 + 0.2 + i * (width - 0.4) / 3.0
		Craft.block(root, dark, Vector3(0.24, top, 0.24), Vector3(x, top * 0.5, depth - 0.15))
		Craft.block(root, Craft.mat("stone", "#8d8474"), Vector3(0.46, 0.4, 0.46), Vector3(x, 0.2, depth - 0.15), Vector3.ZERO, 0.06)
		Craft.solid(root, Vector3(x, top * 0.5, depth - 0.15), Vector3(0.3, top, 0.3))
		Craft.block(root, dark, Vector3(0.14, 1.05, 0.14), Vector3(x, top + 0.55, depth - 0.12))
		for side: float in [-1.0, 1.0]:
			if absf(x + side * 0.5) < width * 0.5:
				Craft.block(root, dark, Vector3(0.12, 0.85, 0.12), Vector3(x + side * 0.3, top - 0.5, depth - 0.15), Vector3(0, 0, side * -45.0))
		if i < 3:
			var span := (width - 0.4) / 3.0
			var tilt := rad_to_deg(atan2(0.8, span))
			for side: float in [-1.0, 1.0]:
				Craft.block(root, plank, Vector3(Vector2(span, 0.8).length() - 0.1, 0.07, 0.06), Vector3(x + span * 0.5, top + 0.55, depth - 0.12 + side * 0.03), Vector3(0, 0, side * tilt))
	for y: float in [0.12, 1.05]:
		Craft.block(root, dark, Vector3(width, 0.1, 0.13), Vector3(0, top + y, depth - 0.12))
		for x: float in [-width * 0.5 + 0.08, width * 0.5 - 0.08]:
			Craft.block(root, dark, Vector3(0.13, 0.1, depth), Vector3(x, top + y, depth * 0.5))
	for spot: Vector3 in [Vector3(-2.4, 0, 1.5), Vector3(2.5, 0, 1.6)]:
		Craft.tavern_table(root, spot)
		Craft.solid(root, spot + Vector3(0, 0.4, 0), Vector3(1.0, 0.8, 1.0))
	# Placa com o peixe dourado.
	var sign_at := Vector3(0, top - 0.62, depth + 0.06)
	for x: float in [-0.7, 0.7]:
		Craft.tube(root, Craft.mat("iron", "#2c2e34"), [sign_at + Vector3(x, 0.4, 0), sign_at + Vector3(x, 0.62, 0)], 0.02, 5)
	Craft.block(root, dark, Vector3(2.1, 0.85, 0.1), sign_at, Vector3.ZERO, 0.06)
	_fish_shape(root, sign_at + Vector3(0, 0, 0.1), 0.62, "#e8b64c")
	Craft.bake(root)


func _fish_shape(root: Node3D, at: Vector3, size: float, hex: String) -> void:
	var m := Craft.mat("", hex)
	Craft.ball(root, m, at, size * 0.5, Vector3(1.35, 0.52, 0.22))
	Craft.slab(root, Craft.mat("solid", hex), PackedVector2Array([Vector2(0.5, 0), Vector2(1.05, 0.38), Vector2(0.9, 0), Vector2(1.05, -0.38)]), 0.06, at)
	Craft.slab(root, Craft.mat("solid", hex), PackedVector2Array([Vector2(-0.1, 0.2), Vector2(0.28, 0.42), Vector2(0.3, 0.14)]), 0.05, at)
	Craft.ball(root, Craft.mat("", "#20242a"), at + Vector3(-size * 0.48, size * 0.06, size * 0.09), size * 0.05)


func _sign(at: Vector3, text: String) -> void:
	var n := Craft.node(self, at)
	Craft.block(n, Craft.mat("wood", "#54361f"), Vector3(1.7, 0.5, 0.08), Vector3.ZERO)
	var label := Label3D.new()
	label.text = text
	label.font_size = 44
	label.pixel_size = 0.0065
	label.modulate = Color("#f1dfb0")
	label.outline_size = 8
	label.position.z = 0.06
	n.add_child(label)


func _lighthouse(at: Vector3) -> void:
	var n := Craft.node(self, at)
	n.name = "Lighthouse"
	var white := Craft.mat("stone", "#ddd6c6")
	var red := Craft.mat("stone", "#a8443a")
	var dark := Craft.mat("iron", "#2f3136")
	Craft.lathe(n, Craft.mat("stone", "#74726d"), [Vector2(0.0, -1.2), Vector2(3.1, -1.2), Vector2(2.9, 0.7), Vector2(2.5, 0.85), Vector2(0.0, 0.85)], Vector3.ZERO, 14)
	for i in 6:
		var a := 2.25 - i * 0.19
		Craft.lathe(n, white if i % 2 == 0 else red, [Vector2(a, 0.8 + i * 1.75), Vector2(a - 0.19, 2.55 + i * 1.75)], Vector3.ZERO, 22)
	var top := 11.3
	Craft.lathe(n, dark, [Vector2(0.0, top), Vector2(1.75, top), Vector2(1.8, top + 0.16), Vector2(0.0, top + 0.16)], Vector3.ZERO, 22)
	Craft.tube(n, dark, Craft.circle_points(Vector3(0, top + 0.95, 0), 1.68), 0.035, 6)
	for i in 14:
		var a := TAU * i / 14.0
		Craft.tube(n, dark, [Vector3(cos(a) * 1.68, top + 0.1, sin(a) * 1.68), Vector3(cos(a) * 1.68, top + 0.95, sin(a) * 1.68)], 0.022, 5)
	Craft.lathe(n, Craft.mat("glow", "#ffd98a", 1.3), [Vector2(0.0, top + 0.2), Vector2(0.45, top + 0.3), Vector2(0.45, top + 1.3), Vector2(0.0, top + 1.4)], Vector3.ZERO, 12)
	for i in 8:
		var a := TAU * i / 8.0
		Craft.tube(n, dark, [Vector3(cos(a) * 0.95, top + 0.15, sin(a) * 0.95), Vector3(cos(a) * 0.95, top + 1.75, sin(a) * 0.95)], 0.04, 5)
	Craft.lathe(n, red, [Vector2(1.25, top + 1.7), Vector2(1.2, top + 1.8), Vector2(0.55, top + 2.5), Vector2(0.1, top + 2.85), Vector2(0.06, top + 3.3), Vector2(0.0, top + 3.35)], Vector3.ZERO, 16)
	# Porta e janelinhas viradas para o píer.
	Craft.block(n, Craft.mat("wood", "#54361f"), Vector3(0.16, 2.0, 1.1), Vector3(-2.2, 1.85, 0))
	for y: float in [5.2, 8.4]:
		Craft.block(n, dark, Vector3(0.14, 0.8, 0.5), Vector3(-2.25 + (y - 0.8) * 0.108, y, 0))
	var lamp := OmniLight3D.new()
	lamp.set_script(preload("res://scripts/world/night_lamp.gd"))
	lamp.position = Vector3(0, top + 0.9, 0)
	lamp.omni_range = 24.0
	lamp.light_energy = 0.0
	lamp.light_color = Color("#ffd98a")
	lamp.add_to_group("night_lights")
	n.add_child(lamp)
	Craft.solid(n, Vector3(0, 5, 0), Vector3(4.2, 10, 4.2))
	Craft.bake(n)


## Feira de toldos, pilhas de carga, varais, palmeiras e o tubarão na forca.
func _dressing() -> void:
	var y := WorldTerrain.QUAY_H + 0.04
	var root := Craft.node(self)
	root.name = "HarborProps"
	_canopy(root, Vector3(26.8, y, 315.5), 0.06, "#b8382f")
	_canopy(root, Vector3(31.4, y, 316.4), -0.05, "#3c7a68")
	_canopy(root, Vector3(41.5, y, 311.5), -0.12, "#47688a")
	_canopy(root, Vector3(5.0, y, 317.0), 0.1, "#3c7a68")
	_net_rack(root, Vector3(-3.5, y, 310.8), 0.15)
	_net_rack(root, Vector3(-5.0, y, 317.5), 1.3)
	_fish_rack(root, Vector3(0.6, y, 313.4))
	# Carga empilhada ao lado do píer.
	for spot: Array in [[Vector3(22.6, 0, 324.6), 0.1, 1.0], [Vector3(23.7, 0, 324.8), -0.1, 0.95], [Vector3(22.8, 0, 323.4), 0.3, 0.9], [Vector3(24.9, 0, 324.5), 0.5, 0.85], [Vector3(22.7, 1.0, 324.5), 0.5, 0.8], [Vector3(23.6, 0.95, 324.7), 0.15, 0.75],
			[Vector3(12.4, 0, 325.4), 0.2, 0.95], [Vector3(11.3, 0, 325.6), -0.2, 0.85], [Vector3(12.0, 0.95, 325.5), 0.7, 0.7], [Vector3(29.0, 0, 305.4), 0.2, 0.95], [Vector3(28.0, 0, 305.0), 1.0, 0.85], [Vector3(37.2, 0, 304.6), 0.5, 0.95], [Vector3(40.0, 0, 325.0), 0.4, 0.9]]:
		_crate(root, Vector3(0, y, 0) + spot[0], spot[1], spot[2])
	for spot: Vector3 in [Vector3(24.0, 0, 323.5), Vector3(25.8, 0, 325.2), Vector3(25.9, 0, 324.2), Vector3(13.4, 0, 325.6), Vector3(13.5, 0, 324.7), Vector3(36.4, 0, 305.0), Vector3(3.2, 0, 304.8), Vector3(4.1, 0, 305.1), Vector3(-2.6, 0, 305.4), Vector3(41.2, 0, 325.4), Vector3(14.6, 0, 305.2)]:
		Craft.barrel(root, spot + Vector3(0, y, 0))
		Craft.solid(root, spot + Vector3(0, y + 0.46, 0), Vector3(0.75, 0.92, 0.75))
	for spot: Vector3 in [Vector3(30.2, 0, 305.0), Vector3(30.8, 0, 305.4), Vector3(26.9, 0, 323.8)]:
		Craft.sack(root, spot + Vector3(0, y, 0))
	_coil(root, Vector3(15.0, y + 0.03, 326.0))
	_coil(root, Vector3(33.0, y + 0.03, 325.8))
	_shark(root, Vector3(-4.6, y, 326.2))
	for at: Array in [[Vector3(14.9, 0, 310.0), Vector3(18, 0, 310)], [Vector3(21.6, 0, 318.0), Vector3(18, 0, 318)], [Vector3(-1.5, 0, 322.0), Vector3(2, 0, 320)], [Vector3(37.6, 0, 309.6), Vector3(34, 0, 309.6)], [Vector3(32.6, 0, 325.6), Vector3(34, 0, 324)], [Vector3(14.6, 0, 325.6), Vector3(17, 0, 325)]]:
		Craft.lamp_post(root, at[0] + Vector3(0, y, 0), at[1])
	Craft.bake(root)
	var palms := Craft.node(self)
	palms.name = "Palms"
	for spot: Array in [[Vector3(-6.6, 0, 303.5), 0.6, 6.4], [Vector3(-11.5, 0, 309.0), 2.4, 5.6], [Vector3(-10.6, 0, 317.5), 3.6, 6.8], [Vector3(-19.5, 0, 307.0), 4.4, 6.0], [Vector3(46.6, 0, 303.4), 5.5, 6.6], [Vector3(51.5, 0, 309.0), 0.4, 5.8], [Vector3(52.5, 0, 316.0), 1.2, 6.8], [Vector3(16.0, 0, 299.0), 3.2, 6.2], [Vector3(26.9, 0, 299.0), 0.2, 6.6], [Vector3(57.5, 0, 305.0), 2.0, 6.0]]:
		_palm(palms, WorldTerrain.snap(spot[0], -0.05), spot[1], spot[2])
	Craft.bake(palms)


## Toldo de pano frouxo em quatro varas, com a banca de peixe e fruta embaixo.
func _canopy(root: Node3D, at: Vector3, yaw: float, hex: String) -> void:
	var n := Craft.node(root, at, yaw)
	var pole := Craft.mat("wood", "#6b4a32")
	var tops := {}
	for x: float in [-1.9, 1.9]:
		for z: float in [-1.3, 1.3]:
			var h := (2.75 if z < 0.0 else 2.25) + _rng.randf_range(-0.08, 0.12)
			tops[Vector2(signf(x), signf(z))] = Vector3(x, h, z)
			Craft.tube(n, pole, [Vector3(x, 0, z), Vector3(x, h + 0.18, z)], [0.065, 0.05], 7)
			Craft.solid(n, Vector3(x, 1.1, z), Vector3(0.16, 2.2, 0.16))
	var rows: Array = []
	for j in 11:
		var v := j / 10.0
		var line: Array = []
		for i in 17:
			var u := i / 16.0
			var back: Vector3 = (tops[Vector2(-1, -1)] as Vector3).lerp(tops[Vector2(1, -1)], u)
			var front: Vector3 = (tops[Vector2(-1, 1)] as Vector3).lerp(tops[Vector2(1, 1)], u)
			var p := back.lerp(front, v)
			p += Vector3((u - 0.5) * 0.5 * (1.0 - sin(u * PI) * 0.6), 0, (v - 0.5) * 0.5)
			p.y -= sin(u * PI) * sin(v * PI) * 0.34 + sin(u * PI) * 0.16 + absf(sin(u * PI * 3.0)) * 0.04
			line.append(p)
		rows.append(line)
	Craft.cloth(n, Craft.mat("cloth", hex), rows)
	var hem: Array = [[], []]    # barra recortada na frente
	for i in 33:
		var u := i / 32.0
		var p: Vector3 = (rows[10][int(u * 16.0)] as Vector3).lerp(rows[10][mini(int(u * 16.0) + 1, 16)], fposmod(u * 16.0, 1.0))
		hem[0].append(p)
		hem[1].append(p - Vector3(0, 0.12 + 0.14 * absf(sin(u * PI * 6.0)), -0.03))
	Craft.cloth(n, Craft.mat("cloth", "#" + Color(hex).darkened(0.18).to_html(false)), hem)
	# Banca inclinada com caixotes de mercadoria.
	var wood := Craft.mat("wood", "#8c6340")
	Craft.block(n, wood, Vector3(3.2, 0.1, 1.1), Vector3(0, 0.78, 0.1), Vector3(10, 0, 0))
	for x: float in [-1.45, 1.45]:
		Craft.block(n, pole, Vector3(0.12, 0.8, 0.9), Vector3(x, 0.4, 0.1))
	Craft.solid(n, Vector3(0, 0.5, 0.1), Vector3(3.3, 1.0, 1.1))
	for i in 4:
		var c := Vector3(-1.2 + i * 0.8, 0.9, 0.1)
		Craft.block(n, wood, Vector3(0.7, 0.16, 0.86), c, Vector3(10, 0, 0))
		for k in 9:
			var p := c + Vector3(-0.22 + (k % 3) * 0.22, 0.14, -0.26 + (k / 3) * 0.26 )
			p.y -= (p.z - c.z) * 0.17
			if i % 2 == 0:
				Craft.ball(n, Craft.mat("", ["#8fb0bd", "#a9bfc7", "#7f9fb0"][k % 3]), p, 0.1, Vector3(0.6, 0.5, 1.5))
			else:
				Craft.ball(n, Craft.mat("", ["#d9772f", "#c8442f", "#d8b23c"][(k + i) % 3]), p, 0.105)
	Craft.barrel(n, Vector3(-2.35, 0, 0.9), 0.8)


## Tronco curvo com anéis e folhas arqueadas em V.
func _palm(root: Node3D, at: Vector3, yaw: float, tall: float) -> void:
	var n := Craft.node(root, at, yaw)
	var bark := Craft.mat("wood", "#8a6a4b")
	var ring := Craft.mat("wood", "#6d5139")
	var path: Array = []
	for i in 13:
		var t := i / 12.0
		path.append(Vector3(sin(t * 1.5) * tall * 0.20, t * tall, 0))
	var radii: Array = []
	for i in 13:
		radii.append(lerpf(0.24, 0.125, pow(i / 12.0, 0.6)))
	Craft.tube(n, bark, path, radii, 10)
	for i in range(1, 12):
		Craft.lathe(n, ring, [Vector2(radii[i], -0.05), Vector2(radii[i] + 0.035, 0.0), Vector2(radii[i], 0.05)], path[i], 10)
	Craft.solid(n, Vector3(0.1, 1.2, 0), Vector3(0.5, 2.4, 0.5))
	var crown: Vector3 = path[12]
	var greens := ["#3f8f4e", "#57a758", "#2f7a46"]
	for i in 11:
		var turn := TAU * i / 11.0 + _rng.randf_range(-0.15, 0.15)
		var length := _rng.randf_range(2.2, 2.8)
		var lift := 0.55 if i % 2 == 0 else 0.95
		var out := Vector3(cos(turn), 0, sin(turn))
		var across := Vector3(-out.z, 0, out.x)
		var rows: Array = []
		for k in 15:
			var t := k / 14.0
			var mid := crown + out * length * sin(t * 1.25) / sin(1.25) + Vector3(0, lift * sin(t * 1.9) - 1.9 * t * t, 0)
			# Recorte em serra nas bordas: cada ponta é um folíolo.
			var wide := 0.36 * pow(sin(clampf(t * 0.95 + 0.05, 0.0, 1.0) * PI), 0.6) * (1.0 if k % 2 == 0 else 0.62)
			rows.append([mid + across * wide - Vector3(0, wide * 0.55, 0), mid, mid - across * wide - Vector3(0, wide * 0.55, 0)])
		Craft.cloth(n, Craft.mat("cloth", greens[i % 3]), rows)
	for i in 3:
		Craft.ball(n, Craft.mat("", "#6b4527"), crown + Vector3(cos(i * 2.1) * 0.2, -0.2, sin(i * 2.1) * 0.2), 0.14)


## O troféu do porto: tubarão azul pendurado numa forca de carga.
func _shark(root: Node3D, at: Vector3) -> void:
	var n := Craft.node(root, at, -0.5)
	var wood := Craft.mat("wood", "#6b4a32")
	var skin := Craft.mat("", "#5d7f9e")
	for x: float in [-1.0, 1.0]:
		Craft.block(n, wood, Vector3(0.22, 4.3, 0.22), Vector3(x, 2.15, 0))
		Craft.block(n, wood, Vector3(0.14, 1.1, 0.14), Vector3(x - signf(x) * 0.36, 3.85, 0), Vector3(0, 0, signf(x) * 45.0))
		Craft.solid(n, Vector3(x, 2.0, 0), Vector3(0.3, 4.0, 0.3))
	Craft.block(n, wood, Vector3(2.7, 0.24, 0.24), Vector3(0, 4.25, 0))
	Craft.tube(n, Craft.mat("cloth", "#c4a672"), [Vector3(0, 4.2, 0), Vector3(0, 3.45, 0)], 0.035, 6)
	# Pendurado pelo rabo: focinho para baixo.
	Craft.lathe(n, skin, [Vector2(0.0, 0.62), Vector2(0.11, 0.72), Vector2(0.27, 1.0), Vector2(0.36, 1.4), Vector2(0.34, 1.85), Vector2(0.22, 2.5), Vector2(0.10, 3.0), Vector2(0.07, 3.3), Vector2(0.0, 3.34)], Vector3.ZERO, 16)
	Craft.ball(n, Craft.mat("", "#d9e2e4"), Vector3(0, 1.35, 0.12), 0.3, Vector3(0.85, 2.0, 0.9))
	var flat := Craft.mat("solid", "#4f708e")
	Craft.slab(n, flat, PackedVector2Array([Vector2(0, 3.15), Vector2(0.62, 3.62), Vector2(0.18, 3.28), Vector2(-0.18, 3.28), Vector2(-0.62, 3.62)]), 0.07)
	for side: float in [-1.0, 1.0]:
		Craft.slab(n, flat, PackedVector2Array([Vector2(side * 0.28, 1.55), Vector2(side * 0.95, 2.15), Vector2(side * 0.3, 1.95)]), 0.07)
		Craft.ball(n, Craft.mat("", "#16191d"), Vector3(side * 0.2, 0.98, 0.13), 0.04)
	var dorsal := Craft.node(n, Vector3.ZERO, PI * 0.5)
	Craft.slab(dorsal, flat, PackedVector2Array([Vector2(0.28, 1.55), Vector2(0.82, 2.2), Vector2(0.28, 2.05)]), 0.07)


func _net_rack(root: Node3D, at: Vector3, yaw: float) -> void:
	var n := Craft.node(root, at, yaw)
	var wood := Craft.mat("wood", "#6b4c33")
	var cord := Craft.mat("cloth", "#b9a98a")
	for x: float in [-1.8, 1.8]:
		Craft.tube(n, wood, [Vector3(x, -0.3, -0.45), Vector3(x, 2.1, 0.02)], 0.06, 7)
		Craft.tube(n, wood, [Vector3(x, -0.3, 0.45), Vector3(x, 2.1, -0.02)], 0.06, 7)
	Craft.tube(n, wood, [Vector3(-2.1, 2.0, 0), Vector3(2.1, 2.0, 0)], 0.055, 7)
	# Malha em losango, com barriga.
	var hang := func(u: float, v: float) -> Vector3:
		return Vector3(lerpf(-1.65, 1.65, u), 1.98 - v * (1.45 + 0.18 * sin(u * 7.0)), 0.06 + 0.26 * sin(v * PI * 0.8) * (0.7 + 0.3 * sin(u * 9.0)))
	for i in range(-7, 15):
		for way: float in [1.0, -1.0]:
			var line: Array = []
			for k in 9:
				var v := k / 8.0
				var u := (i + v * 6.5) / 14.0 if way > 0.0 else 1.0 - (i + v * 6.5) / 14.0
				if u >= 0.0 and u <= 1.0:
					line.append(hang.call(u, v))
			if line.size() > 1:
				Craft.tube(n, cord, line, 0.011, 4)
	for i in 8:
		Craft.ball(n, Craft.mat("", "#c2603c"), hang.call(0.06 + i * 0.125, 1.0), 0.075)


func _fish_rack(root: Node3D, at: Vector3) -> void:
	var n := Craft.node(root, at)
	var wood := Craft.mat("wood", "#6b4c33")
	var fish := Craft.mat("", "#8fa5ad")
	for x: float in [-1.1, 1.1]:
		Craft.tube(n, wood, [Vector3(x, -0.3, 0), Vector3(x, 1.8, 0)], 0.055, 7)
	for y: float in [1.05, 1.72]:
		Craft.tube(n, wood, [Vector3(-1.25, y, 0), Vector3(1.25, y, 0)], 0.035, 6)
		for i in 6:
			var p := Vector3(-0.9 + i * 0.36, y, 0)
			Craft.ball(n, fish, p - Vector3(0, 0.24, 0), 0.1, Vector3(0.45, 1.9, 0.9))
			Craft.block(n, fish, Vector3(0.02, 0.1, 0.14), p - Vector3(0, 0.46, 0), Vector3.ZERO, 0.005)


# --- Barcos -----------------------------------------------------------------

func _fleet() -> void:
	_boat(Vector3(28.2, 0, 339), 0.04, 7.4, "#7a4a2f", "#2f6f8f", "full")
	_boat(Vector3(8.2, 0, 340.2), PI + 0.02, 15.5, "#6d4429", "#c89a45", "ship")
	_boat(Vector3(22.2, 0, 334.5), PI + 0.06, 4.2, "#8a6a46", "#d8c79c", "row")
	_boat(Vector3(40.2, 0, 337.5), 0.1, 4.4, "#75583c", "#6d8f6a", "row")
	_boat(Vector3(2.2, 0, 333.6), 1.2, 3.9, "#8a6a46", "#a8443a", "row")
	var beached := _boat(WorldTerrain.snap(Vector3(-14.5, 0, 314.5)) + Vector3(0, 0.42, 0), 0.9, 4.4, "#8a6a46", "#b0483a", "row")
	beached.rotation.z = 0.28
	_boats.erase(beached)


## Casco de verdade: balizas em U que fecham na proa e na popa, tábuas marcadas,
## amurada pintada, cavername por dentro e, nos veleiros, mastro com pano cheio.
func _boat(at: Vector3, yaw: float, length: float, hull_hex: String, trim_hex: String, kind: String) -> Node3D:
	var boat := Craft.node(self, at, yaw)
	boat.name = "MooredBoat%d" % _boats.size() if kind != "row" else "Rowboat%d" % get_child_count()
	var ship := kind == "ship"
	var beam := length * (0.155 if ship else 0.17)
	var depth := length * 0.085
	var sheer := length * (0.115 if ship else 0.10)
	var wood := _double(hull_hex)
	var dark := Craft.mat("wood", "#3f2a1d")
	var plank := Craft.mat("wood", "#a98a5e")
	var paint := Craft.mat("wood", trim_hex)
	# z de -1 (proa) a 1 (popa larga); u de -1 a 1, de uma borda à outra.
	var skin := func(z: float, u: float, inset: float) -> Vector3:
		var bow := pow(maxf(0.0, 1.0 - pow(maxf(-z, 0.0), 2.3)), 0.75)
		var stern := 1.0 - 0.42 * pow(maxf(z, 0.0), 2.6)
		var half := maxf(beam * bow * stern - inset, 0.02)
		var rise := sheer * (1.0 + 0.75 * pow(absf(z), 2.4) * (1.35 if z < 0.0 else 0.8))
		var keel := -depth * (1.0 - 0.75 * pow(absf(z), 4.0)) + inset
		var a := clampf(u, -1.0, 1.0) * PI * 0.5
		return Vector3(half * pow(absf(sin(a)), 0.72) * signf(u), lerpf(rise, keel, pow(maxf(cos(a), 0.0), 0.85)), z * length * 0.5)
	var rows: Array = []
	for i in 25:
		var line: Array = []
		for k in 17:
			line.append(skin.call(-1.0 + i / 12.0, -1.0 + k / 8.0, 0.0))
		rows.append(line)
	Craft.cloth(boat, wood, rows)
	var lid: float = (skin.call(1.0, 1.0, 0.0) as Vector3).y
	var transom: Array = [[], []]
	for k in 17:
		var p: Vector3 = skin.call(1.0, -1.0 + k / 8.0, 0.0)
		transom[0].append(p)
		transom[1].append(Vector3(p.x, lid, p.z))
	Craft.cloth(boat, wood, transom)
	for u: float in [-0.78, -0.58, -0.38, 0.38, 0.58, 0.78]:
		_strake(boat, dark, skin, u, 0.012 * length / 5.0)
	for u: float in [-1.0, 1.0]:
		_strake(boat, paint, skin, u, 0.075 * length / 7.0)
		_strake(boat, dark, skin, u * 0.90, 0.03 * length / 7.0)
	var stem: Array = []
	for k in 9:
		stem.append((skin.call(-1.0, k / 8.0, 0.0) as Vector3) * Vector3(0, 1, 1) + Vector3(0, 0, -0.03))
	stem.append((stem[-1] as Vector3) + Vector3(0, length * 0.035, -length * 0.012))
	Craft.tube(boat, dark, stem, 0.05 * length / 5.0, 7)
	for i in 7:   # cavernas
		var rib: Array = []
		for k in 11:
			rib.append(skin.call(-0.72 + i * 0.25, -0.96 + k * 0.192, 0.035))
		Craft.tube(boat, dark, rib, 0.028 * length / 6.0, 5)
	# Assoalho acima da linha d'água, recortado pelo casco.
	var floor_y := 0.42 if ship else 0.16
	var step := 0.30
	var count := int(length * 0.82 / step)
	for i in count:
		var z := -0.80 + 1.68 * i / float(count - 1)
		var half := 0.05
		for k in 24:
			var p: Vector3 = skin.call(z, k / 23.0, 0.05)
			if p.y <= floor_y:
				half = p.x
		Craft.block(boat, plank, Vector3(half * 2.0, 0.05, step * 0.94), Vector3(0, floor_y, z * length * 0.5), Vector3.ZERO, 0.01)
	if not ship:
		for z: float in ([-0.35, 0.12, 0.6] if kind == "row" else [-0.5, 0.62]):
			var p: Vector3 = skin.call(z, 0.82, 0.02)
			Craft.block(boat, plank, Vector3(p.x * 2.0, 0.07, 0.34), Vector3(0, p.y - 0.06, p.z))
	if kind == "row":
		for side: float in [-1.0, 1.0]:   # remos apoiados na proa
			var b := Vector3(side * 0.34, sheer * 1.1, -length * 0.38)
			Craft.tube(boat, plank, [Vector3(side * 0.22, floor_y + 0.18, length * 0.30), b], 0.03, 6)
			Craft.block(boat, plank, Vector3(0.16, 0.03, 0.6), b + Vector3(0, 0.02, -0.2), Vector3(-4, 0, 0))
		_coil(boat, Vector3(0, floor_y + 0.05, -length * 0.30))
	else:
		if ship:
			_galleon(boat, skin, length, sheer, trim_hex)
		else:
			_rig(boat, skin, length, sheer, trim_hex, false)
		var post: Vector3 = skin.call(1.0, 0.0, 0.0)   # leme com cana
		Craft.block(boat, dark, Vector3(0.08, sheer + depth + 0.5, 0.45), Vector3(0, (sheer - depth) * 0.5, post.z + 0.24))
		Craft.tube(boat, plank, [Vector3(0, sheer * 1.75, post.z + 0.2), Vector3(0, sheer * 1.9, post.z - 1.0)], 0.035, 6)
		Craft.barrel(boat, Vector3(-0.35, floor_y, length * 0.16), 0.7)
		_crate(boat, Vector3(0.38, floor_y, length * 0.20), 0.3, 0.55)
		_coil(boat, Vector3(0.1, floor_y + 0.06, -length * 0.26))
	Craft.solid(boat, Vector3.ZERO, Vector3(beam * 1.6, sheer * 2.0, length * 0.86))
	Craft.bake(boat)
	boat.set_meta("rest_y", at.y)
	_boats.append(boat)
	return boat


func _double(hex: String) -> Material:
	if not _hull_mats.has(hex):
		var m := LowPoly.wood_material(hex).duplicate() as StandardMaterial3D
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_hull_mats[hex] = m
	return _hull_mats[hex]


func _strake(boat: Node3D, material: Material, skin: Callable, u: float, radius: float) -> void:
	var line: Array = []
	for i in 25:
		line.append(skin.call(-1.0 + i / 12.0, u, 0.0))
	Craft.tube(boat, material, line, radius, 6)


func _rig(boat: Node3D, skin: Callable, length: float, sheer: float, stripe_hex: String, ship: bool) -> void:
	var wood := Craft.mat("wood", "#6b4c33")
	var rope := Craft.mat("cloth", "#b99f72")
	var cream := Craft.mat("cloth", "#e8dcc0")
	var stripe := Craft.mat("cloth", stripe_hex)
	var tall := length * (0.92 if ship else 0.98)
	var foot := Vector3(0, 0, -length * 0.12)
	var top := foot + Vector3(0, tall, 0.12)
	var thick := length / 7.0
	Craft.tube(boat, wood, [foot, foot + Vector3(0, tall * 0.5, 0.03), top], [0.11 * thick, 0.095 * thick, 0.045 * thick], 9)
	var boom_y := sheer + length * 0.11
	var back := length * 0.50
	Craft.tube(boat, wood, [foot + Vector3(0, boom_y, 0.1), foot + Vector3(0, boom_y + 0.15, back)], 0.055, 7)
	Craft.tube(boat, wood, [foot + Vector3(0, tall * 0.70, 0.1), foot + Vector3(0, tall * 0.90, back * 0.62)], 0.045, 7)
	# Vela grande em panos alternados; o vento abre a barriga para um lado.
	var sail := func(u: float, v: float) -> Vector3:
		var low := foot + Vector3(0, boom_y + 0.12 + u * 0.14, 0.14 + u * (back - 0.2))
		var high := foot + Vector3(0, tall * lerpf(0.69, 0.885, u), 0.14 + u * (back * 0.60 - 0.1))
		var p := low.lerp(high, v)
		p.x += sin(u * PI * 0.85) * sin(v * PI * 0.9 + 0.15) * length * 0.055
		return p
	for panel in 6:
		var rows: Array = []
		for j in 4:
			var line: Array = []
			for i in 13:
				line.append(sail.call(i / 12.0, (panel + j / 3.0) / 6.0))
			rows.append(line)
		Craft.cloth(boat, stripe if panel % 2 == 1 else cream, rows)
	var bow: Vector3 = (skin.call(-1.0, 1.0, 0.0) as Vector3) * Vector3(0, 1, 1)
	var peak := foot + Vector3(0, tall * 0.86, 0)
	var jib: Array = []   # vela de proa, triangular
	for j in 9:
		var v := j / 8.0
		var line: Array = []
		for i in 9:
			var u := i / 8.0
			var p := (bow + Vector3(0, 0.15, 0)).lerp(peak, v).lerp(Vector3(0.25, boom_y, foot.z - 0.2).lerp(peak, v), u)
			p.x += sin(u * PI) * (1.0 - v) * length * 0.045
			line.append(p)
		jib.append(line)
	Craft.cloth(boat, cream, jib)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.12, 0.10]:
			Craft.tube(boat, rope, [skin.call(z, side, 0.0), foot + Vector3(0, tall * 0.88, 0)], 0.016, 4)
	Craft.tube(boat, rope, [bow, top], 0.016, 4)
	Craft.tube(boat, rope, [skin.call(1.0, 0.9, 0.0), foot + Vector3(0, tall * 0.90, back * 0.62)], 0.014, 4)
	var flag: Array = [[], []]
	for i in 9:
		var u := i / 8.0
		flag[0].append(top + Vector3(sin(u * 5.0) * 0.07, 0.0, u * 0.9))
		flag[1].append(top + Vector3(sin(u * 5.0) * 0.07, -0.34 * (1.0 - u * 0.75), u * 0.9))
	Craft.cloth(boat, stripe, flag)


## Navio de carga: castelo de popa, gurupés, dois mastros de pano quadrado,
## enxárcias em escada, cesto da gávea e portinholas na amurada.
func _galleon(boat: Node3D, skin: Callable, length: float, sheer: float, trim_hex: String) -> void:
	var wood := Craft.mat("wood", "#6b4a32")
	var dark := Craft.mat("wood", "#3f2a1d")
	var plank := Craft.mat("wood", "#a98a5e")
	var gold := Craft.mat("wood", trim_hex)
	var rope := Craft.mat("cloth", "#8f7650")
	var sail := Craft.mat("cloth", "#e6d3a8")
	var furl := Craft.mat("cloth", "#d3bd8d")
	var beam: float = (skin.call(0.0, 1.0, 0.0) as Vector3).x
	# Castelo de popa com janelas acesas e varanda.
	var stern: float = length * 0.5
	var w: float = (skin.call(0.9, 1.0, 0.0) as Vector3).x * 2.0
	Craft.block(boat, Craft.mat("wood", "#7c5233"), Vector3(w, 1.5, length * 0.20), Vector3(0, sheer + 1.15, stern - length * 0.10), Vector3.ZERO, 0.06)
	Craft.block(boat, plank, Vector3(w + 0.25, 0.1, length * 0.215), Vector3(0, sheer + 1.95, stern - length * 0.10))
	for y: float in [sheer + 0.55, sheer + 1.85]:
		Craft.block(boat, gold, Vector3(w + 0.16, 0.12, 0.1), Vector3(0, y, stern + 0.04))
	for i in 4:
		Craft.block(boat, Craft.mat("glow", "#ffcf7a", 0.9), Vector3(w * 0.16, 0.62, 0.08), Vector3(w * (-0.33 + i * 0.22), sheer + 1.2, stern + 0.03))
	Craft.block(boat, dark, Vector3(0.7, 1.15, 0.08), Vector3(0, sheer + 0.95, stern - length * 0.205))
	for side: float in [-1.0, 1.0]:
		for i in 5:
			Craft.block(boat, wood, Vector3(0.08, 0.6, 0.08), Vector3(side * w * 0.5, sheer + 2.25, stern - 0.1 - i * length * 0.05))
		Craft.block(boat, gold, Vector3(0.1, 0.08, length * 0.21), Vector3(side * w * 0.5, sheer + 2.55, stern - length * 0.10))
		for i in 4:     # portinholas
			var p: Vector3 = skin.call(-0.42 + i * 0.22, side * 0.80, 0.0)
			Craft.block(boat, dark, Vector3(0.12, 0.42, 0.5), p + Vector3(side * 0.02, 0, 0))
			Craft.block(boat, gold, Vector3(0.08, 0.06, 0.58), p + Vector3(side * 0.06, 0.25, 0))
	Craft.block(boat, gold, Vector3(w, 0.08, 0.08), Vector3(0, sheer + 2.55, stern - 0.05))
	var bow: Vector3 = (skin.call(-1.0, 1.0, 0.0) as Vector3) * Vector3(0, 1, 1)
	var sprit := bow + Vector3(0, 1.25, -length * 0.20)
	Craft.tube(boat, wood, [bow + Vector3(0, -0.1, 1.2), sprit], [0.15, 0.06], 9)
	Craft.ball(boat, gold, bow + Vector3(0, 0.05, -0.15), 0.22, Vector3(0.7, 1.2, 1.0))
	var tips: Array[Vector3] = []
	for mast: Array in [[-0.17, 0.80, 1.0], [0.16, 0.66, 0.82]]:
		var z: float = float(mast[0]) * length
		var tall: float = float(mast[1]) * length
		var size: float = mast[2]
		var foot := Vector3(0, 0, z)
		var top := foot + Vector3(0, tall, 0.15)
		tips.append(top)
		Craft.tube(boat, wood, [foot, foot + Vector3(0, tall * 0.55, 0.05), top], [0.21, 0.17, 0.07], 10)
		# Cesto da gávea.
		var nest := foot + Vector3(0, tall * 0.84, 0.12)
		Craft.lathe(boat, wood, [Vector2(0.0, 0.0), Vector2(0.38, 0.0), Vector2(0.52, 0.5), Vector2(0.47, 0.5), Vector2(0.34, 0.06), Vector2(0.0, 0.06)], nest, 12)
		# Pano de baixo recolhido e o de cima aberto, cheio de vento.
		var low := tall * 0.36
		var high := tall * 0.80
		var wide := beam * 2.0 * size
		for y: float in [low, high]:
			Craft.tube(boat, wood, [foot + Vector3(-wide, y, -0.22), foot + Vector3(0, y + 0.06, -0.26), foot + Vector3(wide, y, -0.22)], [0.05, 0.09, 0.05], 7)
		for i in 7:
			var x := -wide * 0.86 + i * wide * 0.287
			Craft.ball(boat, furl, foot + Vector3(x, low + 0.1, -0.30), 0.22, Vector3(wide * 0.165 / 0.22, 0.75, 0.8))
		var rows: Array = []
		for j in 11:
			var v := j / 10.0
			var line: Array = []
			for i in 17:
				var u := i / 8.0 - 1.0
				var belly := sin(v * PI * 0.92 + 0.1) * (1.0 - 0.55 * u * u)
				line.append(foot + Vector3(u * wide * lerpf(0.92, 0.80, v), lerpf(high - 0.08, low + 0.62, v) + 0.35 * v * (1.0 - u * u) * -0.0 + 0.22 * v * u * u * -1.0, -0.28 - belly * 1.15))
			rows.append(line)
		Craft.cloth(boat, sail, rows)
		for v: int in [3, 7]:    # costuras
			Craft.tube(boat, furl, (rows[v] as Array).map(func(p: Vector3) -> Vector3: return p + Vector3(0, 0, -0.015)), 0.02, 4)
		for side: float in [-1.0, 1.0]:
			var ropes: Array = []
			for k in 4:
				var base: Vector3 = skin.call((z + (k - 1.0) * 0.55) / (length * 0.5), side, 0.0)
				ropes.append([base, nest + Vector3(side * 0.3, 0, 0)])
				Craft.tube(boat, rope, ropes[k], 0.02, 4)
			for r in range(1, 9):
				Craft.tube(boat, rope, [(ropes[0][0] as Vector3).lerp(ropes[0][1], r / 10.0), (ropes[3][0] as Vector3).lerp(ropes[3][1], r / 10.0)], 0.014, 4)
			Craft.tube(boat, rope, [foot + Vector3(side * wide * 0.8, low + 0.62, -0.3), skin.call((z + 1.6) / (length * 0.5), side, 0.0)], 0.014, 4)
		var flag: Array = [[], []]
		for i in 9:
			var u := i / 8.0
			flag[0].append(top + Vector3(sin(u * 5.0) * 0.09, 0.0, u * 1.2))
			flag[1].append(top + Vector3(sin(u * 5.0) * 0.09, -0.45 * (1.0 - u * 0.75), u * 1.2))
		Craft.cloth(boat, Craft.mat("cloth", "#b0382f"), flag)
	Craft.tube(boat, rope, [sprit, tips[0]], 0.018, 4)
	Craft.tube(boat, rope, [tips[0], tips[1]], 0.018, 4)
	Craft.tube(boat, rope, [tips[1], Vector3(0, sheer + 2.6, stern)], 0.018, 4)
	for i in 5:
		_crate(boat, Vector3([-0.8, 0.1, 0.9, -0.5, 0.6][i], 0.44, [0.3, 0.6, 0.2, -4.4, -4.2][i]), i * 0.4, [0.8, 0.7, 0.75, 0.7, 0.6][i])


# --- Gente do cais ------------------------------------------------------------

func _people() -> void:
	add_child(preload("res://scripts/world/desert_ship.gd").new())
	var ground := WorldTerrain.QUAY_H + 0.04
	VillageNpc.place_service(self, "merchant", Vector3(23, ground, 310), "Raul, Poções / Raul, Potions")
	VillageNpc.place_service(self, "keeper", Vector3(28.0, ground, 310.5), "", "", -PI * 0.5)      # de frente para o marco de viagem
	VillageNpc.place_service(self, "blacksmith", Vector3(34, ground, 311), "Dário, Ferreiro do Porto / Dario, Harbor Blacksmith", "smith_harbor")
	# Mestre do porto: o encapuzado verde do lote de modelos da vila.
	var master := FieldNpc.new()
	master.name = "HarborMaster"
	master.quest_id = "harbor_pier"
	master.model_id = "green_hood"
	master.rest_yaw = PI
	master.position = WorldTerrain.snap(Vector3(7.4, 0, 310.6), 0.08)
	add_child(master)
	await WorldBuild.breathe()
	var fisher := FieldNpc.new()
	fisher.name = "HarborFisher"
	fisher.quest_id = "harbor_nets"
	fisher.outfit = ["fisher", Color("#c99a32"), {"skin": "morena", "hair": "medio", "hair_color": "grisalho", "beard": "nenhuma", "body_type": "feminino", "feet": "botas"}]
	fisher.rest_yaw = PI
	fisher.position = WorldTerrain.snap(Vector3(-1.4, 0, 315.6))
	add_child(fisher)
	await WorldBuild.breathe()
	for spec: Array in [
		["Nando, marinheiro / Sailor", [Vector3(17.0, DECK_Y + 0.04, 343.0)], "sailor", Color("#23395b"), {"skin": "clara", "hair_color": "ruivo", "feet": "botas"}, PI * 0.25,
			"O navio grande só sai quando o píer aguentar a carga. Fale com o Caio. / The big ship sails once the pier can bear the cargo. Talk to Caio."],
		["Tonho, marujo / Deckhand", [Vector3(24.5, 0, 321.8), Vector3(33, 0, 307.4), Vector3(22, 0, 308.8)], "sailor", Color("#8a3b32"), {"skin": "oliva", "hair_color": "preto", "feet": "botas"}, NAN,
			"Carrego caixa daqui pra lá o dia todo. Se cair no mar, nade até a praia! / I haul crates all day. Fall in the sea, swim for the beach!"],
		["Dona Cida, feirante / Market Seller", [Vector3(25.0, 1.04, 318.2)], "sailor", Color("#7d4a6e"), {"skin": "morena", "body_type": "feminino", "hair_color": "castanho", "feet": "botas"}, 0.0,
			"Peixe fresco, fruta da roça! Traga o que pescar que eu conto as novidades do mar. / Fresh fish and fruit! Bring your catch and I will share news from the sea."],
		["Juca, estivador / Dockworker", [Vector3(30, 0, 307.4), Vector3(20.8, 0, 324.0), Vector3(10.5, 0, 323.6)], "fisher", Color("#6b7d4a"), {"skin": "negra", "hair_color": "preto", "feet": "botas"}, NAN,
			"Se a pilha de caixas cair, não fui eu. / If the crate pile falls, it was not me."],
		["Seu Beto, pescador / Old Fisherman", [Vector3(4.5, DECK_Y + 0.04, 351.6)], "fisher", Color("#3f6f78"), {"skin": "bronzeada", "hair_color": "grisalho", "feet": "botas"}, -PI * 0.5,
			"Na outra ponta do píer o peixe morde mais. Sem vara? A Iara dá uma a quem ajuda com as redes. / Fish bite better at the far end of the pier. No rod? Iara gives one to whoever helps with her nets."],
	]:
		var who := Resident.new()
		who.name = str(spec[0]).get_slice(",", 0).replace(" ", "")
		who.display_name = spec[0]
		who.stops.append_array(spec[1])
		who.uniform = [spec[2], spec[3]]
		who.appearance = spec[4]
		who.deck_yaw = spec[5]
		who.story = spec[6]
		if who.name == "SeuBeto":
			who.fishing_at = Vector3(0.6, 0.05, 351.6)
		add_child(who)
		await WorldBuild.breathe()
	var guard := Resident.new()
	guard.name = "HarborGuard"
	guard.display_name = "Brás, guarda do porto / Harbor Guard"
	guard.stops.append_array([Vector3(14, 0, 309.5), Vector3(0, 0, 308), Vector3(13, 0, 320)])
	guard.model_path = "res://assets/world/incoming_tripo/armored_guard.glb"
	guard.story = "De dia o cais é calmo. À noite, só confie na luz do farol. / Days are calm here. At night, trust only the lighthouse."
	add_child(guard)
	await WorldBuild.breathe()


func _process(delta: float) -> void:
	_sea_clock += delta
	for i in _boats.size():
		_boats[i].position.y = float(_boats[i].get_meta("rest_y")) + sin(_sea_clock * 1.1 + i * 2.0) * 0.055
		_boats[i].rotation.z = sin(_sea_clock * 0.8 + i * 1.7) * 0.022
		_boats[i].rotation.x = sin(_sea_clock * 0.65 + i) * 0.010
