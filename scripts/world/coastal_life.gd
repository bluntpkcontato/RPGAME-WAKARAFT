extends Node3D
## Vida costeira da Costa das Marés (local a cada jogador, sem rede):
##  - Siris: andam de lado na areia molhada e seca, levantam as pinças e fogem
##    em disparada lateral quando o herói chega perto.
##  - Peixes costeiros: cardumes tropicais (malha Blender + onda de cauda) em águas rasas
##    + peixes prateados saltando em arco fora d'água com anel de espuma.
##  - Golfinhos: bandos com filhote; saltam em sequência e vêm rodear quem nada perto.
##  - Tubarões: rondam, atacam os cardumes de mar aberto e cercam de longe quem está nadando.
##  - Cardumes de mar aberto (fish_ball.gdshader): bolas de cavalas que se abrem quando atacadas.
##  Quem está longe da câmera dorme (_awake): some, para de animar e só guarda a posição.
##  - Baleias Jubarte (Hunyuan3D): cruzeiro com borrifo de ar (spout), mergulho com cauda erguida
##    (fluke-up) e saltos monumentais (breach) com coluna de espuma.
##  - Peixes-Espada: nado tuniforme veloz em alto-mar com saltos explosivos em arco.

const Craft = preload("res://scripts/world/village_craft.gd")
const FarPlaces = preload("res://scripts/world/far_places.gd")
const MARINE_DIR := "res://assets/world/marine/"
const WaterLife := preload("res://scripts/world/water_life.gd")
const INK_HULL := preload("res://shaders/ink_hull.gdshader")
const WATER_SHADER := preload("res://shaders/frontier_water.gdshader")

const SEA_Y := WorldTerrain.WATER_SURFACE_Y
const COAST_ACTIVE_Z := 235.0      # só atualiza quando a câmera se aproxima da costa
const SPLASH_POOL := 28
const DRUID_DOLPHIN := "res://assets/druid/dolphin"
const FISH_BALL := preload("res://shaders/fish_ball.gdshader")
const SEE_BIG := 95.0         # baleias
const SEE_MID := 68.0         # tubarões, golfinhos, peixes-espada, cardumes
const MAX_WAKES := 5
## Áreas sólidas no mar (Ilha dos Náufragos, ilhotas de pedra, balsas, escada e mirante)
## onde a fauna de mar aberto nunca pode entrar nem saltar por cima.
const HARBOR_EXCLUSION := Rect2(-12.0, 298.0, 64.0, 60.0)
const SEA_OBSTACLES := [
	[Vector2(78.0, 394.0), 26.5],   # Ilha dos Náufragos (praia, falésias e margem)
	[Vector2(57.0, 377.0), 10.5],   # Ilhota noroeste
	[Vector2(104.0, 377.0), 11.5],  # Ilhota nordeste
	[Vector2(55.0, 412.0), 11.5],   # Ilhota sudoeste
	[Vector2(105.0, 397.0), 6.5],   # Balsa a leste da ilha
	[Vector2(99.2, 405.4), 6.5],    # Bote a sudeste da ilha
	[Vector2(75.0, 411.0), 8.5],    # Escada e tablado sul da ilha
	[Vector2(106.0, 321.0), 21.0],  # Mirante dos Rochedos
]

var _rng := RandomNumberGenerator.new()
var _time := 0.0

# Materiais compartilhados (malhas com cor por vértice).
var _vc_mat: StandardMaterial3D
var _vc_double_mat: StandardMaterial3D

# Siris
var _crabs: Array[Dictionary] = []

# Peixes rasos (MultiMesh) + peixes saltadores
var _reef_mms: Array[MultiMesh] = []
var _reef_schools: Array[Dictionary] = []
var _jump_fish: Array[Dictionary] = []

# Golfinhos, Tubarões, Baleias Jubarte e Peixes-Espada
var _dolphins: Array[Dictionary] = []
var _pods: Array[Dictionary] = []
var _balls: Array[Dictionary] = []
var _spray: Array[CPUParticles3D] = []
var _next_spray := 0
var _focus := Vector3.ZERO
var _sharks: Array[Dictionary] = []
var _whales: Array[Dictionary] = []
var _hits: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _next_hit := 0
var _sea_mats: Array[ShaderMaterial] = []
var _sea_searched := false
var _ink: ShaderMaterial          # contorno das baleias
var _ink_mid: ShaderMaterial      # tubarões
var _ink_small: ShaderMaterial    # golfinhos, peixes-espada e saltadores
var _swordfish: Array[Dictionary] = []

# Anéis de espuma/respingo e plumas de borrifo (baleias) reutilizáveis na superfície do mar
var _splashes: Array[Dictionary] = []


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.seed = 20261223
	_init_materials()
	_build_splashes()
	_build_crabs()
	_build_reef_fish()
	_build_jumping_fish()
	_build_spray()
	_build_balls()
	_build_dolphins()
	_build_sharks()
	_build_whales()
	_build_swordfish()


func _init_materials() -> void:
	_vc_mat = StandardMaterial3D.new()
	_vc_mat.vertex_color_use_as_albedo = true
	_vc_mat.roughness = 0.56

	_vc_double_mat = StandardMaterial3D.new()
	_vc_double_mat.vertex_color_use_as_albedo = true
	_vc_double_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_vc_double_mat.roughness = 0.68

	_ink = _ink_line(5.4, 0.13)
	_ink_mid = _ink_line(4.2, 0.06)
	_ink_small = _ink_line(3.4, 0.034)



func _ink_line(px: float, widest: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = INK_HULL
	mat.set_shader_parameter("outline_px", px)
	mat.set_shader_parameter("outline_max_m", widest)
	return mat


static func _load_marine_mesh(file_name: String) -> Mesh:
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


func _spawn_marine_rig(file_name: String, node_name: String, sc: float, default_clip := "swim") -> Dictionary:
	var root_n := Node3D.new()
	root_n.name = node_name
	root_n.scale = Vector3.ONE * sc
	add_child(root_n)
	var anim: AnimationPlayer = null
	var path := MARINE_DIR + file_name
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var model := packed.instantiate()
			root_n.add_child(model)
			for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				# Quem tem textura própria usa a dela; os outros têm cor por vértice.
				var skin := mi.mesh.surface_get_material(0) as BaseMaterial3D
				if skin == null or skin.albedo_texture == null:
					mi.material_override = _vc_mat
				mi.material_overlay = {"whale.glb": _ink, "shark.glb": _ink_mid}.get(file_name, _ink_small)     # contorno preto
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var players := model.find_children("*", "AnimationPlayer", true, false)
			if not players.is_empty():
				anim = players[0] as AnimationPlayer
				for loop_name: String in ["swim", "surge"]:
					if anim.has_animation(loop_name):
						anim.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
				if anim.has_animation(default_clip):
					anim.play(default_clip)
	return {"root": root_n, "anim": anim}


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var focus := _camera_focus(camera)
	# Desativa toda a fauna costeira longe do litoral (cavernas, neve, interior norte).
	var near_coast := focus.x < WorldTerrain.UNDERGROUND_X and focus.z > COAST_ACTIVE_Z
	if visible != near_coast:
		visible = near_coast
		_rest_animations(not near_coast)
	if not near_coast:
		return

	_time += delta
	_focus = focus
	var hero := get_tree().get_first_node_in_group("players") as Node3D
	var hero_pos := hero.global_position if hero != null else Vector3(9999.0, 0.0, 9999.0)

	_update_crabs(delta, hero_pos)
	_update_reef_fish(delta, hero_pos)
	_update_jumping_fish(delta, focus)
	var bather := hero_pos if hero != null and hero.get("swimming") == true else Vector3(9999.0, 0.0, 9999.0)
	_update_balls(delta)
	_update_dolphins(delta, bather)
	_update_sharks(delta, bather)
	_update_whales(delta)
	_update_swordfish(delta)
	_push_sea(delta)
	_update_splashes(delta)


## Esconder não para as animações nem os esqueletos: longe da costa eles também descansam.
var _resting: Array[AnimationPlayer] = []
var _resting_rigs: Array[Node3D] = []


func _rest_animations(rest: bool) -> void:
	if rest:
		for anim: AnimationPlayer in find_children("*", "AnimationPlayer", true, false):
			if anim.active:
				anim.active = false
				_resting.append(anim)
		for group: Array in [_dolphins, _sharks, _whales, _swordfish]:
			for b: Dictionary in group:
				var root_n := b.get("root") as Node3D
				if root_n != null and root_n.process_mode != Node.PROCESS_MODE_DISABLED:
					root_n.process_mode = Node.PROCESS_MODE_DISABLED
					_resting_rigs.append(root_n)
		return
	for anim in _resting:
		if is_instance_valid(anim):
			anim.active = true
	_resting.clear()
	for root_n in _resting_rigs:
		if is_instance_valid(root_n):
			root_n.process_mode = Node.PROCESS_MODE_INHERIT
	_resting_rigs.clear()


## Acorda ou adormece um bicho conforme a distância do que a câmera olha (com folga, para não piscar).
func _awake(b: Dictionary, x: float, z: float, reach: float) -> bool:
	var was: bool = b.get("awake", true)
	var limit := reach + (6.0 if was else 0.0)
	var now := (x - _focus.x) * (x - _focus.x) + (z - _focus.z) * (z - _focus.z) < limit * limit
	if now != was or not b.has("awake"):
		b["awake"] = now
		var root_n := b["root"] as Node3D
		root_n.visible = now
		root_n.process_mode = Node.PROCESS_MODE_INHERIT if now else Node.PROCESS_MODE_DISABLED
		if b.get("anim") != null:
			(b["anim"] as AnimationPlayer).active = now
		for key: String in ["jets", "bursts"]:
			for spray: CPUParticles3D in b.get(key, []):
				spray.visible = now
	return now


func _camera_focus(camera: Camera3D) -> Vector3:
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	if forward.y < -0.05:
		return origin + forward * (origin.y / -forward.y)
	return origin + Vector3(forward.x, 0.0, forward.z).normalized() * 20.0


## Verdadeiro somente em mar fundo livre de ilhas, ilhotas, píeres, barcos e praias rasas.
static func _is_clear_sea(x: float, z: float, min_depth := 1.8, margin := 0.0) -> bool:
	if z < WorldTerrain.coast_z(x) + 4.0 + margin * 0.5:
		return false
	var p2 := Vector2(x, z)
	if HARBOR_EXCLUSION.grow(margin).has_point(p2):
		return false
	for obs: Array in SEA_OBSTACLES:
		var r := float(obs[1]) + margin
		if p2.distance_squared_to(obs[0] as Vector2) < r * r:
			return false
	if not WorldTerrain.is_deep_water(Vector3(x, 0.0, z), min_depth):
		return false
	if margin > 0.5:
		var edge_depth := min_depth * 0.72
		for off: Vector2 in [Vector2(margin, 0.0), Vector2(-margin, 0.0), Vector2(0.0, margin), Vector2(0.0, -margin)]:
			if not WorldTerrain.is_deep_water(Vector3(x + off.x, 0.0, z + off.y), edge_depth):
				return false
	return true


## Empurra suavemente um ponto para fora das áreas proibidas (ilha, ilhotas e porto).
static func _push_out_of_obstacles(p: Vector2, margin: float) -> Vector2:
	var out := p
	for obs: Array in SEA_OBSTACLES:
		var c: Vector2 = obs[0]
		var r := float(obs[1]) + margin
		var delta := out - c
		var d2 := delta.length_squared()
		if d2 < r * r:
			var dir := delta / sqrt(d2) if d2 > 0.0001 else Vector2(0.0, 1.0)
			out = c + dir * r
	var harbor := HARBOR_EXCLUSION.grow(margin)
	if harbor.has_point(out):
		out.y = maxf(out.y, harbor.end.y)
	var min_z := WorldTerrain.coast_z(out.x) + 5.0 + margin
	if out.y < min_z:
		out.y = min_z
	return out


# ==============================================================================
# ANÉIS DE ESPUMA / RESPINGOS NA ÁGUA
# ==============================================================================

func _build_splashes() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.36
	ring.outer_radius = 0.50
	ring.rings = 18
	ring.ring_segments = 5
	for i in SPLASH_POOL:
		var mi := MeshInstance3D.new()
		mi.mesh = ring
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.92, 0.98, 1.0, 0.0)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_splashes.append({"node": mi, "mat": mat, "age": 99.0, "life": 1.0, "max_scale": 1.0})


func _spawn_splash(at: Vector3, max_scale := 2.0, life := 1.1) -> void:
	for s: Dictionary in _splashes:
		if float(s["age"]) >= float(s["life"]):
			var node: MeshInstance3D = s["node"]
			node.position = Vector3(at.x, SEA_Y + 0.04, at.z)
			node.scale = Vector3(0.25, 0.14, 0.25)
			node.visible = true
			s["age"] = 0.0
			s["life"] = life
			s["max_scale"] = max_scale
			return


func _update_splashes(delta: float) -> void:
	for s: Dictionary in _splashes:
		var life: float = s["life"]
		var age: float = float(s["age"]) + delta
		s["age"] = age
		var node: MeshInstance3D = s["node"]
		if age >= life:
			if node.visible:
				node.visible = false
			continue
		var t := age / life
		var radius := lerpf(0.28, float(s["max_scale"]), sqrt(t))
		node.scale = Vector3(radius, 0.14, radius)
		(s["mat"] as StandardMaterial3D).albedo_color.a = (1.0 - t) * 0.72


# ==============================================================================
# 2. SIRIS / CARANGUEJOS NA AREIA
# ==============================================================================

func _build_crabs() -> void:
	var body_mesh := _crab_body_mesh()
	var claws_mesh := _crab_claws_mesh()
	var legs_a_mesh := _crab_legs_mesh(0.0)
	var legs_b_mesh := _crab_legs_mesh(1.0)

	# 24 siris espalhados pela praia oeste, porto, praia leste e Ilha dos Náufragos.
	var zones := [
		Vector2(-172.0, 317.0), Vector2(-164.0, 314.0), Vector2(-150.0, 314.0), Vector2(-140.0, 315.0),
		Vector2(-124.0, 314.0), Vector2(-112.0, 312.0), Vector2(-97.0, 312.0), Vector2(-88.0, 314.0),
		Vector2(-78.0, 316.0), Vector2(-24.0, 316.0), Vector2(-16.0, 318.0), Vector2(56.0, 320.0),
		Vector2(66.0, 322.0), Vector2(76.0, 323.0), Vector2(86.0, 324.0), Vector2(93.0, 324.0),
		Vector2(118.0, 325.0), Vector2(128.0, 326.0), Vector2(65.0, 392.0), Vector2(67.0, 398.0),
		Vector2(72.0, 405.0), Vector2(-132.0, 313.0), Vector2(70.0, 320.0), Vector2(-118.0, 313.0),
	]
	for i in zones.size():
		var p2: Vector2 = zones[i] + Vector2(_rng.randf_range(-2.2, 2.2), _rng.randf_range(-1.5, 1.5))
		var gy := WorldTerrain.height_at(p2.x, p2.y)
		if gy < 0.08:
			p2.y -= 3.0
			gy = WorldTerrain.height_at(p2.x, p2.y)
		var root_n := Node3D.new()
		root_n.name = "Crab_%d" % i
		root_n.position = Vector3(p2.x, gy + 0.04, p2.y)
		root_n.scale = Vector3.ONE * _rng.randf_range(0.85, 1.2)
		add_child(root_n)

		var body := MeshInstance3D.new()
		body.mesh = body_mesh
		body.material_override = _vc_double_mat
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(body)

		var claws := MeshInstance3D.new()
		claws.mesh = claws_mesh
		claws.material_override = _vc_double_mat
		claws.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(claws)

		var legs_a := MeshInstance3D.new()
		legs_a.mesh = legs_a_mesh
		legs_a.material_override = _vc_double_mat
		legs_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(legs_a)

		var legs_b := MeshInstance3D.new()
		legs_b.mesh = legs_b_mesh
		legs_b.material_override = _vc_double_mat
		legs_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_n.add_child(legs_b)

		_crabs.append({
			"root": root_n,
			"claws": claws,
			"legs_a": legs_a,
			"legs_b": legs_b,
			"home": p2,
			"pos": p2,
			"yaw": _rng.randf() * TAU,
			"side_dir": 1.0 if i % 2 == 0 else -1.0,
			"timer": _rng.randf_range(0.5, 2.5),
			"moving": i % 2 == 0,
			"phase": _rng.randf() * TAU,
		})


func _update_crabs(delta: float, hero_pos: Vector3) -> void:
	for c: Dictionary in _crabs:
		var pos: Vector2 = c["pos"]
		if not _awake(c, pos.x, pos.y, 46.0):
			continue
		var home: Vector2 = c["home"]
		var root_n: Node3D = c["root"]
		var claws: Node3D = c["claws"]
		var legs_a: Node3D = c["legs_a"]
		var legs_b: Node3D = c["legs_b"]

		var to_hero := Vector2(hero_pos.x - pos.x, hero_pos.z - pos.y)
		var scared := to_hero.length() < 4.5
		var speed := 0.0
		var move_dir := Vector2.ZERO

		if scared:
			# Foge de lado para longe do herói com as pinças erguidas!
			move_dir = (-to_hero).normalized()
			c["yaw"] = atan2(-move_dir.y, move_dir.x)   # corpo vira 90° para correr de lado
			speed = 2.6
			claws.rotation.x = lerpf(claws.rotation.x, 0.55, 1.0 - exp(-10.0 * delta))
		else:
			claws.rotation.x = lerpf(claws.rotation.x, 0.08 + sin(_time * 2.5 + float(c["phase"])) * 0.08, 1.0 - exp(-6.0 * delta))
			c["timer"] = float(c["timer"]) - delta
			if float(c["timer"]) <= 0.0:
				c["moving"] = not bool(c["moving"])
				c["timer"] = _rng.randf_range(1.0, 2.8) if bool(c["moving"]) else _rng.randf_range(0.8, 2.2)
				if bool(c["moving"]):
					c["side_dir"] = 1.0 if _rng.randf() < 0.5 else -1.0
					# Volta perto de casa se afastou demais.
					if pos.distance_to(home) > 5.5:
						var back := (home - pos).normalized()
						c["yaw"] = atan2(-back.y, back.x)
						c["side_dir"] = 1.0
					else:
						c["yaw"] = float(c["yaw"]) + _rng.randf_range(-0.9, 0.9)
			if bool(c["moving"]):
				var yaw: float = c["yaw"]
				move_dir = Vector2(cos(yaw), -sin(yaw)) * float(c["side_dir"])
				speed = 0.85

		if speed > 0.01:
			var next := pos + move_dir * speed * delta
			var ny := WorldTerrain.height_at(next.x, next.y)
			if ny > 0.08 and ny < 1.35 and is_nan(WorldTerrain.water_surface_at(Vector3(next.x, ny, next.y))):
				pos = next
				c["pos"] = pos
			else:
				c["side_dir"] = -float(c["side_dir"])
				c["yaw"] = float(c["yaw"]) + PI * 0.5

		var gy := WorldTerrain.height_at(pos.x, pos.y)
		var scuttle := sin(_time * (22.0 if scared else 12.0) + float(c["phase"])) * (1.0 if speed > 0.01 else 0.0)
		root_n.position = Vector3(pos.x, gy + 0.04 + absf(scuttle) * 0.02, pos.y)
		root_n.rotation = Vector3(0.0, float(c["yaw"]), scuttle * 0.12)
		legs_a.rotation.z = scuttle * 0.25
		legs_b.rotation.z = -scuttle * 0.25


## Carapaça oval coral-alaranjada + olhinhos em pedúnculo. Frente em -Z.
func _crab_body_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shell := Color("#d94c2c")
	var dark := Color("#a8341e")
	var eye := Color("#1c1e22")
	var sides := 10
	var top := Vector3(0, 0.16, 0)
	var bot := Vector3(0, 0.04, 0)
	var ring: Array[Vector3] = []
	for i in sides:
		var a := TAU * float(i) / float(sides)
		ring.append(Vector3(cos(a) * 0.24, 0.10, sin(a) * 0.17))
	for i in sides:
		var a := ring[i]
		var b := ring[(i + 1) % sides]
		st.set_color(shell); st.add_vertex(top)
		st.set_color(shell); st.add_vertex(b)
		st.set_color(shell); st.add_vertex(a)
		st.set_color(dark); st.add_vertex(bot)
		st.set_color(dark); st.add_vertex(a)
		st.set_color(dark); st.add_vertex(b)
	# Dois olhinhos pretos na frente (-Z).
	for sx: float in [-0.07, 0.07]:
		_add_box_to_st(st, Vector3(sx, 0.18, -0.14), Vector3(0.04, 0.06, 0.04), eye)
	st.generate_normals()
	return st.commit()


func _crab_claws_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var claw_col := Color("#e86234")
	var tip_col := Color("#f2d6a8")
	for sx: float in [-1.0, 1.0]:
		_add_box_to_st(st, Vector3(sx * 0.22, 0.12, -0.16), Vector3(0.12, 0.07, 0.14), claw_col)
		_add_box_to_st(st, Vector3(sx * 0.18, 0.15, -0.27), Vector3(0.11, 0.09, 0.12), tip_col)
	st.generate_normals()
	return st.commit()


func _crab_legs_mesh(offset: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leg_col := Color("#b83d22")
	for sx: float in [-1.0, 1.0]:
		for k in 3:
			if (k % 2 == 0) != (offset < 0.5):
				continue
			var z := -0.06 + float(k) * 0.08
			_add_box_to_st(st, Vector3(sx * 0.29, 0.07, z), Vector3(0.16, 0.035, 0.035), leg_col)
			_add_box_to_st(st, Vector3(sx * 0.36, 0.03, z), Vector3(0.04, 0.08, 0.035), leg_col)
	st.generate_normals()
	return st.commit()


func _add_box_to_st(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var v := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	for q: Array in [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]:
		for idx: int in [q[0], q[1], q[2], q[0], q[2], q[3]]:
			st.set_color(col)
			st.add_vertex(v[idx])


# ==============================================================================
# 3. PEIXES COSTEIROS (CARDUMES RASOS + SALTADORES)
# ==============================================================================

const REEF_SCHOOL := 13


func _build_reef_fish() -> void:
	const COLORS := [Color("#ff7e2e"), Color("#3fd0c9"), Color("#ffd447"), Color("#f2f6f8"), Color("#eb6a8c")]
	var hubs := [
		Vector3(-168.0, 0.0, 333.0),  # Enseada do Naufrágio (água livre da areia)
		Vector3(-104.0, 0.0, 325.0),  # Píer do Acampamento das Marés
		Vector3(-90.0, 0.0, 326.0),   # Poça de maré
		Vector3(18.0, 0.0, 344.0),    # Píer do Porto
		Vector3(36.0, 0.0, 348.0),    # Ponto de pesca do Porto
		Vector3(90.0, 0.0, 344.0),    # Mirante dos Rochedos (longe do rochedo)
		Vector3(74.0, 0.0, 424.0),    # Ilha dos Náufragos (sul livre das pedras)
	]
	var loaded_reef := _load_marine_mesh("fish_reef.glb")
	var reef_mesh := loaded_reef if loaded_reef != null else _tropical_fish_mesh()
	var reef_mat := WaterLife.fish_material(reef_mesh)
	for s in hubs.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = reef_mesh
		mm.instance_count = REEF_SCHOOL
		_reef_mms.append(mm)
		var inst := MultiMeshInstance3D.new()
		inst.name = "CoastalReefFish_%d" % s
		inst.multimesh = mm
		inst.material_override = reef_mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.custom_aabb = AABB(hubs[s] - Vector3(11, 4, 11), Vector3(22, 6, 22))
		add_child(inst)
		var mates: Array[Vector3] = []
		var col: Color = COLORS[s % COLORS.size()]
		for k in REEF_SCHOOL:
			mates.append(Vector3(_rng.randf_range(-1.3, 1.3), _rng.randf_range(-0.14, 0.08), float(k) * 0.26 - 1.6))
			mm.set_instance_color(k, col * _rng.randf_range(0.86, 1.12))
			mm.set_instance_custom_data(k, Color(_rng.randf(), WaterLife.REEF_HUES[s % WaterLife.REEF_HUES.size()], 0.0))
			mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(0, -100, 0)))
		_reef_schools.append({
			"root": inst,
			"home": hubs[s],
			"angle": _rng.randf() * TAU,
			"radius": _rng.randf_range(3.2, 5.5),
			"speed": _rng.randf_range(0.45, 0.72) * (1.0 if s % 2 == 0 else -1.0),
			"mates": mates,
			"phase": _rng.randf() * TAU,
		})


func _update_reef_fish(delta: float, hero_pos: Vector3) -> void:
	for s in _reef_schools.size():
		var sc: Dictionary = _reef_schools[s]
		var home: Vector3 = sc["home"]
		if not _awake(sc, home.x, home.z, 50.0):
			continue
		var mm := _reef_mms[s]
		var boost := 2.4 if Vector2(hero_pos.x - home.x, hero_pos.z - home.z).length() < 5.5 and hero_pos.y < 0.35 else 1.0
		var angle: float = float(sc["angle"]) + float(sc["speed"]) * boost * delta
		sc["angle"] = angle
		var r: float = sc["radius"]
		var cx := home.x + cos(angle) * r
		var cz := home.z + sin(angle) * r * 0.72
		var dir := Vector3(-sin(angle) * r, 0.0, cos(angle) * r * 0.72) * signf(float(sc["speed"]))
		var yaw := atan2(-dir.x, -dir.z)
		var basis := Basis(Vector3.UP, yaw)
		var mates: Array[Vector3] = sc["mates"]
		for k in REEF_SCHOOL:
			var spot := Vector3(cx, 0.0, cz) + basis * mates[k]
			var bed := WorldTerrain.height_at(spot.x, spot.z)
			if bed > -0.22:
				mm.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(spot.x, -20.0, spot.z)))
				continue
			spot.y = clampf(SEA_Y - 0.38 + mates[k].y, bed + 0.16, SEA_Y - 0.18)
			var wiggle := sin(_time * 9.0 + float(sc["phase"]) + float(k) * 0.9) * 0.22
			var fish_basis := Basis(Vector3.UP, yaw + wiggle).scaled(Vector3.ONE * 0.65)
			mm.set_instance_transform(k, Transform3D(fish_basis, spot))


func _build_jumping_fish() -> void:
	var loaded_jumper := _load_marine_mesh("fish_jumper.glb")
	var mesh := loaded_jumper if loaded_jumper != null else _tropical_fish_mesh(Color("#a8d4e6"), Color("#e8f2f7"))
	for i in 8:
		var mi := MeshInstance3D.new()
		mi.name = "JumpingFish_%d" % i
		mi.mesh = mesh
		if loaded_jumper == null:
			mi.material_override = _vc_double_mat
		else:
			mi.material_overlay = _ink_small
		mi.scale = Vector3.ONE * 0.85
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_jump_fish.append({
			"node": mi,
			"wait": _rng.randf_range(0.6, 5.5),
			"t": 0.0,
			"dur": 0.85,
			"from": Vector3.ZERO,
			"to": Vector3.ZERO,
			"peak": 1.1,
			"active": false,
		})


func _update_jumping_fish(delta: float, focus: Vector3) -> void:
	for jf: Dictionary in _jump_fish:
		var node: MeshInstance3D = jf["node"]
		if not bool(jf["active"]):
			jf["wait"] = float(jf["wait"]) - delta
			if float(jf["wait"]) <= 0.0:
				jf["wait"] = _rng.randf_range(1.6, 4.8)
				var a := _rng.randf() * TAU
				var base := Vector3(focus.x + cos(a) * _rng.randf_range(6.0, 26.0), 0.0, maxf(focus.z + sin(a) * _rng.randf_range(6.0, 26.0), 326.0))
				if _is_clear_sea(base.x, base.z, 1.1, 1.5):
					var jump_dir := Vector3(cos(_rng.randf() * TAU), 0.0, sin(_rng.randf() * TAU))
					var target := base + jump_dir * _rng.randf_range(2.2, 3.6)
					var mid := base.lerp(target, 0.5)
					if _is_clear_sea(mid.x, mid.z, 1.0, 1.5) and _is_clear_sea(target.x, target.z, 1.0, 1.5):
						jf["from"] = base
						jf["to"] = target
						jf["peak"] = _rng.randf_range(0.85, 1.4)
						jf["dur"] = _rng.randf_range(0.72, 0.95)
						jf["t"] = 0.0
						jf["active"] = true
						node.visible = true
						_spawn_splash(base, 1.15, 0.75)
			continue

		var t := float(jf["t"]) + delta / float(jf["dur"])
		jf["t"] = t
		if t >= 1.0:
			jf["active"] = false
			node.visible = false
			_spawn_splash(jf["to"] as Vector3, 1.25, 0.85)
			if _rng.randf() < 0.5:
				_sound("sea_plip", jf["to"] as Vector3, 18.0, -3.0)
			continue
		var from: Vector3 = jf["from"]
		var to: Vector3 = jf["to"]
		var peak: float = jf["peak"]
		var p := from.lerp(to, t)
		p.y = SEA_Y - 0.15 + 4.0 * peak * t * (1.0 - t)
		var next_t := minf(t + 0.04, 1.0)
		var p_next := from.lerp(to, next_t)
		p_next.y = SEA_Y - 0.15 + 4.0 * peak * next_t * (1.0 - next_t)
		node.position = p
		var vel := p_next - p
		if vel.length_squared() > 0.0001 and absf(vel.normalized().dot(Vector3.UP)) < 0.98:
			node.look_at(p + vel, Vector3.UP)


func _tropical_fish_mesh(back_col := Color.WHITE, belly_col := Color(0.88, 0.92, 0.96)) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nose := Vector3(0, 0, -0.45)
	var tail_base := Vector3(0, 0, 0.30)
	var ring := [Vector3(0.12, 0, -0.10), Vector3(0, 0.16, -0.06), Vector3(-0.12, 0, -0.10), Vector3(0, -0.14, -0.06)]
	for i in 4:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		var col := back_col if i < 2 else belly_col
		for v: Vector3 in [nose, a, b, tail_base, b, a]:
			st.set_color(col); st.add_vertex(v)
	# Cauda bifurcada e barbatana dorsal.
	for v: Vector3 in [
		Vector3(0, 0, 0.24), Vector3(0, 0.16, 0.52), Vector3(0, 0, 0.40),
		Vector3(0, 0, 0.24), Vector3(0, 0, 0.40), Vector3(0, -0.16, 0.52),
		Vector3(0, 0.12, -0.12), Vector3(0, 0.24, 0.04), Vector3(0, 0.08, 0.12),
	]:
		st.set_color(back_col.darkened(0.12)); st.add_vertex(v)
	st.generate_normals()
	return st.commit()


# ==============================================================================
# RESPINGOS COMPARTILHADOS E CARDUMES DE MAR ABERTO
# ==============================================================================

func _build_spray() -> void:
	for i in 5:
		var spray := _water_burst(false)
		spray.name = "SeaSpray_%d" % i
		spray.amount = 70
		spray.lifetime = 1.1
		spray.emission_ring_radius = 0.6
		spray.emission_ring_inner_radius = 0.15
		spray.initial_velocity_min = 1.6
		spray.initial_velocity_max = 5.0
		spray.scale_amount_min = 0.5
		spray.scale_amount_max = 1.1
		_spray.append(spray)


func _sound(key: String, at: Vector3, reach: float, db := 0.0, pitch := 1.0) -> void:
	var sm := get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("play_3d", key, at, reach, db, 0.06, pitch)


## Respingo de bicho médio: gotas de um conjunto reaproveitado + anel no mar.
func _small_splash(at: Vector3, power: float) -> void:
	_hit_water(at, power)
	var spray := _spray[_next_spray]
	_next_spray = (_next_spray + 1) % _spray.size()
	spray.global_position = Vector3(at.x, SEA_Y, at.z)
	spray.restart()
	_sound("sea_splash", at, 55.0, linear_to_db(clampf(power / 0.28, 0.4, 1.2)))


func _build_balls() -> void:
	const FISH := 70
	var mesh := _load_marine_mesh("fish_jumper.glb")
	if mesh == null:
		return
	var skin := mesh.surface_get_material(0) as BaseMaterial3D
	var mat := ShaderMaterial.new()
	mat.shader = FISH_BALL
	if skin != null:
		mat.set_shader_parameter("skin", skin.albedo_texture)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = FISH
	for i in FISH:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	for c: Vector2 in [Vector2(-136, 382), Vector2(-62, 384), Vector2(8, 398), Vector2(38, 372), Vector2(98, 446), Vector2(128, 398)]:
		var node := MultiMeshInstance3D.new()
		node.name = "FishBall_%d" % _balls.size()
		node.multimesh = mm
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-7, -3, -7), Vector3(14, 6, 14))
		add_child(node)
		_balls.append({"root": node, "center": c, "phase": _rng.randf() * TAU, "fear": 0.0, "threat": Vector3.ZERO, "pos": Vector3(c.x, SEA_Y - 2.0, c.y)})


func _update_balls(delta: float) -> void:
	for b: Dictionary in _balls:
		var c: Vector2 = b["center"]
		var t := _time * 0.09 + float(b["phase"])
		var pos := Vector3(c.x + sin(t) * 9.0, 0.0, c.y + sin(t * 1.7) * 5.0)
		if not _awake(b, pos.x, pos.z, SEE_MID):
			continue
		pos.y = maxf(SEA_Y - 1.75 + sin(t * 3.1) * 0.25, WorldTerrain.height_at(pos.x, pos.z) + 1.4)
		b["pos"] = pos
		b["fear"] = maxf(float(b["fear"]) - delta * 0.45, 0.0)
		var node: MultiMeshInstance3D = b["root"]
		node.position = pos
		var threat: Vector3 = b["threat"] - pos
		node.set_instance_shader_parameter("threat", Vector4(threat.x, threat.y, threat.z, b["fear"]))


# ==============================================================================
# 4. GOLFINHOS (BANDOS COM FILHOTE; SALTAM EM SEQUÊNCIA E RODEIAM QUEM NADA)
# ==============================================================================

func _build_dolphins() -> void:
	var packed := load(DRUID_DOLPHIN + ".glb") as PackedScene
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(MARINE_DIR + "dolphin_natural.png")     # cor natural; a do Druida é a verde
	mat.roughness = 0.45
	for data: Dictionary in [
		{"center": Vector2(22, 384), "rx": 18.0, "rz": 11.0, "speed": 0.20, "size": 4},     # entre o Porto e a Ilha (livre das pedras)
		{"center": Vector2(-128, 366), "rx": 26.0, "rz": 12.0, "speed": 0.18, "size": 4},   # praia oeste
		{"center": Vector2(138, 386), "rx": 18.0, "rz": 11.0, "speed": -0.20, "size": 3},   # leste da Ilha / Mirante
		{"center": Vector2(-40, 404), "rx": 30.0, "rz": 15.0, "speed": -0.16, "size": 5},   # mar aberto
	]:
		var pod := data.duplicate()
		pod["home"] = data["center"]
		pod["angle"] = _rng.randf() * TAU
		pod["phase"] = _rng.randf() * 17.0
		_pods.append(pod)
		for m in int(data["size"]):
			var calf := m == int(data["size"]) - 1
			var root_n := Node3D.new()
			root_n.name = "Dolphin_%d_%d" % [_pods.size() - 1, m]
			root_n.scale = Vector3.ONE * (0.6 if calf else _rng.randf_range(0.92, 1.08))
			add_child(root_n)
			var model := packed.instantiate() as Node3D
			model.rotation.y = PI                    # o GLB olha para +Z; no jogo a frente é -Z
			model.position.y = -0.6                  # origem no meio do corpo
			root_n.add_child(model)
			for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = mat
				mi.material_overlay = _ink_small
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var anim := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
			anim.get_animation("swim").loop_mode = Animation.LOOP_LINEAR
			anim.play("swim")
			anim.seek(_rng.randf() * 0.7)
			_dolphins.append({
				"root": root_n, "anim": anim, "pod": pod, "calf": calf,
				# o filhote cola no primeiro adulto; os outros formam em cunha
				"lateral": 1.5 if calf else (float(m) - 1.0) * 2.5,
				"lag": 0.05 if calf else absf(float(m) - 1.0) * 0.07,
				"beat": 0.16 if calf else float(m) * 0.30,
				"was_above": false, "aim": Quaternion.IDENTITY,
			})


func _update_dolphins(delta: float, bather: Vector3) -> void:
	for pod: Dictionary in _pods:
		pod["angle"] = float(pod["angle"]) + float(pod["speed"]) * delta
		# Curiosos: quem nada por perto vira o centro da roda, somente se o círculo inteiro ficar em mar livre.
		var home: Vector2 = pod["home"]
		var center: Vector2 = pod["center"]
		var swimmer := Vector2(bather.x, bather.z)
		var goal_center := swimmer + Vector2(0, 5)
		var curious := swimmer.distance_to(home) < 42.0 and _is_clear_sea(goal_center.x, goal_center.y, 2.2, 13.0)
		pod["center"] = center.move_toward(goal_center if curious else home, 2.6 * delta)
		pod["close"] = move_toward(float(pod.get("close", 0.0)), 1.0 if curious else 0.0, delta * 0.15)
		# Conversa do bando: de vez em quando ao passar, sem parar quando rodeia alguém.
		pod["talk"] = float(pod.get("talk", 3.0)) - delta
		if float(pod["talk"]) <= 0.0:
			pod["talk"] = _rng.randf_range(3.0, 6.5) if curious else _rng.randf_range(7.0, 15.0)
			var spot: Vector2 = pod["center"]
			if spot.distance_to(Vector2(_focus.x, _focus.z)) < 60.0:
				var a := float(pod["angle"])
				_sound("dolphin_chat" if curious and _rng.randf() < 0.6 else "dolphin_call",
					Vector3(spot.x + cos(a) * lerpf(pod["rx"], 11.0, pod["close"]), SEA_Y, spot.y + sin(a) * lerpf(pod["rz"], 8.0, pod["close"])), 55.0)
	for d: Dictionary in _dolphins:
		var pod: Dictionary = d["pod"]
		var c: Vector2 = pod["center"]
		var root_n: Node3D = d["root"]
		if not _awake(d, c.x, c.y, SEE_MID + 18.0):
			continue
		var turn := signf(float(pod["speed"]))
		var angle := float(pod["angle"]) - float(d["lag"]) * turn
		var pos := _dolphin_pos(d, angle, _time)
		var next := _dolphin_pos(d, angle + float(pod["speed"]) * 0.06, _time + 0.06)
		root_n.position = pos
		_aim(d, next - pos, 9.0, delta)
		var above := pos.y > SEA_Y + 0.15
		if above != bool(d["was_above"]):
			d["was_above"] = above
			_small_splash(pos, (0.18 if above else 0.28) * (0.7 if d["calf"] else 1.0))
			(d["anim"] as AnimationPlayer).speed_scale = 0.55 if above else 1.0
			if above and _rng.randf() < 0.4:
				_sound("dolphin_call", pos, 55.0, 0.0, 1.25 if d["calf"] else 1.0)


## Aponta o bicho para onde ele anda, virando aos poucos.
func _aim(b: Dictionary, vel: Vector3, rate: float, delta: float, roll := 0.0) -> void:
	var root_n: Node3D = b["root"]
	if vel.length_squared() > 0.000001 and absf(vel.normalized().y) < 0.98:
		var goal := Basis.looking_at(vel, Vector3.UP).get_rotation_quaternion()
		var aim: Quaternion = b["aim"]
		b["aim"] = goal if aim == Quaternion.IDENTITY else aim.slerp(goal, 1.0 - exp(-rate * delta))
	root_n.basis = (Basis(b["aim"] as Quaternion) * Basis(Vector3.FORWARD, roll)).scaled_local(root_n.scale)


func _dolphin_pos(d: Dictionary, angle: float, t_sec: float) -> Vector3:
	var pod: Dictionary = d["pod"]
	var c: Vector2 = pod["center"]
	var lat: float = d["lateral"]
	var close: float = pod.get("close", 0.0)
	var p2 := _push_out_of_obstacles(Vector2(
		c.x + cos(angle) * (lerpf(pod["rx"], 11.0, close) + lat),
		c.y + sin(angle) * (lerpf(pod["rz"], 8.0, close) + lat * 0.7)
	), 2.5)
	# A cada 17 s o bando salta em fila, duas vezes; no resto nada logo abaixo da superfície.
	var beat := fposmod(t_sec + float(pod["phase"]) - float(d["beat"]), 17.0)
	var bed := WorldTerrain.height_at(p2.x, p2.y)
	var y := clampf(SEA_Y - 0.85 + sin(beat * 1.1) * 0.25, minf(bed + 0.85, SEA_Y - 0.55), SEA_Y - 0.50)
	if _is_clear_sea(p2.x, p2.y, 1.8, 2.0):
		for start: float in [0.0, 3.9]:
			if beat >= start and beat < start + 1.5:
				y += sin((beat - start) / 1.5 * PI) * (2.1 if d["calf"] else 3.3)
	return Vector3(p2.x, y, p2.y)


# ==============================================================================
# 5. TUBARÕES (RONDAM, CAÇAM OS CARDUMES E CERCAM DE LONGE QUEM NADA)
# ==============================================================================

func _build_sharks() -> void:
	for r: Array in [      # centro, raios, sentido, tamanho
		[Vector2(-148, 372), Vector2(24, 13), 1.0, 1.05], [Vector2(-140, 380), Vector2(18, 12), -1.0, 0.82],
		[Vector2(-68, 380), Vector2(26, 13), -1.0, 0.95], [Vector2(-62, 390), Vector2(16, 12), 1.0, 1.18],
		[Vector2(14, 394), Vector2(24, 13), 1.0, 1.12], [Vector2(6, 402), Vector2(17, 11), -1.0, 0.78],
		[Vector2(24, 386), Vector2(14, 10), 1.0, 0.90],
		[Vector2(92, 440), Vector2(26, 13), -1.0, 1.25], [Vector2(104, 446), Vector2(18, 11), 1.0, 0.86],
		[Vector2(138, 406), Vector2(16, 11), 1.0, 0.96],
	]:
		var built := _spawn_marine_rig("shark.glb", "Shark_%d" % _sharks.size(), float(r[3]), "swim")
		var angle := _rng.randf() * TAU
		var c: Vector2 = r[0]
		var radii: Vector2 = r[1]
		_sharks.append({
			"root": built["root"], "anim": built["anim"], "center": c, "radii": radii, "way": r[2],
			"angle": angle, "phase": _rng.randf() * TAU,
			"pos": Vector3(c.x + cos(angle) * radii.x, SEA_Y - 1.6, c.y + sin(angle) * radii.y),
			"yaw": _rng.randf() * TAU, "speed": 2.4, "bank": 0.0, "pitch": 0.0,
			"hunger": _rng.randf_range(4.0, 26.0), "prey": -1,
		})


func _update_sharks(delta: float, bather: Vector3) -> void:
	for sh: Dictionary in _sharks:
		var pos: Vector3 = sh["pos"]
		if not _awake(sh, pos.x, pos.z, SEE_MID):
			continue
		var c: Vector2 = sh["center"]
		var radii: Vector2 = sh["radii"]
		var way: float = sh["way"]
		var angle: float = sh["angle"]
		var target := Vector3(c.x + cos(angle) * radii.x, 0.0, c.y + sin(angle) * radii.y)
		var pace := 2.4
		var agile := 0.75
		var prowl := 0.5 + 0.5 * sin(_time * 0.45 + float(sh["phase"]))
		target.y = lerpf(SEA_Y - 2.3, SEA_Y - 0.62, prowl * prowl)
		if Vector2(target.x - pos.x, target.z - pos.z).length() < 7.0:
			sh["angle"] = angle + 0.45 * way
		sh["hunger"] = float(sh["hunger"]) - delta
		var prey: int = sh["prey"]
		if Vector2(bather.x - pos.x, bather.z - pos.z).length() < 26.0 and _is_clear_sea(bather.x, bather.z, 1.8, 3.0):
			# Cerca quem está nadando, rodando a uns 7 m sem nunca raspar na ilha ou na praia.
			var orbit := atan2(pos.z - bather.z, pos.x - bather.x) + 0.55 * way
			var orbit_p := _push_out_of_obstacles(Vector2(bather.x + cos(orbit) * 7.0, bather.z + sin(orbit) * 7.0), 3.0)
			target = Vector3(orbit_p.x, SEA_Y - 0.62, orbit_p.y)
			pace = 3.3
			agile = 1.3
			sh["prey"] = -1
		elif prey >= 0:
			var ball: Dictionary = _balls[prey]
			var heart: Vector3 = ball["pos"]
			var gap := pos.distance_to(heart)
			target = heart
			pace = 6.2 if gap < 16.0 else 3.6
			agile = 1.7
			if gap < 7.0:
				ball["threat"] = pos
				ball["fear"] = minf(float(ball["fear"]) + delta * 3.0, 1.0)
			if gap < 1.8 or float(sh["hunger"]) < -14.0:
				sh["prey"] = -1
				sh["hunger"] = _rng.randf_range(16.0, 34.0)
		elif float(sh["hunger"]) < 0.0:
			sh["hunger"] = 6.0
			for i in _balls.size():
				if bool(_balls[i].get("awake", false)) and pos.distance_to(_balls[i]["pos"]) < 38.0:
					sh["prey"] = i
					sh["hunger"] = 0.0
					break

		var yaw: float = sh["yaw"]
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var want := atan2(-(target.x - pos.x), -(target.z - pos.z))
		if not _is_clear_sea(pos.x + fwd.x * 7.0, pos.z + fwd.z * 7.0, 2.0, 2.5):
			# Obstáculo, ilha ou raso à frente: procura ângulo livre para contornar suavemente.
			var escaped := false
			for off: float in [way * 0.65, -way * 0.65, way * 1.35, -way * 1.35, PI]:
				var test_yaw := yaw + off
				var td := Vector3(-sin(test_yaw), 0.0, -cos(test_yaw))
				if _is_clear_sea(pos.x + td.x * 7.0, pos.z + td.z * 7.0, 2.0, 2.0):
					want = test_yaw
					escaped = true
					break
			if not escaped:
				want = atan2(-(c.x - pos.x), -(c.y - pos.z))
			agile = 2.4
		var turn := clampf(angle_difference(yaw, want) * 1.6, -agile, agile)
		yaw += turn * delta
		var speed := lerpf(sh["speed"], pace, 1.0 - exp(-1.8 * delta))
		fwd = Vector3(-sin(yaw), 0.0, -cos(yaw))
		var step := pos + fwd * speed * delta
		if _is_clear_sea(step.x, step.z, 1.6, 1.8):
			pos.x = step.x
			pos.z = step.z
		else:
			# Se ainda estiver colado em borda, recua devagar para o ponto limpo mais próximo.
			var safe := _push_out_of_obstacles(Vector2(pos.x, pos.z), 2.2)
			var back := Vector2(safe.x - pos.x, safe.y - pos.z)
			if back.length_squared() > 0.001:
				var push := back.normalized() * minf(back.length(), speed * delta)
				pos.x += push.x
				pos.z += push.y
		var floor_y := minf(WorldTerrain.height_at(pos.x, pos.z) + 1.05, SEA_Y - 0.55)
		var rise := clampf((maxf(target.y, floor_y) - pos.y) * 0.9, -1.6, 1.6)
		pos.y = minf(pos.y + rise * delta, SEA_Y - 0.50)
		sh["pos"] = pos
		sh["yaw"] = yaw
		sh["speed"] = speed
		sh["bank"] = lerpf(sh["bank"], turn * 0.32, 1.0 - exp(-4.0 * delta))
		sh["pitch"] = lerpf(sh["pitch"], atan2(rise, speed), 1.0 - exp(-4.0 * delta))
		var root_n: Node3D = sh["root"]
		root_n.position = pos
		root_n.rotation = Vector3(sh["pitch"], yaw, sh["bank"])
		var anim: AnimationPlayer = sh["anim"]
		var clip := "surge" if speed > 3.9 else "swim"
		if anim.assigned_animation != clip:
			anim.play(clip, 0.25)
		anim.speed_scale = clampf(speed / (4.6 if clip == "surge" else 2.5), 0.8, 1.6)


# ==============================================================================
# 6. BALEIAS JUBARTE (SUBMERSAS; SOBEM PARA RESPIRAR E, DE VEZ EM QUANDO, SALTAM)
# ==============================================================================

# Ciclo em segundos: nado no fundo, subida, respiro na superfície e volta.
const WHALE_PERIOD := 60.0
const WHALE_RISE := 38.0
const WHALE_BREATH := 46.0
const WHALE_DIVE := 52.0
const WHALE_JUMP_EVERY := 3
const WHALE_JUMP_TIME := 4.2
const WHALE_DEEP_Y := SEA_Y - 4.9       # cauda abaixo da superfície e nadadeiras longe do fundo (-9.1)
const WHALE_BREATH_Y := SEA_Y - 1.1     # só o dorso e o alto da cabeça aparecem


func _build_whales() -> void:
	var routes := [
		{"center": Vector2(-18.0, 444.0), "rx": 64.0, "rz": 22.0, "speed": 0.055, "scale": 1.15, "offset": 0.0},
		{"center": Vector2(-18.0, 444.0), "rx": 58.5, "rz": 18.0, "speed": 0.055, "scale": 0.52, "offset": -1.2, "lag": 0.06},   # filhote ao lado da mãe
		{"center": Vector2(108.0, 462.0), "rx": 56.0, "rz": 20.0, "speed": -0.050, "scale": 1.05, "offset": 30.0},
		{"center": Vector2(-150.0, 452.0), "rx": 50.0, "rz": 20.0, "speed": 0.052, "scale": 1.12, "offset": 15.0, "angle": 1.2},
		{"center": Vector2(-150.0, 452.0), "rx": 40.0, "rz": 11.0, "speed": 0.052, "scale": 0.94, "offset": 22.0, "angle": 1.2, "lag": 0.16},
	]
	for i in routes.size():
		var r: Dictionary = routes[i]
		var built := _spawn_marine_rig("whale.glb", "HumpbackWhale_%d" % i, float(r["scale"]), "swim")
		_whales.append({
			"root": built["root"],
			"anim": built["anim"],
			"center": r["center"],
			"rx": r["rx"],
			"rz": r["rz"],
			"speed": r["speed"],
			"angle": float(r.get("angle", 2.8 if float(r["speed"]) < 0.0 else 0.0)) - float(r.get("lag", 0.0)),
			"size": r["scale"],
			"offset": r["offset"],
			"was_above": false,
			"blow": 0,
			"blow_left": 0.0,
			"aim": Quaternion.IDENTITY,
			"bursts": [_water_burst(false), _water_burst(true)],
			"jets": [_whale_jet(false), _whale_jet(false), _whale_jet(true)],
			"last_phase": "",
		})


## Esguicho: dois jatos de gotas em V e, com mist, a névoa macia no meio deles.
func _whale_jet(mist: bool) -> CPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.9
	var shape: PrimitiveMesh
	if mist:
		var soft := Gradient.new()
		soft.set_color(0, Color.WHITE)
		soft.set_color(1, Color(1, 1, 1, 0))
		var puff := GradientTexture2D.new()
		puff.gradient = soft
		puff.fill = GradientTexture2D.FILL_RADIAL
		puff.fill_from = Vector2(0.5, 0.5)
		puff.fill_to = Vector2(1.0, 0.5)
		mat.albedo_texture = puff
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.billboard_keep_scale = true     # sem isto a partícula ainda não nascida aparece como bola escura
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var quad := QuadMesh.new()
		quad.size = Vector2(1.3, 1.3)
		shape = quad
	else:
		var drop := SphereMesh.new()
		drop.radius = 0.035
		drop.height = 0.26
		drop.radial_segments = 5
		drop.rings = 2
		shape = drop
	shape.material = mat
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.45))
	grow.add_point(Vector2(0.45, 1.0))
	grow.add_point(Vector2(1.0, 0.55))
	var fade := Gradient.new()
	var strength := 0.34 if mist else 0.9
	fade.set_color(0, Color(1, 1, 1, strength))
	fade.set_color(1, Color(0.86, 0.96, 1.0, 0.0))
	fade.add_point(0.6, Color(0.95, 0.99, 1.0, strength * 0.7))
	var jet := CPUParticles3D.new()
	jet.name = "WhaleJet"
	jet.mesh = shape
	jet.amount = 46 if mist else 240
	jet.particle_flag_align_y = not mist
	jet.lifetime = 1.5
	jet.emitting = false
	jet.local_coords = false
	jet.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	jet.emission_sphere_radius = 0.12
	jet.spread = 11.0 if mist else 6.0
	jet.initial_velocity_min = 2.5 if mist else 5.0
	jet.initial_velocity_max = 6.5 if mist else 9.4
	jet.gravity = Vector3(0, -4.0 if mist else -9.5, 0)
	jet.scale_amount_min = 0.6
	jet.scale_amount_max = 1.7
	jet.scale_amount_curve = grow
	jet.color_ramp = fade
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(jet)
	return jet


## Coroa de água do salto: explode uma vez, em anel, para cima e para fora.
func _water_burst(mist: bool) -> CPUParticles3D:
	var burst := _whale_jet(mist)
	burst.name = "WhaleBurst"
	burst.one_shot = true
	burst.explosiveness = 0.86
	burst.amount = 60 if mist else 420
	burst.lifetime = 1.9
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	burst.emission_ring_axis = Vector3.UP
	burst.emission_ring_height = 0.2
	burst.emission_ring_radius = 2.4
	burst.emission_ring_inner_radius = 0.9
	burst.direction = Vector3.UP
	burst.spread = 30.0
	burst.initial_velocity_min = 2.0 if mist else 4.0
	burst.initial_velocity_max = 7.0 if mist else 12.5
	burst.radial_accel_min = 2.0
	burst.radial_accel_max = 5.0
	burst.scale_amount_min = 0.9
	burst.scale_amount_max = 1.8
	return burst


func _hit_water(at: Vector3, power: float) -> void:
	_hits[_next_hit] = Vector4(at.x, at.z, 0.0, power)
	_next_hit = (_next_hit + 1) % _hits.size()


func _whale_splash(w: Dictionary, at: Vector3, power: float) -> void:
	_hit_water(at, power)
	_sound("sea_crash", at, 95.0, linear_to_db(clampf(power, 0.4, 1.5)))
	for burst: CPUParticles3D in w["bursts"]:
		burst.global_position = Vector3(at.x, SEA_Y, at.z)
		burst.scale_amount_max = 1.8 * power
		burst.restart()


## Conta para o mar onde estão as baleias e as quedas recentes (esteira e anéis no shader).
func _push_sea(delta: float) -> void:
	if not _sea_searched:
		_sea_searched = true
		for node: Node in get_parent().find_children("*", "MeshInstance3D", true, false):
			var mat := (node as MeshInstance3D).material_override as ShaderMaterial
			if mat == null and (node as MeshInstance3D).mesh is PrimitiveMesh:
				mat = ((node as MeshInstance3D).mesh as PrimitiveMesh).material as ShaderMaterial
			if mat != null and mat.shader == WATER_SHADER and bool(mat.get_shader_parameter("ocean")):
				_sea_mats.append(mat)
	# Esteira só para os mais próximos do que a câmera olha; baleias têm preferência.
	var near: Array[Array] = []
	for w: Dictionary in _whales:
		if bool(w.get("awake", false)):
			near.append([-1000.0, w["root"], w["size"]])
	for sh: Dictionary in _sharks:
		if bool(sh.get("awake", false)) and (sh["pos"] as Vector3).y > SEA_Y - 1.7:
			near.append([_focus.distance_squared_to(sh["pos"]), sh["root"], 0.36])
	for d: Dictionary in _dolphins:
		if bool(d.get("awake", false)) and is_zero_approx(float(d["lateral"])):
			near.append([_focus.distance_squared_to((d["root"] as Node3D).position), d["root"], 0.26])
	if near.size() > MAX_WAKES:
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		near.resize(MAX_WAKES)
	var bodies: Array[Vector4] = []
	var sizes := PackedFloat32Array()
	for row: Array in near:
		var node: Node3D = row[1]
		var fwd := -node.global_basis.z
		bodies.append(Vector4(node.position.x, node.position.z, node.position.y, atan2(fwd.z, fwd.x)))
		sizes.append(row[2])
	var count := bodies.size()
	bodies.resize(MAX_WAKES)
	sizes.resize(MAX_WAKES)
	for i in _hits.size():
		if _hits[i].w > 0.0:
			_hits[i].z += delta
			if _hits[i].z > 8.0:
				_hits[i] = Vector4.ZERO
	for mat in _sea_mats:
		mat.set_shader_parameter("big_count", count)
		mat.set_shader_parameter("big_sizes", sizes)
		mat.set_shader_parameter("big_swimmers", bodies)
		mat.set_shader_parameter("big_hits", _hits)


## A cada WHALE_JUMP_EVERY subidas, uma é salto em vez de respiro.
func _whale_jumps(w: Dictionary) -> bool:
	return posmod(floori((_time + float(w["offset"])) / WHALE_PERIOD), WHALE_JUMP_EVERY) == WHALE_JUMP_EVERY - 1


func _update_whales(delta: float) -> void:
	for w: Dictionary in _whales:
		var root_n: Node3D = w["root"]
		var anim: AnimationPlayer = w["anim"]
		var angle: float = float(w["angle"]) + float(w["speed"]) * delta
		w["angle"] = angle
		var center: Vector2 = w["center"]
		if not _awake(w, center.x + cos(angle) * float(w["rx"]), center.y + sin(angle) * float(w["rz"]), SEE_BIG):
			continue
		var cycle := fposmod(_time + float(w["offset"]), WHALE_PERIOD)
		var jumps := _whale_jumps(w)
		var pos := _whale_pos(w, angle, cycle, jumps)
		var next := _whale_pos(w, angle + float(w["speed"]) * 0.14, minf(cycle + 0.14, WHALE_PERIOD), jumps)
		root_n.position = pos
		var vel := next - pos
		if vel.length_squared() > 0.0001 and absf(vel.normalized().dot(Vector3.UP)) < 0.98:
			# Vira aos poucos: um bicho deste tamanho não muda de rumo num quadro.
			var goal := Basis.looking_at(vel, Vector3.UP).get_rotation_quaternion()
			var aim: Quaternion = w["aim"]
			w["aim"] = goal if aim == Quaternion.IDENTITY else aim.slerp(goal, 1.0 - exp(-4.5 * delta))
		var facing := Basis(w["aim"] as Quaternion)
		var air := clampf((cycle - WHALE_BREATH) / WHALE_JUMP_TIME, 0.0, 1.0) if jumps else 0.0
		if air > 0.0 and air < 1.0:
			facing = facing * Basis(Vector3.FORWARD, sin(air * PI) * 0.85 * signf(float(w["speed"])))
		root_n.basis = facing.scaled_local(root_n.scale)

		# Nada o tempo todo; ao voltar para o fundo arqueia o dorso e ergue a cauda.
		var phase := "swim"
		if air > 0.0 and air < 0.75:
			phase = "breach"
		elif not jumps and cycle >= WHALE_DIVE and cycle < WHALE_DIVE + 3.4:
			phase = "dive"
		if anim != null and phase != str(w["last_phase"]):
			w["last_phase"] = phase
			if anim.has_animation(phase):
				anim.play(phase, 0.45)

		# Dois jatos enquanto está respirando na superfície.
		var blow := 0
		if not jumps and cycle >= WHALE_BREATH + 0.6 and cycle < WHALE_DIVE:
			blow = 1 if cycle < WHALE_BREATH + 3.4 else 2
		if blow != int(w["blow"]):
			w["blow"] = blow
			if blow > 0:
				w["blow_left"] = 1.0
				_sound("whale_blow", pos, 80.0)
		w["blow_left"] = maxf(float(w["blow_left"]) - delta, 0.0)
		var jets: Array = w["jets"]
		for i in jets.size():
			var jet: CPUParticles3D = jets[i]
			var side: float = [-1.0, 1.0, 0.0][i]
			# O respiradouro fica no alto da cabeça; o jato anda junto com ela.
			jet.global_position = root_n.global_transform * Vector3(0.14 * side, 1.15, -3.0)
			jet.direction = (Vector3.UP + root_n.global_basis.x.normalized() * 0.16 * side).normalized()
			jet.emitting = float(w["blow_left"]) > 0.0

		# Splash: grande quando o salto rompe a água, maior na queda; anel leve no respiro.
		var above := pos.y > (SEA_Y - 0.6 if jumps else WHALE_BREATH_Y - 0.7)
		if above != bool(w["was_above"]):
			w["was_above"] = above
			if jumps:
				_whale_splash(w, pos, (1.0 if above else 1.5) * float(w["size"]))
			else:
				_hit_water(pos, 0.6 * float(w["size"]))


func _whale_pos(w: Dictionary, angle: float, cycle: float, jumps: bool) -> Vector3:
	var c: Vector2 = w["center"]
	var x := c.x + cos(angle) * float(w["rx"])
	var z := c.y + sin(angle) * float(w["rz"])
	var small := clampf(1.0 - float(w["size"]), 0.0, 1.0)      # filhote nada mais raso e salta menos
	var y := WHALE_DEEP_Y + small * 2.4 + sin(cycle * TAU / WHALE_PERIOD * 3.0) * 0.2
	if jumps:
		var u := clampf((cycle - WHALE_BREATH) / WHALE_JUMP_TIME, 0.0, 1.0)
		y += pow(sin(u * PI), 1.5) * (9.4 - small * 6.0)
	else:
		var up := smoothstep(WHALE_RISE, WHALE_BREATH, cycle) * (1.0 - smoothstep(WHALE_DIVE, WHALE_PERIOD, cycle))
		y = lerpf(y, WHALE_BREATH_Y + small, up)
	return Vector3(x, y, z)


# ==============================================================================
# 7. PEIXES-ESPADA (NADO TUNIFORME VELOZ + SALTOS EXPLOSIVOS EM MAR LIVRE)
# ==============================================================================

func _build_swordfish() -> void:
	# Todas as rotas ficam em águas profundas abertas, longe da Ilha dos Náufragos,
	# das ilhotas de pedra, dos píeres do porto e do Mirante dos Rochedos.
	var routes := [
		{"center": Vector2(-116.0, 370.0), "rx": 24.0, "rz": 12.0, "speed": 0.34, "scale": 1.0},
		{"center": Vector2(-14.0, 378.0), "rx": 24.0, "rz": 11.5, "speed": -0.32, "scale": 1.08},
		{"center": Vector2(18.0, 412.0), "rx": 18.0, "rz": 11.0, "speed": 0.36, "scale": 0.96},
		{"center": Vector2(138.0, 366.0), "rx": 18.0, "rz": 10.0, "speed": -0.35, "scale": 1.04},
	]
	for i in routes.size() * 2:
		var r: Dictionary = routes[i >> 1]
		var mate := float(i % 2)      # cada rota leva uma dupla: o segundo vem atrás e salta logo depois
		var built := _spawn_marine_rig("swordfish.glb", "Swordfish_%d" % i, float(r["scale"]) * (1.0 - mate * 0.14), "swim")
		var c: Vector2 = r["center"]
		var rx := float(r["rx"]) + mate * 2.2
		var rz := float(r["rz"]) + mate * 1.8
		var angle := float(i >> 1) * 1.57 - mate * 0.12 * signf(float(r["speed"]))
		var start2 := _push_out_of_obstacles(Vector2(c.x + cos(angle) * rx, c.y + sin(angle) * rz), 3.5)
		var tang := Vector2(-sin(angle) * rx, cos(angle) * rz) * signf(float(r["speed"]))
		_swordfish.append({
			"root": built["root"],
			"anim": built["anim"],
			"center": c,
			"rx": rx,
			"rz": rz,
			"speed": float(r["speed"]),
			"angle": angle,
			"phase": float(i >> 1) * 2.1 - mate * 0.45,
			"pos": Vector3(start2.x, SEA_Y - 0.95, start2.y),
			"yaw": atan2(-tang.x, -tang.y),
			"cruise_speed": 6.4 - mate * 0.35,
			"aim": Quaternion.IDENTITY,
			"was_above": false,
			"leaping": false,
			"leap_t": 0.0,
			"leap_dur": 1.32,
			"leap_from": Vector3.ZERO,
			"leap_to": Vector3.ZERO,
			"leap_peak": 3.45,
			"leap_wait": 2.4 + float(i >> 1) * 1.4 + mate * 0.42,
		})


func _update_swordfish(delta: float) -> void:
	for sf: Dictionary in _swordfish:
		var root_n: Node3D = sf["root"]
		var anim: AnimationPlayer = sf["anim"]
		var c: Vector2 = sf["center"]
		var rx: float = sf["rx"]
		var rz: float = sf["rz"]
		var ang_spd: float = sf["speed"]
		var way := signf(ang_spd)
		var pos: Vector3 = sf["pos"]

		# Avança o alvo na elipse mesmo dormindo, para voltar no ritmo certo.
		var angle: float = float(sf["angle"]) + ang_spd * delta
		sf["angle"] = angle
		if not _awake(sf, pos.x, pos.z, SEE_MID):
			if not bool(sf["leaping"]):
				var wake_p := _push_out_of_obstacles(Vector2(c.x + cos(angle) * rx, c.y + sin(angle) * rz), 3.5)
				sf["pos"] = Vector3(wake_p.x, SEA_Y - 0.95, wake_p.y)
			continue

		var leaping: bool = sf["leaping"]
		if leaping:
			var dur: float = sf["leap_dur"]
			var t := float(sf["leap_t"]) + delta / dur
			sf["leap_t"] = t
			var from: Vector3 = sf["leap_from"]
			var to: Vector3 = sf["leap_to"]
			var peak: float = sf["leap_peak"]
			if t >= 1.0:
				sf["leaping"] = false
				sf["leap_wait"] = _rng.randf_range(5.2, 7.6)
				pos = Vector3(to.x, SEA_Y - 0.85, to.z)
				sf["pos"] = pos
				if bool(sf["was_above"]):
					sf["was_above"] = false
					_small_splash(pos, 0.30)
			else:
				var p := from.lerp(to, t)
				p.y = SEA_Y - 0.75 + sin(t * PI) * peak
				var nt := minf(t + 0.04, 1.0)
				var pn := from.lerp(to, nt)
				pn.y = SEA_Y - 0.75 + sin(nt * PI) * peak
				sf["pos"] = p
				root_n.position = p
				_aim(sf, pn - p, 14.0, delta, 0.0)
				if anim != null:
					if anim.has_animation("leap") and anim.assigned_animation != "leap":
						anim.play("leap", 0.10)
					anim.speed_scale = 1.35
				var above := p.y > SEA_Y + 0.15
				if above != bool(sf["was_above"]):
					sf["was_above"] = above
					_small_splash(p, 0.22 if above else 0.30)
				continue

		# Cruzeiro submerso com navegação reativa: nunca cruza a ilha, ilhotas ou píeres.
		var goal2 := _push_out_of_obstacles(Vector2(c.x + cos(angle) * rx, c.y + sin(angle) * rz), 3.5)
		var yaw: float = sf["yaw"]
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var want := atan2(-(goal2.x - pos.x), -(goal2.y - pos.z))
		var agile := 2.4
		if not _is_clear_sea(pos.x + fwd.x * 8.0, pos.z + fwd.z * 8.0, 2.2, 3.0):
			var escaped := false
			for off: float in [way * 0.6, -way * 0.6, way * 1.25, -way * 1.25, PI]:
				var test_yaw := yaw + off
				var td := Vector3(-sin(test_yaw), 0.0, -cos(test_yaw))
				if _is_clear_sea(pos.x + td.x * 8.0, pos.z + td.z * 8.0, 2.2, 2.5):
					want = test_yaw
					escaped = true
					break
			if not escaped:
				want = atan2(-(c.x - pos.x), -(c.y - pos.z))
			agile = 3.6
		var turn := clampf(angle_difference(yaw, want) * 2.2, -agile, agile)
		yaw += turn * delta
		fwd = Vector3(-sin(yaw), 0.0, -cos(yaw))
		var spd: float = sf["cruise_speed"]
		var next_pos := pos + fwd * spd * delta
		if _is_clear_sea(next_pos.x, next_pos.z, 1.8, 2.2):
			pos.x = next_pos.x
			pos.z = next_pos.z
		else:
			var safe := _push_out_of_obstacles(Vector2(pos.x, pos.z), 3.0)
			var back := Vector2(safe.x - pos.x, safe.y - pos.z)
			if back.length_squared() > 0.001:
				var step := back.normalized() * minf(back.length(), spd * delta)
				pos.x += step.x
				pos.z += step.y
		var bed := WorldTerrain.height_at(pos.x, pos.z)
		var swim_y := SEA_Y - 0.95 + sin(_time * 1.15 + float(sf["phase"])) * 0.30
		var min_y := minf(bed + 0.75, SEA_Y - 0.65)
		pos.y = clampf(lerpf(pos.y, maxf(swim_y, min_y), 1.0 - exp(-5.0 * delta)), min_y, SEA_Y - 0.58)
		sf["pos"] = pos
		sf["yaw"] = yaw

		# Só inicia o salto se origem, meio e aterrissagem estiverem em mar fundo aberto.
		sf["leap_wait"] = float(sf["leap_wait"]) - delta
		if float(sf["leap_wait"]) <= 0.0:
			var leap_dist := spd * 1.48
			var to_p := Vector3(pos.x + fwd.x * leap_dist, SEA_Y - 0.75, pos.z + fwd.z * leap_dist)
			var mid_p := pos.lerp(to_p, 0.5)
			if _is_clear_sea(pos.x, pos.z, 2.4, 3.2) and _is_clear_sea(mid_p.x, mid_p.z, 2.4, 3.2) and _is_clear_sea(to_p.x, to_p.z, 2.4, 3.5):
				sf["leaping"] = true
				sf["leap_t"] = 0.0
				sf["leap_dur"] = _rng.randf_range(1.22, 1.42)
				sf["leap_from"] = Vector3(pos.x, SEA_Y - 0.75, pos.z)
				sf["leap_to"] = to_p
				sf["leap_peak"] = _rng.randf_range(3.1, 3.6)
				sf["was_above"] = false
			else:
				sf["leap_wait"] = 0.9

		root_n.position = pos
		_aim(sf, fwd * spd + Vector3(0.0, (swim_y - pos.y) * 1.4, 0.0), 10.0, delta, clampf(-turn * 0.20, -0.35, 0.35))
		if anim != null:
			if anim.has_animation("swim") and anim.assigned_animation != "swim":
				anim.play("swim", 0.18)
			anim.speed_scale = 1.15
		if bool(sf["was_above"]):
			sf["was_above"] = false
