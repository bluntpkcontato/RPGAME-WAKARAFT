extends Node3D
## Marco de viagem rápida: cristal flutuando entre dois chifres de pedra, sobre uma roda de lajes.
## Nenhuma peça aqui guarda estado; quem descobre e viaja é o fast_travel.gd.

const Craft = preload("res://scripts/world/village_craft.gd")
const SnowKit = preload("res://scripts/world/snow_kit.gd")
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
const FastTravel = preload("res://scripts/game/fast_travel.gd")
const CRYSTAL = preload("res://shaders/travel_crystal.gdshader")
const INLAY = preload("res://shaders/waystone_inlay.gdshader")
const TONES := ["#6d7a7e", "#7b8788", "#606d73", "#869090"]
const RADIUS := 1.75
const TOP := 0.13          # altura do piso de lajes
const FLOAT_Y := 1.78      # centro do cristal
const FACING := PI * 0.25  # os chifres abrem de frente para a câmera

static var _crystal_material: ShaderMaterial
static var _inlay_material: ShaderMaterial
static var _crystal_meshes := {}

var point_id := ""
var _rng := RandomNumberGenerator.new()
var _model: Node3D
var _crystal: Node3D
var _shards: Node3D
var _light: OmniLight3D
var _time := 0.0


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("travel_" + point_id)
	add_to_group("night_lights")
	_rng.seed = hash(point_id)
	_time = _rng.randf() * TAU
	_model = Craft.node(self, Vector3(0, _lift(), 0))
	var stones := Craft.node(_model, Vector3.ZERO, FACING)
	_build_floor(stones)
	for side: float in [-1.0, 1.0]:
		_build_horn(stones, side)
	_build_pedestal(stones)
	_build_rubble(stones)
	Craft.bake(stones)
	_build_inlay()
	_build_crystal()
	_build_collision()
	_build_light()
	_build_label()


## Em terreno inclinado a roda sobe até a borda alta; a fundação cobre o lado baixo.
func _lift() -> float:
	var highest := 0.0
	for i in 8:
		var at := global_position + Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0)) * RADIUS
		highest = maxf(highest, WorldTerrain.height_at(at.x, at.z) - global_position.y)
	return minf(highest, 0.3)


func _stone(hex := "") -> Material:
	var tone: String = hex if not hex.is_empty() else TONES[_rng.randi() % TONES.size()]
	return SnowKit.mat(tone) if point_id == "snow" else Craft.mat("stone", tone)


func _build_floor(root: Node3D) -> void:
	Craft.lathe(root, _stone("#535f65"), [Vector2(0.0, -0.8), Vector2(RADIUS - 0.08, -0.8), Vector2(RADIUS - 0.12, 0.03), Vector2(1.3, TOP - 0.02), Vector2(0.0, TOP)], Vector3.ZERO, 24)
	var count := 15
	for i in count:
		var a := TAU * i / count
		var size := Vector3(TAU * 1.52 / count - 0.05, 0.3, 0.46 + _rng.randf_range(-0.05, 0.07))
		Craft.block(root, _stone(), size, Vector3(sin(a) * 1.52, TOP - 0.15 + _rng.randf_range(-0.02, 0.035), cos(a) * 1.52), Vector3(_rng.randf_range(-2, 2), rad_to_deg(a) + _rng.randf_range(-3, 3), 0), 0.05)


## Aduelas empilhadas num arco que se fecha em volta do cristal e afina até a ponta.
func _build_horn(root: Node3D, side: float) -> void:
	var steps := 7
	var tallest := 1.0 if side > 0.0 else 0.93
	for i in steps:
		var u := float(i) / (steps - 1)
		var a := lerpf(-0.95, 1.12, u) * tallest
		var at := Vector3(side * cos(a) * 1.2, 1.5 + sin(a) * 1.42, 0)
		var thick := lerpf(0.58, 0.24, u)
		var turn := side * (rad_to_deg(a) + _rng.randf_range(-3.0, 3.0))
		Craft.block(root, _stone(), Vector3(thick, 0.47, thick * 1.12), at, Vector3(0, _rng.randf_range(-5, 5), turn), 0.06)
		if i in [1, 3, 5]:   # runas nas duas faces
			for face: float in [-1.0, 1.0]:
				Craft.block(root, Craft.mat("glow", "#62dcea", 1.1), Vector3(0.13, 0.13, 0.05) * lerpf(1.15, 0.8, u), at + Vector3(0, 0, face * thick * 0.565), Vector3(0, 0, turn + 45.0), 0.01)
	var tip := lerpf(-0.95, 1.36, 1.0) * tallest
	var cap := Craft.lathe(root, _stone(), [Vector2(0.0, -0.16), Vector2(0.13, -0.16), Vector2(0.1, 0.04), Vector2(0.0, 0.3)], Vector3(side * cos(tip) * 1.2, 1.5 + sin(tip) * 1.42, 0), 5)
	cap.rotation.z = side * tip
	Craft.block(root, _stone("#59666b"), Vector3(0.78, 0.42, 0.86), Vector3(side * 0.84, TOP + 0.14, 0), Vector3(0, _rng.randf_range(-4, 4), 0), 0.07)


func _build_pedestal(root: Node3D) -> void:
	Craft.lathe(root, _stone("#717e82"), [Vector2(0.0, TOP), Vector2(0.52, TOP), Vector2(0.5, 0.26), Vector2(0.34, 0.36), Vector2(0.3, 0.56), Vector2(0.46, 0.68), Vector2(0.46, 0.78), Vector2(0.36, 0.78), Vector2(0.0, 0.7)], Vector3.ZERO, 8)
	Craft.lathe(root, Craft.mat("glow", "#62dcea", 1.1), [Vector2(0.0, 0.7), Vector2(0.33, 0.72), Vector2(0.33, 0.755), Vector2(0.0, 0.765)], Vector3.ZERO, 8)


func _build_rubble(root: Node3D) -> void:
	for i in 5:
		var a := 0.6 + i * 1.31 + _rng.randf_range(-0.2, 0.2)
		var size := _rng.randf_range(0.16, 0.32)
		Craft.block(root, _stone(), Vector3(size * 1.3, size, size), Vector3(sin(a) * 1.95, 0.02, cos(a) * 1.95), Vector3(_rng.randf_range(-18, 18), _rng.randf() * 360.0, _rng.randf_range(-18, 18)), 0.05)
	if point_id == "snow":
		return
	for i in 9:   # musgo entre as lajes e no pé dos chifres
		var a := _rng.randf() * TAU
		var r := 1.3 if i < 6 else 1.72
		Craft.ball(root, Craft.mat("paint", ["#58753f", "#6a8748"][i % 2]), Vector3(sin(a) * r, TOP, cos(a) * r), 0.15, Vector3(_rng.randf_range(0.8, 1.5), 0.3, _rng.randf_range(0.7, 1.2)))


func _build_inlay() -> void:
	if _inlay_material == null:
		_inlay_material = ShaderMaterial.new()
		_inlay_material.shader = INLAY
		_inlay_material.set_shader_parameter("charge", 1.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.75, 2.75)
	var disc := MeshInstance3D.new()
	disc.mesh = plane
	disc.material_override = _inlay_material
	disc.position.y = TOP + 0.02
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(disc)


func _build_crystal() -> void:
	_crystal = Craft.node(_model, Vector3(0, FLOAT_Y, 0))
	_gem(_crystal, 0.4, 0.86, 0.68)
	_shards = Craft.node(_model, Vector3(0, FLOAT_Y, 0))
	for i in 3:
		var a := TAU * i / 3.0
		var shard := _gem(_shards, 0.075, 0.2, 0.17)
		shard.position = Vector3(cos(a) * 0.62, [-0.34, 0.16, 0.48][i], sin(a) * 0.62)
		shard.rotation = Vector3(0.25, a, 0.2)


func _gem(root: Node3D, radius: float, up: float, down: float) -> MeshInstance3D:
	if _crystal_material == null:
		_crystal_material = ShaderMaterial.new()
		_crystal_material.shader = CRYSTAL
	var gem := MeshInstance3D.new()
	gem.mesh = _gem_mesh(radius, up, down)
	gem.material_override = _crystal_material
	root.add_child(gem)
	return gem


## Prisma de seis lados com duas pontas, cada faceta plana e com o seu tom.
static func _gem_mesh(radius: float, up: float, down: float) -> ArrayMesh:
	var key := "%.3f|%.3f|%.3f" % [radius, up, down]
	if _crystal_meshes.has(key):
		return _crystal_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tones := [0.35, 0.8, 0.5, 0.95, 0.25, 0.65]
	var high: Array[Vector3] = []
	var low: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		var out := Vector3(cos(a), 0, sin(a)) * radius
		high.append(out + Vector3.UP * up * (0.3 + 0.08 * (i % 2)))
		low.append(out * 0.86 - Vector3.UP * down * (0.22 + 0.1 * (i % 3) * 0.5))
	for i in 6:
		var j := (i + 1) % 6
		var tone: float = tones[i]
		_facet(st, [Vector3.UP * up, high[i], high[j]], minf(tone + 0.2, 1.0), -1)
		_facet(st, [high[i], low[i], low[j]], tone, 1)
		_facet(st, [high[i], low[j], high[j]], tone, 2)
		_facet(st, [Vector3.DOWN * down, low[j], low[i]], tone * 0.6, -1)
	var mesh := st.commit()
	_crystal_meshes[key] = mesh
	return mesh


## `hidden` é o vértice oposto à diagonal do quadrado, que não deve virar aresta (-1: nenhum).
static func _facet(st: SurfaceTool, points: Array, tone: float, hidden: int) -> void:
	var normal: Vector3 = ((points[1] - points[0]) as Vector3).cross(points[2] - points[0]).normalized()
	var order := [0, 1, 2]
	if normal.dot(points[0] + points[1] + points[2]) < 0.0:
		normal = -normal
	else:
		order = [0, 2, 1]   # no Godot a frente é horária
	for k: int in order:
		var far := Vector3.ZERO
		far[k] = 1.0
		if hidden >= 0:
			far[hidden] = 1.0
		st.set_color(Color(tone, far.x, far.y, far.z))
		st.set_normal(normal)
		st.add_vertex(points[k])


## Rampa baixa em volta das lajes (sobe-se andando) e um miolo que segura o corpo.
func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var ramp := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for i in 16:
		var out := Vector3(cos(TAU * i / 16.0), 0, sin(TAU * i / 16.0))
		points.append(out * (RADIUS + 0.45) + Vector3.DOWN * 0.15)
		points.append(out * (RADIUS - 0.1) + Vector3.UP * TOP)
	ramp.points = points
	var ramp_node := CollisionShape3D.new()
	ramp_node.shape = ramp
	body.add_child(ramp_node)
	var core := CylinderShape3D.new()
	core.radius = 0.5
	core.height = 2.6
	var core_node := CollisionShape3D.new()
	core_node.shape = core
	core_node.position.y = 1.3
	body.add_child(core_node)
	for side: float in [-1.0, 1.0]:
		var horn := BoxShape3D.new()
		horn.size = Vector3(0.8, 2.6, 0.7)
		var horn_node := CollisionShape3D.new()
		horn_node.shape = horn
		horn_node.position = Basis(Vector3.UP, FACING) * Vector3(side * 0.95, 1.3, 0)
		horn_node.rotation.y = FACING
		body.add_child(horn_node)
	_model.add_child(body)


func _build_light() -> void:
	_light = OmniLight3D.new()
	_light.light_color = Color("#5fdcf0")
	_light.light_energy = 0.9
	_light.omni_range = 6.5
	_light.omni_attenuation = 1.4
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 38.0
	_light.distance_fade_length = 14.0
	_light.position.y = FLOAT_Y
	_model.add_child(_light)


func set_night(amount: float) -> void:
	_light.light_energy = lerpf(0.9, 2.6, clampf(amount * 1.5, 0.0, 1.0))


func _build_label() -> void:
	var label := Label3D.new()
	label.text = "Marco de Viagem / Waystone\n" + str(FastTravel.POINTS[point_id]["name"])
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 30
	label.pixel_size = 0.011
	label.outline_size = 10
	label.modulate = Color("#e3f4f2")
	label.visibility_range_end = 45.0
	label.position.y = 3.75
	_model.add_child(label)


func _process(delta: float) -> void:
	_time += delta
	if VisualSleep.can_sleep(self):
		return
	_crystal.rotation.y = _time * 0.55
	_crystal.position.y = FLOAT_Y + sin(_time * 1.5) * 0.09
	_shards.rotation.y = -_time * 0.8
	_shards.position.y = FLOAT_Y + sin(_time * 1.5 - 0.7) * 0.12


func distance_to(at: Vector3) -> float:
	return Vector2(at.x - global_position.x, at.z - global_position.z).length()

func interaction_radius() -> float:
	return 2.8

func interaction_info(_player: Node) -> Dictionary:
	return {"kind": "fast_travel", "priority": 3, "hold": 0.4, "text": "Ativar / Viajar · %s" % FastTravel.POINTS[point_id]["name"], "ok": true}

@rpc("any_peer", "call_local", "reliable")
func request_use() -> void:
	if multiplayer.is_server():
		get_tree().get_first_node_in_group("fast_travel").call("activate", point_id, maxi(multiplayer.get_remote_sender_id(), 1))
