extends MultiMeshInstance3D
## Fogo 3D que dura: muralha, anel, manto, chão em chamas e sopros. Um só desenho por fogo,
## animado na placa de vídeo (shaders/flame_bed.gdshader). Cada pé de chama fica no relevo.

const SHADER := preload("res://shaders/flame_bed.gdshader")
const FLAME := preload("res://vfx/meshes/flame.res")
const PUFF := preload("res://vfx/meshes/fireball.res")

var _material: ShaderMaterial
var _clock := 0.0
var _jet := false


static func _new_bed(parent: Node, mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var bed: MultiMeshInstance3D = load("res://scripts/combat/flame_bed.gd").new()
	bed.add_to_group("pixel_fx")
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	bed.multimesh = many
	bed._material = ShaderMaterial.new()
	bed._material.shader = SHADER
	bed._material.render_priority = 1      # por cima das marcas e ondas do chão
	bed.material_override = bed._material
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bed.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(bed)
	return bed


## Chamas nos pontos dados (relativos a `at`); alturas em metros.
static func bed(parent: Node, at: Vector3, feet: PackedVector3Array, height: float, seconds: float, open := 0.25, close := 0.45) -> MultiMeshInstance3D:
	if parent == null or not parent.is_inside_tree() or feet.is_empty():
		return null
	var fire := _new_bed(parent, FLAME, feet.size())
	fire.global_position = at
	var box := AABB(feet[0], Vector3.ZERO)
	for i in feet.size():
		var tall := height * randf_range(0.55, 1.15)
		fire.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, feet[i] - Vector3(0, 0.06, 0)))
		fire.multimesh.set_instance_custom_data(i, Color(randf(), randf_range(1.3, 2.3), tall, tall * randf_range(0.8, 1.2)))
		box = box.expand(feet[i])
	fire.custom_aabb = box.grow(height * 2.0)
	fire._burn(open, maxf(seconds - open - close, 0.02), close)
	return fire


func _burn(open: float, hold: float, close: float) -> void:
	var set_power := func(v: float) -> void: _material.set_shader_parameter("power", v)
	var tween := create_tween()
	tween.tween_method(set_power, 0.0, 1.0, open).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(hold)
	tween.tween_method(set_power, 1.0, 0.0, close).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


## Altura do chão no ponto; numa plataforma ou escada vale a altura do próprio golpe.
static func on_ground(p: Vector3) -> Vector3:
	var ground := WorldTerrain.height_at(p.x, p.z)
	return Vector3(p.x, ground + 0.05 if absf(ground - p.y) < 1.5 else p.y, p.z)


## Área em chamas, mais cheia na borda para mostrar até onde queima.
static func area(host: Node, at: Vector3, radius: float, seconds: float, height := 1.0) -> MultiMeshInstance3D:
	var feet := PackedVector3Array()
	var count := clampi(int(radius * radius * 7.0), 14, 90)
	for i in count:
		var rim := i < count * 0.45
		var angle := TAU * i / (count * 0.45) + randf_range(-0.12, 0.12) if rim else randf() * TAU
		var out := radius * (randf_range(0.86, 1.0) if rim else sqrt(randf()) * 0.8)
		feet.append(on_ground(at + Vector3(cos(angle), 0, sin(angle)) * out) - at)
	return bed(host, at, feet, height, seconds, 0.3, 0.5)


static func line(host: Node, a: Vector3, b: Vector3, seconds: float, height := 1.9) -> MultiMeshInstance3D:
	var feet := PackedVector3Array()
	var side := (b - a).cross(Vector3.UP).normalized()
	var count := clampi(int(a.distance_to(b) * 15.0), 16, 120)
	for i in count:
		var t := (i + randf()) / count
		feet.append(on_ground(a.lerp(b, t) + side * randf_range(-0.38, 0.38)) - a)
	return bed(host, a, feet, height, seconds, 0.3, 0.5)


## Coroa de chamas. Com `grow_from` > 0 ela abre desse raio até o final em `seconds`.
static func ring(parent: Node, at: Vector3, radius: float, seconds: float, height := 1.0, grow_from := 0.0) -> MultiMeshInstance3D:
	var feet := PackedVector3Array()
	var count := clampi(int(radius * 20.0), 18, 110)
	var ways := PackedVector3Array()
	for i in count:
		var angle := TAU * (i + randf_range(-0.3, 0.3)) / count
		var way := Vector3(cos(angle), 0, sin(angle)) * randf_range(0.92, 1.04)
		ways.append(way)
		feet.append(way * radius)
	var fire := bed(parent, at, feet, height, seconds, minf(0.14, seconds * 0.3), minf(0.35, seconds * 0.5))
	if fire == null or grow_from <= 0.0:
		return fire
	var many := fire.multimesh
	var open := func(r: float) -> void:
		for i in ways.size():
			many.set_instance_transform(i, Transform3D(Basis.IDENTITY, on_ground(at + ways[i] * r) - at))
	open.call(grow_from)
	fire.create_tween().tween_method(open, grow_from, radius, seconds * 0.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return fire


## Jato de bolas de fogo de `from` na direção -Z do nó; quem chama pode mirar de novo a cada quadro.
static func jet(host: Node, from: Vector3, way: Vector3, reach: float, arc: float, seconds: float, count := 70, fat := 1.0) -> MultiMeshInstance3D:
	if host == null or not host.is_inside_tree():
		return null
	var fire := _new_bed(host, PUFF, count)
	for i in count:
		var side := randf_range(-0.5, 0.5) * arc
		var path := Vector3(0, 0, -1).rotated(Vector3.UP, side) * reach * randf_range(0.72, 1.05)
		path.y = randf_range(-0.12, 0.16) * reach * 0.5
		fire.multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		fire.multimesh.set_instance_color(i, Color(path.x, path.y, path.z))
		fire.multimesh.set_instance_custom_data(i, Color(randf(), randf_range(1.9, 2.7), 1.0, randf_range(0.55, 1.05) * fat))
	fire.custom_aabb = AABB(Vector3.ONE * -reach * 1.3, Vector3.ONE * reach * 2.6)
	fire._material.set_shader_parameter("jet", true)
	fire._material.set_shader_parameter("stop", seconds)
	fire._jet = true
	fire.aim(from, way)
	fire.create_tween().tween_callback(fire.queue_free).set_delay(seconds + 0.55)
	return fire


func aim(from: Vector3, way: Vector3) -> void:
	if way.length_squared() > 0.0001:
		look_at_from_position(from, from + way, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)


func _process(delta: float) -> void:
	if _jet:
		_clock += delta
		_material.set_shader_parameter("clock", _clock)
