extends RefCounted
## Efeitos dos poderes (scripts/game/class_powers.gd). Cada um é montado em camadas:
## preparação, golpe, impacto e dissipação, juntando marcas no chão desenhadas em código
## (power_ground.gdshader), feixes (power_beam.gdshader), partículas e ondas do OrganicFx,
## peças low poly próprias (GameVfx, FlameBed), luz e tremor de câmera. Roda igual em todas as máquinas.

const ShaderKeep = preload("res://scripts/core/shader_keep.gd")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const GameVfx = preload("res://scripts/combat/game_vfx.gd")
const FlameBed = preload("res://scripts/combat/flame_bed.gd")
const EffekseerVfx = preload("res://scripts/combat/effekseer_vfx.gd")
const PowerModels = preload("res://scripts/combat/power_models.gd")
const GROUND := preload("res://shaders/power_ground.gdshader")
const BEAM := preload("res://shaders/power_beam.gdshader")
const DOME := preload("res://shaders/crystal_dome.gdshader")
const CRYSTAL := preload("res://vfx/meshes/crystal.res")
const ROCK := preload("res://vfx/meshes/rock.res")
const FLASH := preload("res://shaders/screen_flash.gdshader")

const ICE := Color(0.3, 0.75, 1.0)
const ARCANE := Color(0.55, 0.36, 1.0)
const GOLD := Color(1.0, 0.72, 0.16)
const STEEL := Color(0.82, 0.9, 1.0)
const WAR := Color(1.0, 0.45, 0.16)
const LEAF := Color(0.5, 0.9, 0.2)
const FIRE := Color(1.0, 0.46, 0.1)
const STONE := Color("#6d6152")
const DIRT := Color("#8f7758")      # terra levantada, da cor das trilhas (clara demais parecia pipoca)
const SNOW := Color("#d8ecfa")
const GLACIER := Color("#7fb6d8")   # placas de gelo da cratera

enum Mark { RUNE, TARGET, CRACK, PATCH, SOUL }

static var rehearsing := false      # ensaio no carregamento (fight_warmup.gd): sem tremor nem clarão


# --- Ferramentas ------------------------------------------------------------------

static func _after(host: Node, seconds: float, what: Callable) -> void:
	host.get_tree().create_timer(seconds).timeout.connect(what)


## Como _after, mas preso ao nó: se ele sumir antes, nada roda.
static func _later_on(node: Node, seconds: float, what: Callable) -> void:
	var tween := node.create_tween()
	tween.tween_interval(maxf(seconds, 0.001))
	tween.tween_callback(what)


static func _shake(host: Node, amount: float) -> void:
	if not rehearsing:
		host.get_tree().call_group("game_camera", "shake", amount)


## Peça do GameVfx no chão, inclinada com o relevo.
static func _burst(parent: Node, at: Vector3, name: String, scale := 1.0) -> Node3D:
	return GameVfx.play(parent, name, at, scale, {"ground": true})


## Peça do GameVfx no ar, virada para o golpe.
static func _pop(parent: Node, at: Vector3, name: String, scale := 1.0, way := Vector3.ZERO) -> Node3D:
	return GameVfx.play(parent, name, at, scale, {"way": way, "near": 0.4})


## Marca no chão que se abre (open), fica (hold) e apaga (close).
static func _mark(parent: Node, at: Vector3, radius: float, mode: int, color: Color, open := 0.2,
		hold := 0.6, close := 0.4, spin := 0.7) -> MeshInstance3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var material := ShaderMaterial.new()
	if mode == Mark.SOUL:
		material.shader = preload("res://shaders/necro_ritual.gdshader")
	else:
		material.shader = GROUND
		material.set_shader_parameter("mode", mode)
	material.set_shader_parameter("color", color)
	material.set_shader_parameter("spin", spin)
	material.set_shader_parameter("seed", randf() * 40.0)
	material.set_shader_parameter("progress", 0.05)
	var node := MeshInstance3D.new()
	if parent is CharacterBody3D:      # anda com o herói: plana
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * radius * 2.0
		node.mesh = plane
	else:
		node.mesh = GameVfx.ground_sheet(at, radius * 2.0)
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	var ground := WorldTerrain.height_at(at.x, at.z)
	node.global_position = Vector3(at.x, (ground if absf(at.y - ground) < 1.5 else at.y) + 0.15, at.z)
	var tween := node.create_tween()
	tween.tween_method(func(v: float) -> void: material.set_shader_parameter("progress", v), 0.05, 1.0, open) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(hold)
	tween.tween_method(func(v: float) -> void: material.set_shader_parameter("fade", v), 1.0, 0.0, close)
	tween.tween_callback(node.queue_free)
	return node


static func _light(parent: Node, at: Vector3, color: Color, energy: float, reach: float, seconds: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	parent.add_child(light)
	light.global_position = at
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.tween_callback(light.queue_free)


## Peso do impacto de um poder grande: clarão nas bordas da tela, soco de zoom da câmera,
## pulso de luz e brasa no chão. Quanto mais longe do herói local, menos a tela sente.
static func impact_frame(host: Node, at: Vector3, color: Color, strength := 1.0) -> void:
	if host == null or not host.is_inside_tree() or rehearsing:
		return
	var gap := 0.0
	for node: Node in host.get_tree().get_nodes_in_group("players"):
		if node is Node3D and node.is_multiplayer_authority():
			gap = (node as Node3D).global_position.distance_to(at)
	var near := clampf(1.0 - gap / 20.0, 0.0, 1.0)
	if near > 0.0:
		host.get_tree().call_group("game_camera", "punch_zoom", 0.55 * strength * (0.4 + 0.6 * near))
		_screen_flash(host, color, 0.34 * strength * near, 0.22 + 0.16 * strength)
	_light(host, at + Vector3(0, 1.6, 0), color, 6.5 * strength, 10.0 + 3.0 * strength, 0.3 + 0.12 * strength)


static func _screen_flash(host: Node, color: Color, amount: float, seconds: float) -> void:
	var tree := host.get_tree()
	var layer := tree.root.get_node_or_null("PowerFlash") as CanvasLayer
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "PowerFlash"
		layer.layer = 40
		var rect := ColorRect.new()
		rect.name = "Rect"
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		var fresh := ShaderMaterial.new()
		fresh.shader = FLASH
		rect.material = fresh
		layer.add_child(rect)
		tree.root.add_child(layer)
	var material := (layer.get_node("Rect") as ColorRect).material as ShaderMaterial
	var raw: Variant = material.get_shader_parameter("amount")
	var current := float(raw) if raw != null else 0.0
	var peak := maxf(current, amount)
	material.set_shader_parameter("tint", color)
	material.set_shader_parameter("amount", peak)
	var tween := layer.create_tween()
	tween.tween_method(func(v: float) -> void: material.set_shader_parameter("amount", v), peak, 0.0, seconds) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## Gelo: névoa branca rente ao chão, anel de geada que cresce e uma segunda onda fria.
static func _frost_nova(host: Node, at: Vector3, radius: float) -> void:
	OrganicFx.dust(host, at, 22, radius * 0.9, SNOW, 2.6, 1.3)
	_mark(host, at, radius * 1.45, Mark.RUNE, Color(ICE, 0.7), 0.3, 0.7, 0.8, -2.0)
	_after(host, 0.12, func() -> void: OrganicFx.shockwave(host, at, radius * 1.5, ICE, {"time": 0.6, "thickness": 0.16, "scorch": 0.0}))
	for i in 10:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 10.0 + 0.3)
		_after(host, 0.05 + 0.02 * i, func() -> void: OrganicFx.shards(host, at + way * radius * 0.8 + Vector3(0, 0.2, 0), Vector3.UP + way * 0.5, SNOW, 3, 5.0, 0.8))
	OrganicFx.embers(host, at, SNOW, 30, 1.2, radius * 0.9)


## Arcano: três anéis de runas girando em sentidos opostos e fagulhas em espiral.
static func _arcane_orbit(host: Node, at: Vector3, radius: float) -> void:
	for ring in 3:
		_mark(host, at, radius * (0.55 + 0.3 * ring), Mark.RUNE, Color(ARCANE, 0.8 - 0.15 * ring), 0.2 + 0.08 * ring, 0.4, 0.45, (3.5 if ring % 2 == 0 else -3.5))
	for i in 18:
		var angle := TAU * i / 18.0
		_after(host, 0.01 * i, func() -> void:
			var way := Vector3.RIGHT.rotated(Vector3.UP, angle)
			OrganicFx.sparks(host, at + way * radius * 0.4 + Vector3(0, 0.3, 0), (way + Vector3.UP * 1.4).normalized(), Color(0.85, 0.7, 1.0), 2, 6.0, 0.4, -2.0))


## Luz: anéis dourados que sobem encolhendo, como um halo, e poeira de brilho.
static func _holy_rise(host: Node, at: Vector3, radius: float) -> void:
	for i in 5:
		_after(host, 0.07 * i, func() -> void:
			EffekseerVfx.spinning_ring_cc0(host, "circle_05", at + Vector3(0, 0.3 + 0.55 * i, 0), Color(GOLD, 0.85 - 0.12 * i), radius * (0.95 - 0.13 * i), 0.5, 2.5 + i, null, 0.16))
	OrganicFx.embers(host, at, Color(1.0, 0.95, 0.7), 36, 4.2, radius * 0.5, 1.2)


## Guerra: lascas de pedra pesadas, cratera rachada e onda de poeira.
static func _war_debris(host: Node, at: Vector3, radius: float) -> void:
	OrganicFx.shards(host, at + Vector3(0, 0.3, 0), Vector3.UP, STONE, 16, 7.5, 1.6)
	OrganicFx.dust(host, at, 18, radius * 1.1, DIRT, 3.6, 1.6)
	_after(host, 0.06, func() -> void: OrganicFx.shockwave(host, at, radius * 1.35, Color(1.0, 0.85, 0.55), {"time": 0.4, "thickness": 0.2, "scorch": 0.35}))


## Fogo: coluna de brasa e fumaça subindo e onda de calor no chão.
static func _fire_column(host: Node, at: Vector3, radius: float) -> void:
	OrganicFx.embers(host, at, FIRE, 46, 5.5, radius * 0.35, 1.3)
	EffekseerVfx.burst_cc0(host, "smoke_01", at + Vector3(0, 0.5, 0), Color(0.3, 0.24, 0.22, 0.55), {
		"amount": 10, "lifetime": 1.1, "direction": Vector3.UP, "spread": 25.0, "speed_min": 2.2, "speed_max": 4.6, "scale": 0.9, "additive": false, "gravity": Vector3(0, 1.6, 0), "ground": true, "ground_offset": 0.6,
	})
	_after(host, 0.12, func() -> void: OrganicFx.shockwave(host, at, radius * 1.4, FIRE, {"time": 0.5, "thickness": 0.18, "scorch": 0.4}))


static func _additive(color: Color) -> StandardMaterial3D:
	var m := ShaderKeep.standard(&"power_fx._additive")
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	return m


static func _mesh(parent: Node, mesh: Mesh, material: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.position = at
	return node


## Cilindro de energia de a até b.
static func _tube(parent: Node, a: Vector3, b: Vector3, radius: float, color: Color, flow: float, cut: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 1.0
	mesh.radial_segments = 10
	mesh.rings = 12
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := ShaderMaterial.new()
	material.shader = BEAM
	material.set_shader_parameter("color", color)
	material.set_shader_parameter("flow", flow)
	material.set_shader_parameter("cut", cut)
	material.set_shader_parameter("grain", a.distance_to(b) * 4.0)
	var node := _mesh(parent, mesh, material)
	var along := b - a
	var side := along.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized()
	node.global_transform = Transform3D(Basis(side, along, side.cross(along.normalized())), (a + b) * 0.5)
	return node


static func _fade_tube(node: MeshInstance3D, hold: float, seconds: float) -> void:
	var material := node.material_override as ShaderMaterial
	var tween := node.create_tween()
	tween.tween_interval(hold)
	tween.tween_method(func(v: float) -> void: material.set_shader_parameter("fade", v), 1.0, 0.0, seconds)
	tween.parallel().tween_property(node, "scale:x", node.scale.x * 0.2, seconds)
	tween.parallel().tween_property(node, "scale:z", node.scale.z * 0.2, seconds)
	tween.tween_callback(node.queue_free)


## Escudo de energia curvo que vai à frente do herói: brilha na borda da frente e
## se apaga para os lados, para cima e para baixo.
static func _shield_wall(player: Node3D, aim: Vector3, seconds: float) -> void:
	var around := 16
	var rows := [[0.12, 0.0], [0.55, 0.55], [1.15, 0.8], [1.55, 0.95], [1.8, 0.0]]
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var facing := atan2(aim.x, aim.z)
	for row: Array in rows:
		for i in around + 1:
			var side := float(i) / around * 2.0 - 1.0
			var angle := facing + side * deg_to_rad(68.0)
			vertices.append(Vector3(sin(angle) * 0.95, float(row[0]), cos(angle) * 0.95))
			colors.append(Color(GOLD.lerp(Color.WHITE, float(row[1]) * 0.45), float(row[1]) * (1.0 - side * side) * 0.26))
	for r in rows.size() - 1:
		for i in around:
			var a := r * (around + 1) + i
			var b := a + around + 1
			indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := _additive(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	var wall := _mesh(player, mesh, material)
	wall.scale = Vector3(0.4, 0.4, 0.4)
	var tween := wall.create_tween()
	tween.tween_property(wall, "scale", Vector3.ONE, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(seconds - 0.08, 0.05))
	tween.tween_property(wall, "transparency", 1.0, 0.18)
	tween.tween_callback(wall.queue_free)


## Coluna de luz: miolo que brilha e halo largo, os dois sumindo no alto.
static func _column(parent: Node, at: Vector3, radius: float, height: float, hold: float, seconds: float) -> void:
	for layer: Array in [[0.24, Color(1.3, 1.05, 0.38, 0.42), -11.0, 0.1], [1.0, Color(1.0, 0.74, 0.14, 0.22), -6.0, 0.25]]:
		var tube := _tube(parent, at, at + Vector3(0, height, 0), radius * float(layer[0]), layer[1], layer[2], layer[3])
		(tube.material_override as ShaderMaterial).set_shader_parameter("tip_fade", 0.7)
		var wide := tube.scale
		tube.scale = Vector3(wide.x * 0.2, wide.y, wide.z * 0.2)
		tube.create_tween().tween_property(tube, "scale", wide, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_fade_tube(tube, hold, seconds)


static func ice_material() -> StandardMaterial3D:
	var ice := ShaderKeep.standard(&"power_fx.ice_material")
	ice.albedo_color = Color(0.62, 0.86, 1.0)
	ice.roughness = 0.14
	ice.metallic = 0.1
	ice.emission_enabled = true
	ice.emission = Color(0.1, 0.36, 0.72)
	ice.rim_enabled = true
	ice.rim = 0.8
	return ice


## Cristais facetados que rompem o chão, ficam um instante e afundam.
static func _crystals(parent: Node, at: Vector3, size := 1.0, hold := 1.0, count := 6) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	PowerModels.ice_spire_burst(parent, at, size * (1.18 if count <= 6 else 1.05), hold)
	var ice := ice_material()
	var root := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(root)
	root.global_position = GameVfx.floor_at(at).origin
	var turn := randf() * TAU
	var center := count <= 6      # em volta de um inimigo congelado o meio fica vazio
	for i in count:
		var height := (1.35 if i == 0 and center else randf_range(0.5, 0.95)) * size
		var way := Vector3.RIGHT.rotated(Vector3.UP, turn + TAU * i / (count - 1 if center else count))
		var spike := _mesh(root, CRYSTAL, ice)
		if i > 0 or not center:
			spike.position = way * (randf_range(0.2, 0.42) if center else randf_range(0.5, 0.66)) * size
			spike.rotate(way.cross(Vector3.UP).normalized(), -randf_range(0.25, 0.6))
		spike.rotate_object_local(Vector3.UP, randf() * TAU)
		spike.scale = Vector3(1.25, 1.0, 1.25) * height
	root.scale = Vector3(0.6, 0.02, 0.6)
	var tween := root.create_tween()
	tween.tween_property(root, "scale", Vector3.ONE, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(hold)
	tween.tween_property(root, "scale", Vector3(0.7, 0.01, 0.7), 0.3).set_ease(Tween.EASE_IN)
	tween.tween_callback(root.queue_free)


## Flecha 3D (ponta para -Z local).
static func _arrow(parent: Node, size := 1.0, glow := Color(0, 0, 0, 0), plume := Color("#d0462f")) -> Node3D:
	var arrow := Node3D.new()
	parent.add_child(arrow)
	var wood := ShaderKeep.standard(&"power_fx._arrow")
	wood.albedo_color = Color("#8a5a33")
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.018
	shaft.bottom_radius = 0.018
	shaft.height = 0.75
	_mesh(arrow, shaft, wood).rotation.x = -PI * 0.5
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.06
	tip.height = 0.17
	var steel := ShaderKeep.standard(&"power_fx._arrow2")
	steel.albedo_color = Color("#e4e9f0")
	steel.emission_enabled = true
	steel.emission = Color("#9aa4b4")
	var head := _mesh(arrow, tip, steel, Vector3(0, 0, -0.45))
	head.rotation.x = -PI * 0.5
	var feather := ShaderKeep.standard(&"power_fx._arrow3") if plume == Color("#d0462f") else ShaderKeep.standard(&"power_fx._arrow4")
	feather.albedo_color = plume
	var vane := BoxMesh.new()
	vane.size = Vector3(0.13, 0.008, 0.16)
	_mesh(arrow, vane, feather, Vector3(0, 0, 0.32))
	_mesh(arrow, vane, feather, Vector3(0, 0, 0.32)).rotation.z = PI * 0.5
	if glow.a > 0.0:      # risco de luz ao longo da flecha (não uma bola na ponta)
		var aura := SphereMesh.new()
		aura.radius = 0.06
		aura.height = 0.12
		var streak := _mesh(arrow, aura, _additive(glow), Vector3(0, 0, -0.1))
		streak.scale = Vector3(1.0, 1.0, 9.0)
	arrow.scale = Vector3.ONE * size
	return arrow


static func _aim(node: Node3D, at: Vector3, way: Vector3) -> void:
	node.global_position = at
	if way.length_squared() > 0.0001:
		node.look_at(at + way, Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.RIGHT)


# --- Entrada ----------------------------------------------------------------------

static func play(host: Node, what: String, data: Dictionary) -> void:
	if host == null or not host.is_inside_tree():
		return
	var at: Vector3 = data.get("at", Vector3.ZERO)
	var up := Vector3(0, 1.0, 0)
	var sm := host.get_node_or_null("/root/SoundManager")
	if sm != null:
		sm.call("power", what, at)
		if what == "cast_comet":      # o bloco de gelo cai depois do gesto
			var spot: Vector3 = data["spot"]
			sm.call("_later", float((data["power"] as Dictionary)["delay"]), func() -> void: sm.call("power", "comet", spot))
	match what:
		# ===== Arcanista =====
		"cast_comet":
			var power: Dictionary = data["power"]
			_cast_ice(host, at)
			_comet(host, data["spot"], float(power["delay"]), float(power["radius"]))
		"cast_beam":
			impact_frame(host, at, ICE, 0.4)
			var aim: Vector3 = data["aim"]
			var tip := at + aim * 0.75 + Vector3(0, 1.2, 0)
			_cast_ice(host, at)
			_pop(host, tip, "ice_charge")
			OrganicFx.converge(host, tip, ICE, 26, 1.3, 0.4)
		"beam":
			_beam(host, int(data["peer"]), at, data["aim"], float(data["reach"]), float(data["seconds"]))
		"beam_end":
			_beam_end(host, int(data["peer"]))
		"cast_barrier":
			impact_frame(host, at, ARCANE, 0.45)
			_mark(host, at, 1.5, Mark.RUNE, ARCANE, 0.35, 0.2, 0.3, 2.0)
			EffekseerVfx.play_efk(host, "magic_circle", at, 0.24, 0.0, 0.0, 1.25, 1.4, ARCANE)
			EffekseerVfx.spinning_ring_cc0(host, "circle_05", at, Color(ARCANE, 0.85), 1.45, 0.8, 2.6, null, 0.16)
			OrganicFx.converge(host, at + up, ARCANE, 30, 1.7, 0.4)
		"barrier":
			_barrier(host, data["player"], float(data["seconds"]))
		"cast_wave":
			_mark(host, at, 1.2, Mark.RUNE, ARCANE, 0.3, 0.15, 0.2, 4.0)
			EffekseerVfx.spinning_ring_cc0(host, "star_07", at, Color(ARCANE, 0.9), 1.3, 0.6, 4.0, null, 0.18)
			OrganicFx.converge(host, at + up, ARCANE, 40, 2.4, float((data["power"] as Dictionary)["delay"]))
		"wave":
			var radius := float(data["radius"])
			EffekseerVfx.play_efk(host, "magic_circle", at, clampf(radius * 0.13, 0.28, 0.52), 0.0, 0.0, 1.4, 1.2, ARCANE)
			EffekseerVfx.burst_cc0(host, "spark_04", at, ARCANE, {
				"amount": 16, "lifetime": 0.42, "spread": 180.0, "speed_min": 3.5, "speed_max": 8.5, "scale": 0.4, "ground": true, "ground_offset": 0.45,
			})
			EffekseerVfx.burst_cc0(host, "smoke_01", at, Color(0.62, 0.52, 0.95, 0.42), {
				"amount": 10, "lifetime": 0.5, "spread": 120.0, "speed_min": 1.6, "speed_max": 4.0, "scale": 0.68, "additive": false, "gravity": Vector3(0, 1.0, 0), "ground": true, "ground_offset": 0.3,
			})
			OrganicFx.shockwave(host, at, radius, Color(0.85, 0.75, 1.0), {"time": 0.42, "thickness": 0.12, "scorch": 0.0})
			_after(host, 0.09, func() -> void: OrganicFx.shockwave(host, at, radius * 0.75, ARCANE, {"time": 0.45, "scorch": 0.0}))
			_mark(host, at, radius, Mark.RUNE, Color(ARCANE, 0.7), 0.22, 0.05, 0.4, 3.0)
			_burst(host, at, "arcane_burst", radius / 3.2)
			OrganicFx.dust(host, at, 14, radius * 0.7, DIRT, 4.0, 1.1)
			for i in 14:
				var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 14.0)
				OrganicFx.sparks(host, at + way * 0.6 + Vector3(0, 0.5, 0), way, ARCANE, 3, 9.0, 0.9, -3.0)
			_light(host, at + up, ARCANE, 3.0, radius + 2.0, 0.35)
			PowerModels.arcane_sigil_lens(host, at, Vector3.FORWARD, radius * 0.92, 0.68, ARCANE, false)
			impact_frame(host, at, ARCANE, 0.8)
			_arcane_orbit(host, at, radius)
			_shake(host, 0.6)
		"cast_spikes":
			var aim: Vector3 = data["aim"]
			_cast_ice(host, at)
			OrganicFx.beam(host, at + Vector3(0, 0.2, 0), aim, 3.0, Color.WHITE, ICE, 0.16)
		"spike":
			_mark(host, at, 0.95, Mark.PATCH, ICE, 0.12, 1.1, 0.7)
			EffekseerVfx.burst_cc0(host, "spark_04", at, ICE, {
				"amount": 7, "lifetime": 0.32, "direction": Vector3.UP, "spread": 45.0, "speed_min": 2.2, "speed_max": 5.0, "scale": 0.3, "ground": true, "ground_offset": 0.25,
			})
			_crystals(host, at, 1.0)
			OrganicFx.shards(host, at + Vector3(0, 0.2, 0), Vector3.UP, SNOW, 5, 3.0, 0.8)
			OrganicFx.embers(host, at, ICE, 5, 1.6, 0.5)
			_light(host, at + up, ICE, 1.2, 2.5, 0.3)
			OrganicFx.dust(host, at, 6, 0.8, SNOW, 1.8, 0.9)
		"frozen":
			_crystals(host, at, 1.0, float(data["seconds"]), 9)
			_pop(host, at + Vector3(0, 0.6, 0), "ice_hit", 1.3)
		# ===== Guerreiro =====
		"cast_leap":
			_leap_start(host, data)
		"leap":
			var radius := float(data["radius"])
			EffekseerVfx.spinning_ring_cc0(host, "circle_05", at, Color(GOLD, 0.9), radius * 0.92, 0.5, 2.0, null, 0.18)
			EffekseerVfx.burst_cc0(host, "dirt_01", at, Color(0.82, 0.72, 0.58, 0.8), {
				"amount": 14, "lifetime": 0.48, "direction": Vector3.UP, "spread": 75.0, "speed_min": 3.0, "speed_max": 7.0, "scale": 0.5, "additive": false, "ground": true, "ground_offset": 0.2,
			})
			OrganicFx.slam(host, at, radius, GOLD, STONE, DIRT, 0.8)
			_mark(host, at, radius * 0.85, Mark.CRACK, WAR, 0.1, 1.2, 0.8, 0.0)
			_burst(host, at, "gold_slam", radius / 2.8)
			OrganicFx.sparks(host, at + Vector3(0, 0.3, 0), Vector3.UP, GOLD, 24, 8.0, 0.35)
			_light(host, at + up, GOLD, 4.0, radius + 3.0, 0.4)
			PowerModels.crater_burst(host, at, radius * 0.82, STONE, GOLD, 1.15)
			impact_frame(host, at, GOLD, 1.1)
			_war_debris(host, at, radius)
			_shake(host, 0.95)
		"cast_whirl":
			var player := host.get_node_or_null(data["player"]) as Node3D
			if player != null:
				OrganicFx.trail(host, player, "dash", Vector3(0, 0.1, 0))
			_mark(host, at, 1.3, Mark.RUNE, STEEL, 0.15, 0.7, 0.2, -9.0)
		"whirl":
			_whirl(host, data)
		"cast_charge":
			_charge(host, data)
		"bash":
			var aim: Vector3 = data["aim"]
			EffekseerVfx.play_efk(host, "slash_impact", at, 0.26, EffekseerVfx.yaw_from_aim(aim), 0.0, 1.35, 1.0, GOLD)
			_pop(host, at + up, "steel_crit", 1.1, aim)
			OrganicFx.sparks(host, at + up, aim, GOLD, 14, 8.0, 0.6)
			OrganicFx.shards(host, at + up, aim, STONE, 6, 4.0)
			GameVfx.play(host, "stun", at + Vector3(0, 1.75, 0), 1.0, {"seconds": data["seconds"]})
			impact_frame(host, at, GOLD, 0.55)
			_shake(host, 0.4)
		"cast_warcry":
			_mark(host, at, 1.6, Mark.RUNE, WAR, 0.35, 0.2, 0.3, 3.0)
			OrganicFx.converge(host, at + Vector3(0, 1.3, 0), WAR, 46, 2.6, float((data["power"] as Dictionary)["delay"]))
		"warcry":
			var radius := float(data["radius"])
			EffekseerVfx.burst_cc0(host, "spark_01", at, GOLD, {
				"amount": 16, "lifetime": 0.45, "direction": Vector3.UP, "spread": 85.0, "speed_min": 3.2, "speed_max": 7.5, "scale": 0.4, "ground": true, "ground_offset": 0.8,
			})
			# one clean, wide wave: a ragged thin front at this size reads as scribbles
			OrganicFx.shockwave(host, at, radius * 0.7, Color(GOLD, 0.6), {"time": 0.55, "thickness": 0.2, "wobble": 0.04, "scorch": 0.0})
			_mark(host, at, 2.4, Mark.RUNE, Color(GOLD, 0.8), 0.25, 0.2, 0.45, 2.0)
			_burst(host, at, "gold_rise", 1.5)
			_pop(host, at + Vector3(0, 1.6, 0), "holy_burst")
			OrganicFx.dust(host, at, 12, 2.0, DIRT, 3.0)
			OrganicFx.sparks(host, at + up * 1.6, Vector3.UP, GOLD, 26, 7.0, 0.3, -4.0)
			_light(host, at + up * 1.5, WAR, 3.5, 7.0, 0.7)
			PowerModels.war_crest_burst(host, at, radius)
			impact_frame(host, at, WAR, 1.0)
			_holy_rise(host, at, radius * 0.4)
			_shake(host, 0.6)
		"might":
			_might(host, data["player"], float(data["seconds"]))
		"cast_judgment":
			var power: Dictionary = data["power"]
			var spot: Vector3 = data["spot"]
			var delay := float(power["delay"])
			_mark(host, at, 1.3, Mark.RUNE, GOLD, 0.3, delay, 0.3, 1.5)
			_mark(host, spot, float(power["radius"]), Mark.RUNE, Color(GOLD, 0.82), 0.45, delay - 0.2, 0.5, 0.9)
			OrganicFx.converge(host, at + Vector3(0, 2.4, 0), GOLD, 44, 2.0, delay * 0.8)
			PowerModels.judgment_sword_drop(host, spot, delay, float(power["radius"]))
			_after(host, delay * 0.55, func() -> void: _pop(host, spot + Vector3(0, 3.6, 0), "holy_burst", 1.3))
		"pillar":
			PowerModels.judgment_mini_sword(host, at)
			_column(host, at, 0.34, 5.2, 0.16, 0.32)
			_burst(host, at, "gold_rise", 1.0)
			OrganicFx.shockwave(host, at, 1.3, Color(1.0, 0.95, 0.7), {"time": 0.35, "scorch": 0.0})
			OrganicFx.sparks(host, at + Vector3(0, 0.4, 0), Vector3.UP, GOLD, 16, 7.0, 0.5, -5.0)
		"judgment":
			var radius := float(data["radius"])
			# feixe dourado translúcido que emoldura a espada gigante espiritual cravada no centro
			_column(host, at, 0.65, 7.5, 0.18, 0.42)
			_mark(host, at, radius * 0.8, Mark.PATCH, Color(GOLD, 0.55), 0.12, 0.35, 0.6, 0.0)
			_burst(host, at, "holy_burst", radius / 2.2)
			OrganicFx.shockwave(host, at, radius, GOLD, {"time": 0.55, "scorch": 0.1})
			OrganicFx.embers(host, at, Color(1.0, 0.95, 0.75), 40, 3.0, radius * 0.6)
			_light(host, at + up * 2.0, GOLD, 4.5, radius + 4.0, 0.6)
			impact_frame(host, at, GOLD, 1.25)
			_holy_rise(host, at, radius)
			_shake(host, 0.75)
		"blessed":
			EffekseerVfx.spinning_ring_cc0(host, "circle_05", at, Color(0.75, 1.0, 0.65, 0.9), 1.1, 0.7, 2.8, null, 0.16)
			EffekseerVfx.burst_cc0(host, "spark_01", at, Color(0.8, 1.0, 0.7, 0.9), {
				"amount": 10, "lifetime": 0.5, "direction": Vector3.UP, "spread": 40.0, "speed_min": 1.8, "speed_max": 4.2, "scale": 0.3, "gravity": Vector3(0, 0.8, 0), "ground": true, "ground_offset": 0.3,
			})
			_burst(host, at, "bless")
			OrganicFx.embers(host, at + Vector3(0, 0.3, 0), Color(0.7, 1.0, 0.6), 14, 2.0, 0.4)
		# ===== Patrulheiro =====
		"cast_rain":
			_rain(host, data)
		"cast_pierce":
			var aim: Vector3 = data["aim"]
			var delay := float((data["power"] as Dictionary)["delay"])
			var tip := at + aim * 0.6 + Vector3(0, 1.3, 0)
			_mark(host, at, 1.1, Mark.RUNE, LEAF, 0.3, delay - 0.2, 0.2, 2.5)
			OrganicFx.converge(host, tip, GOLD, 40, 1.6, delay)
			_pop(host, tip, "gold_charge")
		"pierce":
			_pierce(host, at, data["aim"], float(data["reach"]))
		"cast_leapshot":
			var player := host.get_node_or_null(data["player"]) as Node3D
			if player != null:
				OrganicFx.trail(host, player, "dash", Vector3(0, 0.1, 0))
			OrganicFx.dust(host, at, 8, 0.8, DIRT, 2.4)
			OrganicFx.dust(host, at, 4, 0.5, DIRT, 1.6, 0.7)
		"volley":
			for shot: Array in data["shots"]:
				var way: Vector3 = shot[0]
				_shoot(host, at + way * 0.5, at + way * maxf(float(shot[1]), 0.6), 30.0, "arrow", LEAF)
			_light(host, at, LEAF, 1.5, 3.0, 0.2)
		"cast_kick":
			OrganicFx.dust(host, at, 5, 0.6, DIRT, 1.8)
		"kick":
			var aim: Vector3 = data["aim"]
			var front := at + aim * 1.1
			OrganicFx.swing(host, at, EffekseerVfx.yaw_from_aim(aim), float(data["radius"]), "guardian")
			EffekseerVfx.burst_cc0(host, "dirt_01", front, Color(0.85, 0.76, 0.6, 0.75), {
				"amount": 12, "lifetime": 0.4, "direction": aim + Vector3.UP * 0.35, "spread": 48.0,
				"speed_min": 3.0, "speed_max": 7.0, "scale": 0.42, "additive": false, "ground": true, "ground_offset": 0.2,
			})
			_pop(host, front + up * 0.8, "steel_crit", 1.3, aim)
			OrganicFx.shockwave(host, front, float(data["radius"]) * 0.75, Color(1.0, 0.9, 0.7), {"time": 0.3, "scorch": 0.0})
			for i in 7:
				var way := aim.rotated(Vector3.UP, deg_to_rad(-55.0 + i * 18.0))
				OrganicFx.dust(host, at + way * 1.3, 2, 0.3, DIRT, 2.6)
				OrganicFx.sparks(host, at + way * 0.8 + up * 0.6, way, GOLD, 3, 7.0, 0.9)
			impact_frame(host, front, GOLD, 0.45)
			_shake(host, 0.4)
		"cast_blast":
			var spot: Vector3 = data["spot"]
			var power: Dictionary = data["power"]
			_mark(host, spot, float(power["radius"]), Mark.TARGET, FIRE, 0.25, float(power["delay"]) + float(power["flight"]) - 0.35, 0.2, 2.5)
			OrganicFx.converge(host, at + (data["aim"] as Vector3) * 0.6 + Vector3(0, 1.3, 0), FIRE, 24, 1.0, float(power["delay"]))
		"blast_fly":
			_blast_fly(host, data)


static func _cast_ice(host: Node, at: Vector3) -> void:
	_mark(host, at, 1.15, Mark.RUNE, ICE, 0.3, 0.35, 0.3, 2.2)
	EffekseerVfx.play_efk(host, "magic_circle", at, 0.22, 0.0, 0.0, 1.35, 1.2, ICE)
	EffekseerVfx.spinning_ring_cc0(host, "circle_05", at, Color(ICE, 0.85), 1.2, 0.7, 2.8, null, 0.16)
	EffekseerVfx.spinning_ring_cc0(host, "star_07", at, Color(0.8, 0.95, 1.0, 0.8), 0.9, 0.65, -3.6, null, 0.19)
	OrganicFx.embers(host, at + Vector3(0, 0.1, 0), ICE, 12, 2.0, 0.7)


static func _comet(host: Node, spot: Vector3, delay: float, radius: float) -> void:
	_mark(host, spot, radius, Mark.TARGET, ICE, 0.3, delay - 0.35, 0.15, 1.8)
	_pop(host, spot + Vector3(0, 0.8, 0), "flakes", 1.3)
	var holder := Node3D.new()
	host.add_child(holder)
	# Esfera espiritual glacial gigante (referência Hira) surge pulsando no ar e despenca no alvo!
	var start := spot + Vector3(-1.4, 5.4, -1.2)
	holder.global_position = start
	holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var core: Node3D = PowerModels.attach_spirit_sphere(holder, "ice", 1.55, 3.6)
	if core == null:
		core = PowerModels.attach_ice_comet(holder, 1.22)
	if core == null:
		var ice := ice_material()
		core = _mesh(holder, ROCK, ice)
		core.scale = Vector3(1.25, 1.5, 1.25)
	_light(host, spot + Vector3(0, 1.4, 0), ICE, 2.8, radius + 2.5, delay)
	_shed(host, holder, SNOW)
	OrganicFx.trail(host, holder, "orb")
	var charge_t := delay * 0.45
	var plunge_t := maxf(delay - charge_t, 0.16)
	holder.scale = Vector3.ONE * 0.25
	var fall := holder.create_tween()
	fall.tween_property(holder, "scale", Vector3.ONE, charge_t).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fall.parallel().tween_property(holder, "global_position", spot + Vector3(-0.6, 4.4, -0.5), charge_t).set_ease(Tween.EASE_OUT)
	fall.tween_property(holder, "global_position", spot + Vector3(0, 0.55, 0), plunge_t).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(holder, "scale", Vector3(0.92, 1.18, 0.92), plunge_t).set_ease(Tween.EASE_IN)
	fall.tween_callback(func() -> void:
		holder.queue_free()
		EffekseerVfx.burst_cc0(host, "spark_04", spot, ICE, {
			"amount": 20, "lifetime": 0.5, "direction": Vector3.UP, "spread": 95.0, "speed_min": 3.5, "speed_max": 8.5, "scale": 0.45, "ground": true, "ground_offset": 0.4,
		})
		EffekseerVfx.burst_cc0(host, "smoke_01", spot, Color(0.75, 0.88, 1.0, 0.48), {
			"amount": 12, "lifetime": 0.6, "direction": Vector3.UP, "spread": 85.0, "speed_min": 1.6, "speed_max": 4.2, "scale": 0.8, "additive": false, "gravity": Vector3(0, 1.0, 0), "ground": true, "ground_offset": 0.3,
		})
		OrganicFx.slam(host, spot, radius, ICE, SNOW, SNOW, 1.5)
		_mark(host, spot, radius * 0.95, Mark.PATCH, Color(ICE, 0.85), 0.15, 1.6, 1.0)
		_mark(host, spot, radius * 0.8, Mark.CRACK, Color.WHITE, 0.1, 0.5, 0.7, 0.0)
		_burst(host, spot, "ice_burst", radius / 2.7)
		PowerModels.crater_burst(host, spot, radius * 0.78, GLACIER, ICE, 1.2)
		for i in 7:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 7.0)
			_crystals(host, spot + way * radius * 0.6, 0.85)
		OrganicFx.shards(host, spot + Vector3(0, 0.4, 0), Vector3.UP, SNOW, 18, 6.0, 1.2)
		OrganicFx.embers(host, spot, ICE, 26, 2.6, radius * 0.6)
		_light(host, spot + Vector3(0, 1.2, 0), ICE, 5.0, radius + 4.0, 0.5)
		impact_frame(host, spot, ICE, 1.0)
		_frost_nova(host, spot, radius)
		_shake(host, 0.9))


## Rastro de quem cai do céu: bolas de névoa (cor) ou de fogo (sem cor).
static func _shed(host: Node, node: Node3D, color := Color(0, 0, 0, 0), size := 0.55) -> void:
	var tween := node.create_tween().set_loops()
	tween.tween_callback(func() -> void:
		if color.a > 0.0:
			OrganicFx.dust(host, node.global_position, 2, 0.4, color, 0.5, 0.9)
		else:
			OrganicFx.fire(host, node.global_position, Vector3.UP, 2, 1.4, size, 0.8, 1.0))
	tween.tween_interval(0.018)


static func _beam(host: Node, peer: int, from: Vector3, aim: Vector3, reach: float, seconds: float) -> void:
	_beam_end(host, peer)
	var holder := Node3D.new()
	holder.name = "Beam%d" % peer
	host.add_child(holder)
	var a := from + aim * 0.55
	var b := from + aim * maxf(reach, 0.8)
	var parts: Array = [_tube(holder, a, b, 0.075, Color(1.5, 1.8, 2.0, 1.0), 13.0, 0.0),
			_tube(holder, a, b, 0.19, Color(0.45, 0.95, 1.5, 0.8), 8.0, 0.3),
			_tube(holder, a, b, 0.38, Color(0.2, 0.45, 1.0, 0.42), 4.0, 0.55)]
	for tip: Array in [[a, 0.2], [b, 0.34]]:
		var orb := SphereMesh.new()
		orb.radius = float(tip[1])
		orb.height = float(tip[1]) * 2.0
		var glow := _mesh(holder, orb, _additive(Color(0.7, 1.1, 1.7, 0.75)))
		glow.global_position = tip[0]
		var beat := glow.create_tween().set_loops()
		beat.tween_property(glow, "scale", Vector3.ONE * 1.35, 0.09)
		beat.tween_property(glow, "scale", Vector3.ONE * 0.85, 0.09)
	for part: MeshInstance3D in parts:      # abre rápido
		var wide := part.scale
		part.scale = Vector3(wide.x * 0.15, wide.y, wide.z * 0.15)
		part.create_tween().tween_property(part, "scale", wide, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop(host, a, "ice_hit", 0.8, aim)
	PowerModels.arcane_sigil_lens(holder, a + aim * 0.15, aim, 0.92, seconds, ICE, true)
	EffekseerVfx.burst_cc0(host, "spark_04", a, ICE, {
		"amount": 12, "lifetime": 0.35, "direction": aim, "spread": 35.0, "speed_min": 3.0, "speed_max": 7.0, "scale": 0.34, "gravity": Vector3.ZERO,
	})
	EffekseerVfx.burst_cc0(host, "magic_03", a, Color(0.7, 0.92, 1.0, 0.9), {
		"amount": 6, "lifetime": 0.3, "direction": aim, "spread": 25.0, "speed_min": 1.5, "speed_max": 4.0, "scale": 0.42, "gravity": Vector3.ZERO,
	})
	_light(holder, a.lerp(b, 0.5), ICE, 1.6, 4.0, seconds)
	_light(holder, b, ICE, 2.4, 3.0, seconds)
	var pulses := int(seconds / 0.16)
	for i in pulses:
		_later_on(holder, 0.16 * i, func() -> void:
			OrganicFx.sparks(host, b, -aim, ICE, 6, 5.0, 0.3)
			OrganicFx.embers(host, a.lerp(b, randf()), ICE, 3, 0.9, 0.5)
			if i % 2 == 0:
				_pop(host, b, "ice_hit", 0.9, -aim)
			if i % 3 == 0:
				_mark(host, Vector3(b.x, from.y - 1.1, b.z), 0.8, Mark.PATCH, ICE, 0.1, 0.4, 0.5))
	_later_on(holder, seconds, func() -> void:
		for part: MeshInstance3D in parts:
			_fade_tube(part, 0.0, 0.18)
		_pop(host, b, "ice_hit", 1.6))
	_later_on(holder, seconds + 0.25, holder.queue_free)


static func _beam_end(host: Node, peer: int) -> void:
	var old := host.get_node_or_null("Beam%d" % peer)
	if old != null:
		old.name = "BeamGone"
		old.queue_free()


static func _barrier(host: Node, player_path: NodePath, seconds: float) -> void:
	var player := host.get_node_or_null(player_path) as Node3D
	if player == null:
		return
	var here := player.global_position
	EffekseerVfx.attach_efk(player, "arcane_barrier", Vector3(0, 0.55, 0), 0.22, 1.0, Color(0.75, 0.9, 1.0, 1.0), seconds)
	EffekseerVfx.spinning_ring_cc0(host, "circle_05", here, Color(ARCANE, 0.85), 1.3, seconds, 1.8, player, 0.16)
	EffekseerVfx.spinning_ring_cc0(host, "star_07", here, Color(ICE, 0.8), 1.0, seconds, -2.5, player, 0.2)
	_dome(player, seconds)
	PowerModels.arcane_ward_orbit(player, seconds)
	_mark(player, here, 1.35, Mark.RUNE, Color(ARCANE, 0.85), 0.25, seconds - 0.6, 0.4, 1.4)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.98
	rim.outer_radius = 1.02
	var halo := _mesh(player, rim, _additive(Color(ICE, 0.65)), Vector3(0, 0.95, 0))
	var spin := halo.create_tween().set_loops(int(seconds / 1.2) + 1)
	spin.tween_property(halo, "rotation", Vector3(TAU, TAU, 0), 1.2).from(Vector3.ZERO)
	_later_on(halo, seconds, func() -> void:
		var spot := (halo.get_parent() as Node3D).global_position
		OrganicFx.shards(host, spot + Vector3(0, 1.0, 0), Vector3.UP, Color(0.75, 0.85, 1.0), 14, 3.5, 0.8)
		_pop(host, spot + Vector3(0, 0.9, 0), "ice_hit", 1.8)
		halo.queue_free())
	_burst(host, here, "ice_blink", 1.2)
	_light(player, here + Vector3(0, 1.2, 0), ARCANE, 2.0, 3.5, seconds)


## Cúpula lapidada em volta do herói.
static func _dome(player: Node3D, seconds: float) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.05
	ball.height = 2.15
	ball.radial_segments = 9
	ball.rings = 4
	var glass := ShaderMaterial.new()
	glass.shader = DOME
	glass.set_shader_parameter("color", Color(0.5, 0.72, 1.0))
	var dome := _mesh(player, ball, glass, Vector3(0, 0.95, 0))
	dome.scale = Vector3.ONE * 0.2
	var tween := dome.create_tween()
	tween.tween_property(dome, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(dome, "rotation:y", 0.8 * seconds, seconds)
	tween.tween_method(func(v: float) -> void: glass.set_shader_parameter("power", v), 1.0, 0.0, 0.15)
	tween.tween_callback(dome.queue_free)


static func _leap_start(host: Node, data: Dictionary) -> void:
	var at: Vector3 = data["at"]
	var travel: Vector3 = data["travel"]
	var power: Dictionary = data["power"]
	var land := at + travel
	var delay := float(power["delay"])
	_mark(host, land, float(power["radius"]), Mark.TARGET, GOLD, 0.2, delay - 0.3, 0.15, 3.0)
	var takeoff := float((power["move"] as Dictionary)["at"])
	_after(host, takeoff, func() -> void:
		OrganicFx.dust(host, at, 10, 0.9, DIRT, 2.6)
		OrganicFx.dust(host, at, 6, 0.6, DIRT, 2.0, 0.7)
		var player := host.get_node_or_null(data["player"]) as Node3D
		if player != null:
			OrganicFx.trail(host, player, "ember_lunge", Vector3(0, 0.9, 0)))


static func _whirl(host: Node, data: Dictionary) -> void:
	var player := host.get_node_or_null(data["player"]) as Node3D
	if player == null:
		return
	var here := player.global_position
	var index := int(data["index"])
	var yaw := index * 1.9
	EffekseerVfx.play_efk(host, "slash_arc_2", here, clampf(float(data["radius"]) * 0.11, 0.22, 0.36), yaw, 0.0, 1.55, 0.75, STEEL)
	EffekseerVfx.spinning_ring_cc0(host, "slash_01", here, Color(STEEL, 0.82), float(data["radius"]) * 0.86, 0.28, 13.0 if index % 2 == 0 else -13.0, player, 0.82, yaw)
	EffekseerVfx.burst_cc0(host, "spark_01", here + Vector3(0, 0.8, 0), GOLD, {
		"amount": 8, "lifetime": 0.28, "direction": Vector3.UP, "spread": 120.0, "speed_min": 3.0, "speed_max": 6.5, "scale": 0.26,
	})
	OrganicFx.swing(host, here, yaw, float(data["radius"]), "guardian_spin", index % 2 == 1)
	PowerModels.crescent_slash(host, here, yaw, float(data["radius"]), Color(0.42, 0.66, 1.0, 0.3), Color(0.86, 0.95, 1.0, 0.95), index % 2 == 1, 0.16, 0.24)
	OrganicFx.swing(host, here + Vector3(0, 0.25, 0), yaw + PI, float(data["radius"]) * 0.75, "guardian_spin", index % 2 == 1)
	OrganicFx.dust(host, here, 5, 1.6, DIRT, 2.8)
	for i in 5:
		var way := Vector3.RIGHT.rotated(Vector3.UP, yaw + TAU * i / 5.0)
		OrganicFx.sparks(host, here + way * 1.5 + Vector3(0, 0.8, 0), way.rotated(Vector3.UP, 1.4), GOLD, 3, 6.0, 0.8)
	_light(host, here + Vector3(0, 1.0, 0), STEEL, 1.6, 4.0, 0.2)
	_shake(host, 0.18)


static func _charge(host: Node, data: Dictionary) -> void:
	var player := host.get_node_or_null(data["player"]) as Node3D
	if player == null:
		return
	var aim: Vector3 = data["aim"]
	var move: Dictionary = (data["power"] as Dictionary)["move"]
	EffekseerVfx.spinning_ring_cc0(host, "circle_05", player.global_position, Color(GOLD, 0.82), 1.15, float(move["time"]) + 0.2, 3.5, player, 0.16)
	OrganicFx.trail(host, player, "lunge", Vector3(0, 0.1, 0))
	OrganicFx.trail(host, player, "ember_lunge", Vector3(0, 1.0, 0))
	# a frente de energia vai junto com o escudo
	_shield_wall(player, aim, float(move["time"]))
	PowerModels.aegis_charge(player, aim, float(move["time"]))
	for i in 6:
		_later_on(player, float(move["time"]) * i / 6.0, func() -> void:
				OrganicFx.dust(host, player.global_position, 4, 0.5, DIRT, 2.2)
				OrganicFx.sparks(host, player.global_position + aim * 0.8 + Vector3(0, 0.9, 0), aim, GOLD, 4, 7.0, 0.5))
	_later_on(player, float(move["time"]), func() -> void:
			OrganicFx.slam(host, player.global_position + aim * 0.8, 1.4, GOLD, STONE, DIRT, 0.7)
			_shake(host, 0.3))


static func _might(host: Node, player_path: NodePath, seconds: float) -> void:
	var player := host.get_node_or_null(player_path) as Node3D
	if player == null:
		return
	_mark(player, player.global_position, 0.95, Mark.RUNE, Color(WAR, 0.8), 0.3, seconds - 0.8, 0.5, 2.4)
	PowerModels.war_crest_buff(player, seconds)
	var flames := int(seconds / 0.3)
	for i in flames:
		_later_on(player, 0.3 * i, func() -> void:
				OrganicFx.embers(host, player.global_position + Vector3(0, 0.2, 0), WAR, 4, 1.8, 0.45))


static func _rain(host: Node, data: Dictionary) -> void:
	var power: Dictionary = data["power"]
	var spot: Vector3 = data["spot"]
	var radius := float(power["radius"])
	var delay := float(power["delay"])
	var duration := float(power["duration"])
	_mark(host, spot, radius, Mark.TARGET, LEAF, 0.3, delay + duration - 0.4, 0.3, 1.2)
	_mark(host, data["at"], 1.0, Mark.RUNE, LEAF, 0.25, delay - 0.2, 0.25, 2.0)
	_after(host, maxf(delay - 0.15, 0.05), func() -> void:
		EffekseerVfx.area_rain_cc0(host, spot, radius, duration, Color(0.85, 1.0, 0.65, 0.9), "trace_01")
		EffekseerVfx.spinning_ring_cc0(host, "circle_05", spot, Color(LEAF, 0.75), radius * 0.95, duration, 1.5, null, 0.16))
	# a saraivada que sobe
	for i in 5:
		var from := (data["at"] as Vector3) + Vector3(randf_range(-0.2, 0.2), 1.6, randf_range(-0.2, 0.2))
		_after(host, 0.32 + i * 0.03, func() -> void:
			_shoot(host, from, from + (data["aim"] as Vector3) * 2.5 + Vector3(0, 6.0, 0), 26.0, "arrow", Color(0, 0, 0, 0)))
	var count := int(duration * 34.0)
	for i in count:
		var fall := delay - 0.2 + duration * i / float(count)
		_after(host, fall, func() -> void: _falling_arrow(host, spot, radius))
	for i in int(power["ticks"]):
		_after(host, delay + duration * i / float(power["ticks"]), func() -> void:
			OrganicFx.shockwave(host, spot, radius * 0.9, Color(0.85, 1.0, 0.6, 0.7), {"time": 0.3, "scorch": 0.0, "thickness": 0.07})
			_light(host, spot + Vector3(0, 1.0, 0), LEAF, 1.4, radius + 2.0, 0.2))


static func _falling_arrow(host: Node, spot: Vector3, radius: float) -> void:
	var angle := randf() * TAU
	var land := spot + Vector3(cos(angle), 0, sin(angle)) * sqrt(randf()) * radius
	land = WorldTerrain.snap(land)
	var way := Vector3(0.18, -1.0, 0.1).normalized()
	var arrow := _arrow(host, 1.15, Color(LEAF, 0.3), Color("#8fd648"))
	_aim(arrow, land - way * 7.0, way)
	OrganicFx.trail(host, arrow, "rain_arrow")
	var tween := arrow.create_tween()
	tween.tween_property(arrow, "global_position", land - way * 0.42, 0.2)
	tween.tween_callback(func() -> void:
		OrganicFx.dust(host, land, 2, 0.25, DIRT, 1.2, 0.7)
		OrganicFx.sparks(host, land + Vector3(0, 0.1, 0), Vector3.UP, LEAF, 4, 4.5, 0.6))
	var stuck := arrow.rotation
	for k in 4:      # crava e treme
		tween.tween_property(arrow, "rotation", stuck + Vector3(0.0, 0.0, 0.0) + Vector3(0.13, 0.0, 0.05) * (1.0 - k * 0.25) * (1.0 if k % 2 == 0 else -1.0), 0.035)
	tween.tween_property(arrow, "rotation", stuck, 0.04)
	tween.tween_interval(0.7)
	tween.tween_property(arrow, "scale", Vector3.ZERO, 0.25)
	tween.tween_callback(arrow.queue_free)


## Flecha que voa em linha reta até o alvo, com rastro e faísca no fim.
static func _shoot(host: Node, from: Vector3, to: Vector3, speed: float, trail: String, glow: Color, size := 1.0) -> Node3D:
	var arrow := _arrow(host, size, Color(glow, 0.4) if glow.a > 0.0 else glow)
	_aim(arrow, from, to - from)
	OrganicFx.trail(host, arrow, trail)
	var dir_norm := (to - from).normalized() if from.distance_squared_to(to) > 0.0001 else Vector3.FORWARD
	var trail_col := glow if glow.a > 0.0 else Color(0.95, 0.98, 0.85, 0.85)
	EffekseerVfx.trail_cc0(arrow, "trace_01", trail_col, {
		"amount": 12, "lifetime": 0.18, "scale": 0.22 * size, "offset": Vector3(0, 0, 0.25),
	})
	EffekseerVfx.burst_cc0(host, "spark_01", from, trail_col, {
		"amount": 6, "lifetime": 0.22, "direction": dir_norm, "spread": 18.0, "speed_min": 4.0, "speed_max": 8.0, "scale": 0.26, "gravity": Vector3.ZERO,
	})
	var tween := arrow.create_tween()
	tween.tween_property(arrow, "global_position", to, maxf(from.distance_to(to) / speed, 0.05))
	tween.tween_callback(func() -> void:
		EffekseerVfx.burst_cc0(host, "dirt_01", to, Color(0.86, 0.78, 0.64, 0.8), {
			"amount": 8, "lifetime": 0.32, "direction": -dir_norm + Vector3.UP * 0.4, "spread": 55.0,
			"speed_min": 2.0, "speed_max": 4.8, "scale": 0.32, "additive": false,
		})
		EffekseerVfx.burst_cc0(host, "magic_03", to, glow if glow.a > 0.0 else GOLD, {
			"amount": 6, "lifetime": 0.28, "direction": -dir_norm, "spread": 65.0, "speed_min": 2.0, "speed_max": 5.5, "scale": 0.34,
		})
		OrganicFx.sparks(host, to, (from - to).normalized(), Color(1.0, 0.9, 0.6), 7, 5.0, 0.5)
		_pop(host, to, "arrow_hit", 1.0, to - from)
		arrow.queue_free())
	return arrow


static func _pierce(host: Node, from: Vector3, aim: Vector3, reach: float) -> void:
	var to := from + aim * maxf(reach, 1.0)
	var time := maxf(reach / 42.0, 0.06)
	var lance := PowerModels.spawn_pierce_lance(host, 1.38)
	if lance != null:
		_aim(lance, from + aim * 0.5, to - from)
		OrganicFx.trail(host, lance, "tower_arrow")
		var fly := lance.create_tween().set_parallel(true)
		fly.tween_property(lance, "global_position", to, time)
		fly.tween_property(lance, "rotation:z", TAU * 2.5, time).as_relative()
		fly.chain().tween_callback(func() -> void:
			OrganicFx.sparks(host, to, -aim, GOLD, 16, 8.0, 0.5)
			_pop(host, to, "arrow_hit", 1.3, aim)
			lance.queue_free())
	else:
		_shoot(host, from + aim * 0.5, to, 42.0, "tower_arrow", GOLD, 1.7)
	PowerModels.arcane_sigil_lens(host, from + aim * 0.7, aim, 0.92, 0.36, GOLD, true)
	EffekseerVfx.burst_cc0(host, "spark_01", from + aim * 0.6, GOLD, {
		"amount": 16, "lifetime": 0.35, "direction": aim, "spread": 20.0, "speed_min": 6.0, "speed_max": 13.0, "scale": 0.38, "gravity": Vector3.ZERO,
	})
	var core := _tube(host, from + aim * 0.5, to, 0.08, Color(1.0, 0.95, 0.75, 0.9), 16.0, 0.1)
	var wake := _tube(host, from + aim * 0.5, to, 0.28, Color(GOLD, 0.6), 9.0, 0.55)
	_fade_tube(core, time, 0.22)
	_fade_tube(wake, time, 0.35)
	# anéis de choque ao longo do caminho
	var steps := int(reach / 2.2)
	for i in steps:
		var point := from + aim * (2.2 * (i + 1))
		_after(host, time * (i + 1) / float(steps + 1), func() -> void:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.3
			ring.outer_radius = 0.36
			var node := _mesh(host, ring, _additive(Color(1.0, 0.9, 0.55, 0.8)))
			node.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, aim)), point)
			var grow := node.create_tween().set_parallel()
			grow.tween_property(node, "scale", Vector3.ONE * 2.6, 0.28).set_ease(Tween.EASE_OUT)
			grow.tween_property(node, "transparency", 1.0, 0.28)
			grow.chain().tween_callback(node.queue_free)
			OrganicFx.dust(host, Vector3(point.x, from.y - 1.15, point.z), 3, 0.5, DIRT, 2.0))
	_light(host, from, GOLD, 3.0, 4.0, 0.3)
	impact_frame(host, from, GOLD, 0.6)
	_shake(host, 0.5)


static func _blast_fly(host: Node, data: Dictionary) -> void:
	var from: Vector3 = data["at"]
	var spot: Vector3 = data["spot"]
	var flight := float(data["flight"])
	var radius := float(data["radius"])
	var arrow := PowerModels.spawn_blast_arrow(host, 1.55, Color(1.0, 0.52, 0.12, 0.95), Color(1.0, 0.96, 0.68, 1.0))
	if arrow == null:
		arrow = _arrow(host, 1.3, Color(FIRE, 0.7))
	_aim(arrow, from, spot - from)
	OrganicFx.trail(host, arrow, "tower_arrow")
	_shed(host, arrow, Color(0, 0, 0, 0), 0.22)
	var last := [from]
	var tween := arrow.create_tween()
	tween.tween_method(func(t: float) -> void:
		var next: Vector3 = from.lerp(spot, t) + Vector3(0, 2.6 * 4.0 * t * (1.0 - t), 0)
		_aim(arrow, next, next - (last[0] as Vector3))
		last[0] = next
		if randf() < 0.6:
			OrganicFx.embers(host, next, FIRE, 2, 0.5, 0.2), 0.0, 1.0, flight)
	tween.tween_callback(func() -> void:
		arrow.queue_free()
		_burst(host, spot, "fire_burst", radius / 2.8)
		PowerModels.crater_burst(host, spot, radius * 0.82, Color("#3d322b"), FIRE, 1.6)
		PowerModels.magma_fang_ring(host, spot, radius * 0.72, 6, 1.35, 0.82)
		FlameBed.area(host, spot, radius * 0.8, 2.2, 0.8)
		OrganicFx.slam(host, spot, radius, FIRE, STONE, Color("#5a4a40"), 1.3)
		_mark(host, spot, radius, Mark.CRACK, FIRE, 0.1, 1.6, 0.8, 0.0)
		_mark(host, spot, radius * 0.85, Mark.PATCH, Color(FIRE, 0.75), 0.2, 1.7, 0.6)
		OrganicFx.sparks(host, spot + Vector3(0, 0.4, 0), Vector3.UP, FIRE, 28, 8.0, 0.3)
		for i in 3:
			_after(host, 0.6 * (i + 1), func() -> void:
				OrganicFx.embers(host, spot, FIRE, 22, 2.4, radius * 0.6)
				_light(host, spot + Vector3(0, 0.8, 0), FIRE, 1.8, radius + 2.0, 0.45))
		_light(host, spot + Vector3(0, 1.2, 0), FIRE, 5.0, radius + 4.0, 0.55)
		impact_frame(host, spot, FIRE, 1.1)
		_fire_column(host, spot, radius)
		_shake(host, 0.85))
