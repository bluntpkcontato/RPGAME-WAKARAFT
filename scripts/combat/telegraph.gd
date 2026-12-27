extends Node3D
## Ground warning that fills up until the attack lands, like Dunloc's marked
## areas. Create it with Telegraph.spawn(...) on every peer; it frees itself.

const SHADER := preload("res://shaders/telegraph.gdshader")
const OrganicFx = preload("res://scripts/combat/organic_fx.gd")
const SHAPES := {"circle": 0, "cone": 1, "line": 2}

var _duration := 1.0
var _elapsed := 0.0
var _material: ShaderMaterial
var _mesh: MeshInstance3D
var _friendly := false
var _shape := "circle"
var _reach := 1.0
var _mote_clock := 0.0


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
	global_position = Vector3(origin.x, base_y + 0.13, origin.z)  # above the dirt trail mesh (up to +0.095)
	rotation.y = yaw
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("shape", SHAPES.get(shape, 0))
	_material.set_shader_parameter("organic", 1 if OrganicFx.enabled else 0)
	_material.set_shader_parameter("seed", randf() * 40.0)
	_friendly = friendly
	_shape = shape
	if friendly:
		var tint: Color = params.get("color", Color(0.48, 0.90, 0.82))
		_material.set_shader_parameter("edge_color", Color(tint, 0.62))
		_material.set_shader_parameter("fill_color", Color(tint.darkened(0.18), 0.12))
		_material.set_shader_parameter("crest_color", Color(tint.lightened(0.25), 0.55))
	var plane := PlaneMesh.new()
	_mesh = MeshInstance3D.new()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.material_override = _material
	match shape:
		"circle":
			var radius: float = params.get("radius", 1.0)
			plane.size = Vector2.ONE * radius * 2.04
			_mesh.position = Vector3(0, 0, -float(params.get("offset", 0.0)))
		"cone":
			var reach: float = params.get("range", 2.0)
			plane.size = Vector2.ONE * reach * 2.04
			_material.set_shader_parameter("half_angle", deg_to_rad(float(params.get("angle", 90.0)) * 0.5))
		"line":
			var length: float = params.get("length", 3.0)
			plane.size = Vector2.ONE * length * 2.04
			_material.set_shader_parameter("line_ratio", float(params.get("width", 1.0)) * 0.5 / maxf(length, 0.1))
	_material.set_shader_parameter("world_scale", plane.size.x)
	if friendly:
		# Friendly zones (heals, traps) glow; only danger is a shadow.
		_material.set_shader_parameter("shadow_color", Color(tint_of(params).darkened(0.5), 0.16))
	_mesh.mesh = plane
	add_child(_mesh)
	_reach = plane.size.x * 0.5


static func tint_of(params: Dictionary) -> Color:
	return params.get("color", Color(0.48, 0.90, 0.82))


## Points on the outline (local), for the motes that rise from the edge.
func _edge_point() -> Vector3:
	var local := Vector3.ZERO
	match _shape:
		"circle":
			var a := randf() * TAU
			local = Vector3(cos(a), 0, sin(a)) * _reach + _mesh.position
		"cone":
			var half := float(_material.get_shader_parameter("half_angle"))
			var a := randf_range(-half, half)
			local = Vector3(sin(a), 0, -cos(a)) * _reach * randf_range(0.5, 1.0)
		_:
			var ratio := float(_material.get_shader_parameter("line_ratio"))
			local = Vector3((1.0 if randf() < 0.5 else -1.0) * ratio * _reach, 0, -randf() * _reach)
	return global_transform * local


func _process(delta: float) -> void:
	_elapsed += delta
	var t := clampf(_elapsed / _duration, 0.0, 1.0)
	var fade_in := smoothstep(0.0, 0.09, _elapsed)
	_material.set_shader_parameter("progress", t)
	_material.set_shader_parameter("pulse", smoothstep(0.72, 1.0, t))
	# Dust motes lift off the edge of the danger, more of them as it closes in.
	if OrganicFx.enabled and not _friendly and _elapsed < _duration:
		_mote_clock -= delta * (1.0 + t * 3.0) * clampf(_reach / 2.0, 0.6, 2.5)
		if _mote_clock <= 0.0:
			_mote_clock = 0.09
			OrganicFx.embers(get_parent(), _edge_point() + Vector3(0, 0.05, 0), Color(0.86, 0.6, 0.42), 1, 0.5, 0.12, 0.8)
	if _elapsed >= _duration:
		# Graceful golden-ember fade after impact.
		var fade := 1.0 - clampf((_elapsed - _duration) / 0.22, 0.0, 1.0)
		_material.set_shader_parameter("fade", fade * fade)
		_material.set_shader_parameter("progress", 1.0)
		if fade <= 0.0:
			queue_free()
	else:
		_material.set_shader_parameter("fade", fade_in)
