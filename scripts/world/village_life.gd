extends Node3D
## Polimento da vila, em camadas:
##  1. Estrutura: um anel calçado em volta da praça e ruas de pedra de cada porta
##     até ele, traçadas por A* entre as casas (nenhuma rua atravessa parede).
##  2. Identidade: placas com o nome dos prédios, estandartes azul-petróleo e
##     dourado (a libré da vila) e bandeirolas entre os lampiões da praça.
##  3. Atmosfera: lanterna em cada porta (acende à noite) e fumaça nas chaminés.
##  4. Vida: aldeões que andam pelas ruas e galinhas na horta do ancião.
## É filho da Village: tudo em coordenadas locais da vila.

const WorldBuild = preload("res://scripts/core/world_build.gd")
const Village = preload("res://scripts/world/village.gd")
const LowPoly = preload("res://scripts/core/low_poly.gd")
const Craft = preload("res://scripts/world/village_craft.gd")
const Paving = preload("res://scripts/world/village_paving.gd")
const CreatedHeroVisual = preload("res://scripts/player/created_hero_visual.gd")
const NightLamp = preload("res://scripts/world/night_lamp.gd")

const TEAL := Color("#1d6a70")
const GOLD := Color("#f2c14e")
const CRIMSON := Color("#9c2b2b")
const CREAM := Color("#eadfc4")
## Raio externo do anel calçado (a praça vai até Village.PLAZA_RADIUS).
const RING := 11.4
const CASTLE_GATE := Vector3(0, 0, -51.5)
const GRID := 44   # A* cobre de -44 a +44 m em volta do centro da vila

## Nomes das placas (os prédios com função).
const SIGNS := {"Taverna": "Taverna", "Ferraria": "Ferraria", "Mercado": "Mercado", "Quartel": "Quartel", "Estalagem": "Estalagem", "Casa do Ancião": "Ancião"}

var astar := AStarGrid2D.new()
var _rng := RandomNumberGenerator.new()
var _doors: Array[Vector3] = []      # ponto em frente a cada porta
var _house_rects: Array = []         # [centro, meia-largura, meia-profundidade, yaw]


func _ready() -> void:
	WorldBuild.begin(self)
	_rng.seed = 5527
	for recipe: Array in Village.HOUSES:
		var half := Vector2(float(recipe[1]), float(recipe[2])) * Village.CELL * 0.5
		_house_rects.append([recipe[0], half, float(recipe[3])])
		var door_x := 0.0 if str(recipe[6]) in Village.ENTERABLE else -half.x + Village.CELL * (float(int(recipe[1]) / 2) + 0.5)
		_doors.append((recipe[0] as Vector3) + Vector3(door_x, 0, half.y + 1.4).rotated(Vector3.UP, float(recipe[3])))
	for data: Array in Village.TRIPO_HOUSES:
		var half: Vector2 = data[2]
		_house_rects.append([data[1], half, PI * 0.5])
		_doors.append((data[1] as Vector3) + Vector3(0, 0, half.y + 1.5).rotated(Vector3.UP, PI * 0.5))
	# Igreja do Ermo no canto sudoeste, com porta aberta a leste (+X).
	_house_rects.append([Village.CHURCH_AT, Village.CHURCH_HALF, 0.0])
	_doors.append(Village.CHURCH_AT + Vector3(Village.CHURCH_HALF.x + 1.5, 0, 0))
	_build_grid()
	await WorldBuild.breathe()
	_paving()
	await WorldBuild.breathe()
	_signs_and_banners()
	await WorldBuild.breathe()
	_bunting()
	await WorldBuild.breathe()
	_door_lanterns()
	await WorldBuild.breathe()
	_chimney_smoke()
	await WorldBuild.breathe()
	_yard_props()
	await WorldBuild.breathe()
	Craft.bake(self)   # enfeites parados numa malha por material
	await WorldBuild.breathe()
	await _villagers()
	_chickens()
	WorldBuild.done(self)


# --- 1. Estrutura ---------------------------------------------------------------

func _build_grid() -> void:
	astar.region = Rect2i(-GRID, -GRID, GRID * 2, GRID * 2)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	# Casas (com folga de 1 m) e os objetos da praça e dos quintais.
	var blocks := [
		[Village.PLAZA_CENTER, 2.6], [Vector3(4.6, 0, -3.0), 1.6], [Village.PLAZA_CENTER + Vector3(4.8, 0, -0.8), 1.2],
		[Vector3(8.5, 0, 2.4), 2.4], [Village.SMITHY_AT, 2.5], [Vector3(12.9, 0, -4.5), 1.6], [Vector3(15.1, 0, -4.5), 1.6],
		[Vector3(18.3, 0, -4.5), 1.6], [Vector3(20.6, 0, -4.5), 1.6],
		[Vector3(-18.4, 0, 11.9), 2.0],
		[Vector3(-5.6, 0, -10.6), 1.7], [Vector3(-8.0, 0, -9.4), 1.3], [Vector3(5.0, 0, -12.1), 1.4],
		[Vector3(10.7, 0, -4.9), 1.4], [Vector3(-9.6, 0, 6.2), 1.0], [Vector3(4.2, 0, -9.6), 1.0], [Vector3(-16.8, 0, -8.4), 0.9],
		[Vector3(21.5, 0, 25.0), 3.4], [Vector3(-8.6, 0, 7.6), 0.8],
		[Vector3(-3.8, 0, -12.0), 1.0], [Vector3(-8.2, 0, 4.4), 1.0], [Vector3(-16.5, 0, 22.5), 1.0], [Vector3(-16.5, 0, 32.5), 1.0],
	]
	for k in 4:
		var a := TAU * (float(k) + 0.5) / 4.0
		blocks.append([Village.PLAZA_CENTER + Vector3(cos(a), 0, sin(a)) * 3.6, 1.1])   # bancos
		blocks.append([Village.PLAZA_CENTER + Vector3(cos(a), 0, sin(a)) * (Village.PLAZA_RADIUS - 0.5), 0.6])   # lampiões
	blocks.append_array(Village.Dress.obstacles())
	for ix in range(-GRID, GRID):
		for iz in range(-GRID, GRID):
			var p := Vector3(ix + 0.5, 0, iz + 0.5)
			var solid := false
			for r: Array in _house_rects:
				var local := (p - (r[0] as Vector3)).rotated(Vector3.UP, -float(r[2]))
				if absf(local.x) < (r[1] as Vector2).x + 1.0 and absf(local.z) < (r[1] as Vector2).y + 1.0:
					solid = true
					break
			if not solid:
				for b: Array in blocks:
					if Vector2(p.x - b[0].x, p.z - b[0].z).length() < float(b[1]):
						solid = true
						break
			# Horta cercada do ancião, adro da igreja e o lado de fora do muro de árvores.
			if p.x > -21.0 and p.x < -10.5 and p.z > -21.0 and p.z < -15.0:
				solid = true
			if p.x > -39.0 and p.x < -33.0 and p.z > 22.5 and p.z < 33.5:
				solid = true
			if Vector2(p.x, p.z).length() > 42.0 and absf(p.z - Village.PLAZA_CENTER.z) > 3.0:
				solid = true
			if solid:
				astar.set_point_solid(Vector2i(ix, iz), true)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x), -GRID, GRID - 1), clampi(floori(p.z), -GRID, GRID - 1))


## Célula livre mais próxima (portas e alvos podem cair numa célula ocupada).
func _free_cell(p: Vector3) -> Vector2i:
	var c := _cell(p)
	for r in 6:
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var q := c + Vector2i(dx, dz)
				if astar.is_in_boundsv(q) and not astar.is_point_solid(q):
					return q
	return c


## Caminho livre entre dois pontos, sem os zigue-zagues da grade.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var ids := astar.get_id_path(_free_cell(from), _free_cell(to))
	var pts := PackedVector3Array()
	for id in ids:
		pts.append(Vector3(id.x + 0.5, 0, id.y + 0.5))
	if pts.size() < 3:
		return pts
	# Puxa o barbante: pula pontos enquanto a reta continuar livre.
	var out := PackedVector3Array([pts[0]])
	var i := 0
	while i < pts.size() - 1:
		var j := pts.size() - 1
		while j > i + 1 and not _clear_line(pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	return out


func _clear_line(a: Vector3, b: Vector3) -> bool:
	var steps := int(a.distance_to(b) / 0.4) + 1
	for k in steps + 1:
		var p := a.lerp(b, float(k) / float(steps))
		for off: Vector3 in [Vector3.ZERO, Vector3(0.45, 0, 0.45), Vector3(-0.45, 0, -0.45), Vector3(0.45, 0, -0.45), Vector3(-0.45, 0, 0.45)]:
			if astar.is_point_solid(_cell(p + off)):
				return false
	return true


## Um piso só: praça, estradas, ruas de cada porta, feira e oficina.
func _paving() -> void:
	var plaza := Village.PLAZA_CENTER
	var main: Array = [
		[PackedVector3Array([plaza, Vector3(34, 0, 0.5)]), 1.9],                                             # estrada leste
		[Paving.smooth(PackedVector3Array([plaza, Vector3(-13, 0, 1), Vector3(-23, 0, -2), Vector3(-26, 0, -2)])), 1.5],   # poente
		[Paving.smooth(PackedVector3Array([plaza, Vector3(6, 0, -8), Vector3(7, 0, -18), Vector3(7, 0, -34), Vector3(1, 0, -44), CASTLE_GATE])), 2.4],   # castelo
	]
	var paths: Array = main.duplicate()
	var k := 0
	for door: Vector3 in _doors:
		var target := plaza + (door - plaza).normalized() * (RING - 1.0)
		var best := door.distance_to(target)
		for road: Array in main:
			var line: PackedVector3Array = road[0]
			for i in line.size() - 1:
				var p := Geometry3D.get_closest_point_to_segment(door, line[i], line[i + 1])
				if door.distance_to(p) < best:
					best = door.distance_to(p)
					target = p
		var pts := path(door, target)
		if pts.is_empty():
			continue
		pts[0] = door
		pts.append(target)
		paths.append([Paving.smooth(pts), 0.95])
		k += 1
	paths.append([PackedVector3Array([Vector3(12.6, 0, -4.1), Vector3(20.8, 0, -4.1)]), 2.2])   # feira
	paths.append([PackedVector3Array([Village.SMITHY_AT + Vector3(1.2, 0, -0.4), Vector3(-5.5, 0, 8.5)]), 1.4])
	paths.append([PackedVector3Array([Vector3(0.3, 0, -43.5), CASTLE_GATE]), 3.7])   # subida real
	paths.append([PackedVector3Array([CASTLE_GATE, Vector3(0, 0, -61.5)]), 2.8])   # pátio do castelo
	paths.append([PackedVector3Array([Vector3(-12.5, 0, -57.2), Vector3(12.5, 0, -57.2)]), 3.6])
	var discs: Array = [[Vector3(0, 0, -57.0), 4.6], [Vector3(0.5, 0, -42.6), 4.4], [plaza, RING], [Village.SMITHY_AT + Vector3(0.9, 0, 0), 2.7]]
	var base: Vector3 = (get_parent() as Node3D).global_position
	Paving.build(self, paths, discs, plaza, RING,
			func(x: float, z: float) -> float: return WorldTerrain.height_at(base.x + x, base.z + z) - base.y + 0.05)


# --- 2. Identidade --------------------------------------------------------------

func _signs_and_banners() -> void:
	var wood := LowPoly.material("#5a3b23")
	var iron := LowPoly.material("#2a2c31", 0.5)
	for recipe: Array in Village.HOUSES:
		var label := str(recipe[6])
		if not SIGNS.has(label) or label in Village.ENTERABLE:
			continue
		var half := Vector2(float(recipe[1]), float(recipe[2])) * Village.CELL * 0.5
		var yaw := float(recipe[3])
		var door_x := -half.x + Village.CELL * (float(int(recipe[1]) / 2) + 0.5)
		# Placa pendurada num braço de ferro ao lado da porta.
		var holder := Node3D.new()
		holder.position = (recipe[0] as Vector3) + Vector3(door_x + 1.25, 2.55, half.y + 0.05).rotated(Vector3.UP, yaw)
		holder.rotation.y = yaw
		add_child(holder)
		LowPoly.box(holder, iron, Vector3(0.05, 0.05, 0.9), Vector3(0, 0.32, 0.45))
		LowPoly.box(holder, wood, Vector3(0.08, 0.5, 0.82), Vector3(0, 0.0, 0.5))
		var text := Label3D.new()
		text.text = str(SIGNS[label])
		text.font_size = 40
		text.outline_size = 6
		text.pixel_size = 0.0045
		text.modulate = CREAM
		text.outline_modulate = Color(0.1, 0.06, 0.03)
		text.position = Vector3(0.06, 0.0, 0.5)
		text.rotation.y = PI * 0.5
		holder.add_child(text)
		var back := text.duplicate() as Label3D
		back.position = Vector3(-0.06, 0.0, 0.5)
		back.rotation.y = -PI * 0.5
		holder.add_child(back)
		# Estandarte da vila na fachada do quartel e da taverna.
		if label in ["Quartel", "Taverna"]:
			for side: float in [-1.0, 1.0]:
				_banner(self, (recipe[0] as Vector3) + Vector3(side * (half.x - 0.7), 2.9, half.y + 0.12).rotated(Vector3.UP, yaw), yaw)


## Estandarte vertical: pano azul-petróleo com faixa e losango dourados.
func _banner(parent: Node3D, at: Vector3, yaw: float) -> void:
	var b := Node3D.new()
	b.position = at
	b.rotation.y = yaw
	parent.add_child(b)
	LowPoly.box(b, LowPoly.material("#3a2a1c"), Vector3(0.9, 0.06, 0.06), Vector3(0, 0.05, 0))
	var cloth := LowPoly.material(TEAL)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	LowPoly.box(b, cloth, Vector3(0.74, 1.5, 0.02), Vector3(0, -0.72, 0))
	LowPoly.box(b, LowPoly.material(GOLD), Vector3(0.74, 0.09, 0.03), Vector3(0, -1.4, 0))
	LowPoly.box(b, LowPoly.material(GOLD), Vector3(0.24, 0.24, 0.03), Vector3(0, -0.6, 0), Vector3(0, 0, 45))
	# Ponta em V embaixo.
	for s: float in [-1.0, 1.0]:
		LowPoly.box(b, cloth, Vector3(0.38, 0.3, 0.02), Vector3(s * 0.18, -1.55, 0), Vector3(0, 0, s * 35.0))


## Fieiras de bandeirolas entre os lampiões da praça (curvam com o peso).
func _bunting() -> void:
	var colors := [TEAL, GOLD, CRIMSON, CREAM]
	var posts: Array[Vector3] = []
	for k in 4:
		var a := TAU * (float(k) + 0.5) / 4.0
		posts.append(Village.PLAZA_CENTER + Vector3(cos(a), 0, sin(a)) * (Village.PLAZA_RADIUS - 0.5) + Vector3(0, 2.5, 0))
	var cord := LowPoly.material("#3b2c20")
	var n := 0
	for k in 4:
		var a := posts[k]
		var b := posts[(k + 1) % 4]
		var segs := 14
		var prev := a
		for i in range(1, segs + 1):
			var t := float(i) / float(segs)
			var p := a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.7, 0)
			LowPoly.limb(self, cord, prev, p, 0.012, 0.012, 4)
			if i < segs:
				var flag := MeshInstance3D.new()
				var tri := PrismMesh.new()
				tri.size = Vector3(0.32, 0.4, 0.015)
				tri.left_to_right = 0.5
				flag.mesh = tri
				var mat := LowPoly.material(colors[n % colors.size()])
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				flag.material_override = mat
				flag.position = p - Vector3(0, 0.22, 0)
				flag.rotation = Vector3(PI, atan2((b - a).x, (b - a).z) + PI * 0.5, 0)
				add_child(flag)
				n += 1
			prev = p


# --- 3. Atmosfera ---------------------------------------------------------------

func _door_lanterns() -> void:
	var iron := LowPoly.material("#26282c", 0.5)
	var glass := LowPoly.material("#ffd58a", 0.0, 1.4)
	for i in Village.HOUSES.size():
		var recipe: Array = Village.HOUSES[i]
		if str(recipe[6]) in Village.ENTERABLE:
			continue
		var half := Vector2(float(recipe[1]), float(recipe[2])) * Village.CELL * 0.5
		var yaw := float(recipe[3])
		var door_x := -half.x + Village.CELL * (float(int(recipe[1]) / 2) + 0.5)
		var at := (recipe[0] as Vector3) + Vector3(door_x - 1.0, 2.15, half.y + 0.22).rotated(Vector3.UP, yaw)
		LowPoly.box(self, iron, Vector3(0.05, 0.05, 0.3), at + Vector3(0, 0.22, 0) - Vector3(0, 0, 0.1).rotated(Vector3.UP, yaw), Vector3(0, rad_to_deg(yaw), 0))
		LowPoly.box(self, iron, Vector3(0.22, 0.05, 0.22), at + Vector3(0, 0.17, 0))
		LowPoly.box(self, glass, Vector3(0.16, 0.24, 0.16), at)
		LowPoly.box(self, iron, Vector3(0.2, 0.04, 0.2), at - Vector3(0, 0.14, 0))
		var lamp := OmniLight3D.new()
		lamp.set_script(NightLamp)
		lamp.light_color = Color("#ffbf70")
		lamp.light_energy = 0.0
		lamp.omni_range = 4.2
		lamp.shadow_enabled = false
		lamp.position = at
		lamp.add_to_group("night_lights")
		add_child(lamp)


func _chimney_smoke() -> void:
	for recipe: Array in Village.HOUSES:
		if str(recipe[6]) in Village.ENTERABLE:
			continue
		var w := int(recipe[1])
		var d := int(recipe[2])
		if w * d < 6:
			continue
		var top := float(recipe[5]) * Village.WALL_H
		var local := Vector3(float(w * 2) * 0.25, top + 2.3, -float(d * 2) * 0.15)
		var smoke := GPUParticles3D.new()
		smoke.amount = 14
		smoke.lifetime = 4.5
		smoke.preprocess = 4.0
		smoke.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 9, 6))
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0.15, 1, 0.05)
		pm.spread = 12.0
		pm.initial_velocity_min = 0.45
		pm.initial_velocity_max = 0.7
		pm.gravity = Vector3(0.12, 0.08, 0)
		pm.scale_min = 0.6
		pm.scale_max = 1.0
		var grow := Curve.new()
		grow.add_point(Vector2(0, 0.35))
		grow.add_point(Vector2(1, 1.6))
		var grow_tex := CurveTexture.new()
		grow_tex.curve = grow
		pm.scale_curve = grow_tex
		var fade := Gradient.new()
		fade.set_color(0, Color(0.82, 0.8, 0.78, 0.55))
		fade.set_color(1, Color(0.82, 0.8, 0.78, 0.0))
		var fade_tex := GradientTexture1D.new()
		fade_tex.gradient = fade
		pm.color_ramp = fade_tex
		smoke.process_material = pm
		var puff := SphereMesh.new()
		puff.radius = 0.35
		puff.height = 0.7
		puff.radial_segments = 8
		puff.rings = 4
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color.WHITE
		puff.material = mat
		smoke.draw_pass_1 = puff
		smoke.position = (recipe[0] as Vector3) + local.rotated(Vector3.UP, float(recipe[3]))
		add_child(smoke)


# --- 4. Vida --------------------------------------------------------------------

func _yard_props() -> void:
	var wood := LowPoly.material("#6b4a2e")
	# Fardos de feno perto do quartel (cavalos dos cavaleiros): cantos moles, cordas e palha solta.
	for at: Vector3 in [Vector3(-6.2, 0, -21.6), Vector3(-7.4, 0, -21.2), Vector3(-6.8, 0.60, -21.4)]:
		var bale := Craft.node(self, at, deg_to_rad(_rng.randf_range(-15, 15)))
		for layer in 4:
			Craft.block(bale, Craft.mat("cloth", ["#c9a64c", "#d9ba62"][layer % 2]), Vector3(1.12 - 0.04 * (layer % 2), 0.17, 0.72 - 0.03 * (layer % 2)), Vector3(0, 0.08 + layer * 0.15, 0), Vector3.ZERO, 0.055)
		for x: float in [-0.3, 0.3]:
			Craft.block(bale, Craft.mat("cloth", "#8a5a30"), Vector3(0.045, 0.64, 0.75), Vector3(x, 0.305, 0), Vector3.ZERO, 0.02)
		for k in 16:
			var side := Vector3(_rng.randf_range(-0.58, 0.58), _rng.randf_range(0.04, 0.6), 0.36 * signf(_rng.randf() - 0.5)) if k % 3 != 0 else Vector3(0.56 * signf(_rng.randf() - 0.5), _rng.randf_range(0.04, 0.6), _rng.randf_range(-0.34, 0.34))
			Craft.tube(bale, Craft.mat("cloth", "#e6cd80"), [side, side * 1.09 + Vector3(_rng.randf_range(-0.08, 0.08), _rng.randf_range(-0.06, 0.07), _rng.randf_range(-0.05, 0.05))], 0.009, 3)
		Craft.bake(bale)
	# Sacos de grão junto às bancas do mercado.
	for at: Vector3 in [Vector3(12.0, 0, -3.5), Vector3(22.0, 0, -5.4), Vector3(22.3, 0, -4.7)]:
		Craft.sack(self, at)
	# Varal com roupa entre duas casas do sul.
	var a := Vector3(-7.0, 2.0, 21.0)
	var b := Vector3(-2.6, 2.0, 22.6)
	for p: Vector3 in [a, b]:
		LowPoly.limb(self, wood, Vector3(p.x, 0, p.z), p + Vector3(0, 0.1, 0), 0.05, 0.05, 6)
	LowPoly.limb(self, LowPoly.material("#ddd3bd"), a, b, 0.01, 0.01, 4)
	var cloths := [Color("#e8e2d0"), TEAL, Color("#b5523c"), Color("#d9c27a")]
	for i in 4:
		var mat := LowPoly.material(cloths[i])
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var t := 0.2 + float(i) * 0.2
		LowPoly.box(self, mat, Vector3(0.55, 0.65, 0.02), a.lerp(b, t) - Vector3(0, 0.36, 0), Vector3(0, rad_to_deg(atan2((b - a).x, (b - a).z)) + 90.0, 0))
	# Floreiras nas janelas da frente das casas de reboco.
	var box_mat := LowPoly.material("#6b4a2e")
	for recipe: Array in Village.HOUSES:
		if str(recipe[4]) != "plaster" or str(recipe[6]) in Village.ENTERABLE:
			continue
		var half := Vector2(float(recipe[1]), float(recipe[2])) * Village.CELL * 0.5
		var door_x := -half.x + Village.CELL * (float(int(recipe[1]) / 2) + 0.5)
		for i in int(recipe[1]):
			var x := -half.x + Village.CELL * (float(i) + 0.5)
			if absf(x - door_x) < 0.1:
				continue
			var at := (recipe[0] as Vector3) + Vector3(x, 0.95, half.y + 0.22).rotated(Vector3.UP, float(recipe[3]))
			LowPoly.box(self, box_mat, Vector3(1.1, 0.2, 0.26), at, Vector3(0, rad_to_deg(float(recipe[3])), 0))
			for f in 4:
				var bloom := LowPoly.material([Color("#e46a8a"), Color("#f2c14e"), Color("#f4f0e6"), Color("#b77be0")][(f + i) % 4])
				LowPoly.box(self, bloom, Vector3(0.16, 0.16, 0.16), at + Vector3(-0.38 + f * 0.25, 0.17, 0).rotated(Vector3.UP, float(recipe[3])))


func _villagers() -> void:
	var looks := [
		{"skin": "clara", "hair": "medio", "hair_color": "castanho", "top": "tunica", "top_color": "ocre", "bottom": "calca", "bottom_color": "terra", "body_type": "feminino"},
		{"skin": "morena", "hair": "topete", "hair_color": "preto", "top": "camisa", "top_color": "linho", "bottom": "calca", "bottom_color": "carvao"},
		{"skin": "oliva", "hair": "careca", "top": "colete", "top_color": "ardosia", "bottom": "calca", "bottom_color": "areia", "height": 0.94, "weight": 0.6},
		{"skin": "pessego", "hair": "medio", "hair_color": "ruivo", "top": "tunica", "top_color": "ameixa", "bottom": "calca", "bottom_color": "castanho", "body_type": "feminino", "height": 0.95},
		{"skin": "escura", "hair": "topete", "hair_color": "grisalho", "top": "camisa", "top_color": "pinho", "bottom": "calca", "bottom_color": "oliva", "height": 1.03},
	]
	var spots: Array[Vector3] = _doors.duplicate()
	for k in 6:
		var a := TAU * float(k) / 6.0
		spots.append(Village.PLAZA_CENTER + Vector3(cos(a), 0, sin(a)) * 9.6)
	for i in looks.size():
		var walker := Villager.new()
		walker.name = "Villager%d" % i
		walker.life = self
		# Casa → ofício → praça → taverna → casa.
		var job: int = [5, 3, 21, 7, 0][i]
		walker.spots = [spots[i * 3], spots[job], spots[_doors.size() + i], spots[1]]
		walker.look = looks[i]
		walker.position = spots[(i * 3) % spots.size()]
		walker.seed_value = 900 + i
		add_child(walker)
		await WorldBuild.breathe()


func _chickens() -> void:
	for i in 5:
		var hen := Chicken.new()
		hen.name = "Chicken%d" % i
		hen.seed_value = 40 + i
		hen.position = Vector3(_rng.randf_range(-19.5, -12.0), 0, _rng.randf_range(-20.2, -16.0))
		add_child(hen)


## Aldeão: anda pelas ruas de ponto em ponto (A* da vila), para um pouco e segue.
## Só enfeite: cada máquina anima o seu, sem rede e sem colisão.
class Villager extends Node3D:
	const SPEED := 1.25
	var life: Node
	var spots: Array[Vector3] = []
	var look := {}
	var seed_value := 0
	var _visual: Node3D
	var _path := PackedVector3Array()
	var _wait := 0.0
	var _rng := RandomNumberGenerator.new()
	var _quiet := false
	var _motion := preload("res://scripts/world/resident_motion.gd").new()
	var _stop := 0
	var _homeward := false
	var activity := "rest"
	var _director: Node

	func _ready() -> void:
		_rng.seed = seed_value
		_motion.setup(self, false)
		_visual = CreatedHeroVisual.new()
		add_child(_visual)
		_visual.call("apply_appearance", look)
		_visual.call("set_class_gear_enabled", false)   # aldeão não anda armado
		_wait = _rng.randf_range(0.5, 4.0)

	func _physics_process(delta: float) -> void:
		if not _quiet:
			# Sem a silhueta azul atrás das paredes (é só para os jogadores).
			_quiet = true
			_visual.call("disable_xray")
		if _director == null or not is_instance_valid(_director):
			_director = get_tree().get_first_node_in_group("director")
		var director := _director
		var home: bool = director != null and director.get("phase") in ["dusk", "night"]
		if home != _homeward:
			_homeward = home
			_path.clear()
			_wait = 0.0
			_stop = -1
		if _path.is_empty():
			_motion.speed = 0.0
			_visual.set("ground_speed", 0.0)
			if home and _stop == 0:
				activity = "rest"
				return
			_wait -= delta
			if _wait <= 0.0:
				_stop = 0 if home else (_stop + 1) % spots.size()
				_path = life.call("path", position, spots[_stop])
				activity = "walk"
				_wait = _rng.randf_range(3.0, 8.0)
			return
		var goal := _path[0]
		var to := goal - position
		to.y = 0.0
		if to.length() < 0.15 or _motion.blocked > 1.6:
			if _motion.blocked > 1.6:
				_path.clear()
				_motion.blocked = 0
				if home:
					_stop = -1
			else:
				_path.remove_at(0)
			if _path.is_empty() and _stop >= 0:
				activity = ["rest", "work", "talk", "rest"][_stop]
				if activity == "talk":
					_visual.call("action", "cheer", 0, 0.8)
			return
		_visual.set("ground_speed", _motion.advance(self, life.to_global(goal), SPEED, delta))


## Galinha de blocos: cisca, dá uns passinhos e cisca de novo, dentro da horta.
class Chicken extends Node3D:
	var seed_value := 0
	var _rng := RandomNumberGenerator.new()
	var _body: Node3D
	var _head: Node3D
	var _target := Vector3.ZERO
	var _t := 0.0

	func _ready() -> void:
		_rng.seed = seed_value
		var white := LowPoly.material("#f1ece0" if seed_value % 3 else "#b8763e")
		var red := LowPoly.material("#c8322b")
		var beak := LowPoly.material("#e8a43a")
		_body = Node3D.new()
		add_child(_body)
		LowPoly.box(_body, white, Vector3(0.24, 0.22, 0.34), Vector3(0, 0.24, 0))
		LowPoly.box(_body, white, Vector3(0.16, 0.18, 0.1), Vector3(0, 0.36, -0.18), Vector3(-25, 0, 0))   # rabo
		for s: float in [-0.06, 0.06]:
			LowPoly.box(_body, beak, Vector3(0.03, 0.14, 0.03), Vector3(s, 0.07, 0.02))
		_head = Node3D.new()
		_head.position = Vector3(0, 0.38, 0.16)
		_body.add_child(_head)
		LowPoly.box(_head, white, Vector3(0.13, 0.15, 0.13), Vector3(0, 0.04, 0))
		LowPoly.box(_head, red, Vector3(0.04, 0.07, 0.09), Vector3(0, 0.15, 0))
		LowPoly.box(_head, beak, Vector3(0.05, 0.04, 0.07), Vector3(0, 0.03, 0.09))
		_target = position
		_t = _rng.randf() * 3.0

	const VisualSleep = preload("res://scripts/world/visual_sleep.gd")

	func _process(delta: float) -> void:
		if VisualSleep.can_sleep(self, 2.0):
			return
		_t -= delta
		var to := _target - position
		to.y = 0.0
		if to.length() > 0.05:
			position += to.normalized() * minf(0.9 * delta, to.length())
			rotation.y = atan2(to.x, to.z)
			_body.position.y = absf(sin(Time.get_ticks_msec() * 0.02)) * 0.03
			_head.rotation.x = 0.0
		else:
			# Ciscando: a cabeça desce e sobe.
			_head.rotation.x = maxf(0.0, sin(Time.get_ticks_msec() * 0.012 + seed_value)) * 0.9
		if _t <= 0.0:
			_t = _rng.randf_range(1.5, 4.0)
			_target = Vector3(clampf(position.x + _rng.randf_range(-2.0, 2.0), -20.0, -11.6), position.y, clampf(position.z + _rng.randf_range(-1.6, 1.6), -20.4, -15.6))
