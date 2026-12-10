extends Node3D
## Ground warning that fills up until the attack lands, like Dunloc's marked
## areas. Create it with Telegraph.spawn(...) on every peer; it frees itself.

const SHADER := preload("res://shaders/telegraph.gdshader")
const SHAPES := {"circle": 0, "cone": 1, "line": 2}

var _duration := 1.0
var _elapsed := 0.0
var _material: ShaderMaterial
var _mesh: MeshInstance3D


## origin: where the attacker stands (ground), yaw: facing (radians, -Z forward).
## params follows GameData.ENEMIES attacks: radius/offset, range/angle, length/width.
static func spawn(parent: Node, shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float, friendly := false) -> Node3D:
	var script: GDScript = load("res://scripts/combat/telegraph.gd")
	var marker: Node3D = script.new()
	parent.add_child(marker)
	marker.call("_setup", shape, origin, yaw, params, duration, friendly)
	return marker


func _setup(shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float, friendly: bool) -> void:
	_duration = maxf(duration, 0.05)
	var gy := WorldTerrain.height_at(origin.x, origin.z)
	var base_y := origin.y if origin.y > gy + 0.5 else gy
	global_position = Vector3(origin.x, base_y + 0.045, origin.z)
	rotation.y = yaw
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("shape", SHAPES.get(shape, 0))
	if friendly:
		var tint: Color = params.get("color", Color(0.45, 0.95, 1.0))
		_material.set_shader_parameter("edge_color", Color(tint, 0.9))
		_material.set_shader_parameter("fill_color", Color(tint.darkened(0.15), 0.28))
	var plane := PlaneMesh.new()
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.material_override = _material
	match shape:
		"circle":
			var radius: float = params.get("radius", 1.0)
			plane.size = Vector2.ONE * radius * 2.0
			_mesh.position = Vector3(0, 0, -float(params.get("offset", 0.0)))
		"cone":
			var reach: float = params.get("range", 2.0)
			plane.size = Vector2.ONE * reach * 2.0
			_material.set_shader_parameter("half_angle", deg_to_rad(float(params.get("angle", 90.0)) * 0.5))
		"line":
			var length: float = params.get("length", 3.0)
			plane.size = Vector2.ONE * length * 2.0
			_material.set_shader_parameter("line_ratio", float(params.get("width", 1.0)) * 0.5 / length)
	_mesh.mesh = plane
	add_child(_mesh)


func _process(delta: float) -> void:
	_elapsed += delta
	var t := clampf(_elapsed / _duration, 0.0, 1.0)
	_material.set_shader_parameter("progress", t)
	_material.set_shader_parameter("pulse", smoothstep(0.6, 1.0, t))
	if _elapsed >= _duration:
		# Short flash on impact, then fade.
		var fade := 1.0 - clampf((_elapsed - _duration) / 0.18, 0.0, 1.0)
		_material.set_shader_parameter("fade", fade)
		_material.set_shader_parameter("progress", 1.0)
		if fade <= 0.0:
			queue_free()
