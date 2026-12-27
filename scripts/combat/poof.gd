extends Node3D
## Nuvem de fumaça que aparece de uma vez, encobre o que está dentro e se abre (montar, descer,
## pet que chega ou some). Só visual: cada máquina cria a sua.

const SHADER := preload("res://shaders/poof.gdshader")
const LIFE := 0.85
static var _mesh: SphereMesh
static var _mat: ShaderMaterial

var _balls: Array[Dictionary] = []
var _age := 0.0


## size = altura aproximada da nuvem, em metros.
static func puff(parent: Node, at: Vector3, color: Color, size: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var cloud: Node3D = load("res://scripts/combat/poof.gd").new()
	parent.add_child(cloud)
	cloud.global_position = at
	cloud.call("_fill", color, size)


func _fill(color: Color, size: float) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _mesh == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		_mat.render_priority = 3
		_mesh = SphereMesh.new()
		_mesh.radius = 1.0
		_mesh.height = 2.0
		_mesh.radial_segments = 20
		_mesh.rings = 10
		_mesh.material = _mat
	for i in 18:
		var ball := MeshInstance3D.new()
		ball.mesh = _mesh
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var turn := TAU * i / 18.0 * 5.0 + randf() * 0.5
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var high := (i + 0.5) / 18.0
		var from := out * size * randf_range(0.12, 0.36) + Vector3(0, high * size * 0.85, 0)
		ball.set_instance_shader_parameter("puff_color", color.lerp(Color("#ece6f6"), high * 0.55 + randf() * 0.15))
		ball.set_instance_shader_parameter("seed", randf() * 20.0)
		add_child(ball)
		_balls.append({"node": ball, "from": from, "drift": (out * randf_range(0.16, 0.34) + Vector3(0, 0.08 + high * 0.3, 0)) * size,
				"radius": size * randf_range(0.2, 0.32), "late": randf() * 0.12})
	_pose()


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFE:
		queue_free()
		return
	_pose()


func _pose() -> void:
	for ball: Dictionary in _balls:
		var t := clampf((_age - float(ball["late"]) * 0.5) / (LIFE - float(ball["late"])), 0.0, 1.0)
		var open := 1.0 - pow(1.0 - t, 2.2)
		var node: MeshInstance3D = ball["node"]
		node.position = (ball["from"] as Vector3) + (ball["drift"] as Vector3) * open
		node.scale = Vector3.ONE * float(ball["radius"]) * (0.55 + 0.75 * open)
		node.set_instance_shader_parameter("puff_alpha", smoothstep(0.0, 0.05, t + 0.03) * (1.0 - smoothstep(0.22, 1.0, t)) * 0.85)
