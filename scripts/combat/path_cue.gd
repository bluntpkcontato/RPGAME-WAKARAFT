extends Node3D
## Diegetic warning of swept (cone) and travelling (line) attacks, the partner
## of SlamCue for circles. Created on every peer by the attack's existing
## telegraph RPC, lasts the windup, then fades (furrows and cracks linger).
## Its ground plane covers exactly what enemy._in_shape tests:
##   cone: radius `range`, half angle `angle`/2 + 8 degrees, around the attacker;
##   line: from 0.5 m behind the attacker to `length`, `width` wide.
## See shaders/danger_path.gdshader for the styles.

const SHADER := preload("res://shaders/danger_path.gdshader")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")

const STYLES := {"sweep": 0, "charge": 1, "swoop": 2, "aim": 3, "beam": 4, "rupture": 5}
## How long the mark stays after the blow (the run itself takes LUNGE_TIME).
const LINGER := {"sweep": 0.35, "charge": 1.6, "swoop": 0.5, "aim": 0.3, "beam": 0.45, "rupture": 1.8}

var _style := "sweep"
var _shape := "cone"
var _duration := 1.0
var _elapsed := 0.0
var _after := 0.0
var _mat: ShaderMaterial
var _forward := Vector3.FORWARD
var _right := Vector3.RIGHT
var _reach := 3.0
var _half := 0.8
var _length := 5.0
var _half_width := 0.6
var _flip := 1.0
var _glow := Color(1, 0.6, 0.3)
var _dust := Color("a89578")
var _rock := Color("a09482")
var _spark := ""
var _clock := 0.0
var _origin := Vector3.ZERO


static func spawn(parent: Node, style: String, shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float, colors: Dictionary = {}) -> Node3D:
	if parent == null or not parent.is_inside_tree() or not STYLES.has(style):
		return null
	var script: GDScript = load("res://scripts/combat/path_cue.gd")
	var cue: Node3D = script.new()
	parent.add_child(cue)
	cue.call("_setup", style, shape, origin, yaw, params, duration, colors)
	return cue


func _setup(style: String, shape: String, origin: Vector3, yaw: float, params: Dictionary, duration: float, colors: Dictionary) -> void:
	_style = style
	_shape = shape
	_duration = maxf(duration, 0.1)
	_forward = Vector3(-sin(yaw), 0, -cos(yaw))
	_right = Vector3(cos(yaw), 0, -sin(yaw))
	_glow = colors.get("glow", _glow)
	_dust = colors.get("dust", _dust)
	_rock = colors.get("rock", _rock)
	_spark = str(colors.get("spark", ""))
	_flip = 1.0 if int(params.get("flip", 0)) == 0 else -1.0
	var gy := WorldTerrain.height_at(origin.x, origin.z)
	_origin = Vector3(origin.x, gy, origin.z)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 1
	_mat.set_shader_parameter("style", STYLES[style])
	_mat.set_shader_parameter("seed", randf() * 30.0)
	_mat.set_shader_parameter("glow_color", _glow)
	_mat.set_shader_parameter("dust_color", _dust.lightened(0.15))
	_mat.set_shader_parameter("flip", _flip)
	var plane := PlaneMesh.new()
	var center := _origin
	if shape == "cone":
		_reach = float(params.get("range", 2.0))
		_half = deg_to_rad(float(params.get("angle", 90.0)) * 0.5 + 8.0)
		plane.size = Vector2.ONE * _reach * 2.1
		_mat.set_shader_parameter("shape", 0)
		_mat.set_shader_parameter("reach", _reach)
		_mat.set_shader_parameter("half_angle", _half)
	else:
		_length = float(params.get("length", 4.0))
		_half_width = float(params.get("width", 1.0)) * 0.5
		var along_mid := (_length - 0.5) * 0.5
		plane.size = Vector2(_half_width * 2.0 + 0.6, _length + 1.1)
		center = _origin + _forward * along_mid
		_mat.set_shader_parameter("shape", 1)
		_mat.set_shader_parameter("line_length", _length)
		_mat.set_shader_parameter("half_width", _half_width)
		_mat.set_shader_parameter("center_along", along_mid)
	_mat.set_shader_parameter("plane_size", plane.size)
	# Above the dirt trail mesh (up to +0.095 m over the terrain).
	global_position = center + Vector3(0, 0.13, 0)
	rotation.y = yaw
	var mesh := MeshInstance3D.new()
	mesh.mesh = plane
	mesh.material_override = _mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed <= _duration:
		var t := _elapsed / _duration
		_mat.set_shader_parameter("progress", t)
		_emit(delta, t)
		return
	_mat.set_shader_parameter("progress", 1.0)
	_after += delta / float(LINGER.get(_style, 0.5))
	_mat.set_shader_parameter("after", clampf(_after, 0.0, 1.0))
	if _after >= 1.0:
		queue_free()


## A ground point inside the shown area.
func _point(edge_bias: float) -> Vector3:
	var p := _origin
	if _shape == "cone":
		var a := randf_range(-_half, _half) * 0.95
		var r := _reach * (randf_range(0.82, 1.0) if randf() < edge_bias else sqrt(randf()) * 0.85)
		p += (_forward.rotated(Vector3.UP, a)) * r
	else:
		var along := randf() * _length
		var lat := randf_range(-1.0, 1.0) * _half_width
		if randf() < edge_bias:
			lat = signf(lat) * _half_width * randf_range(0.8, 1.0)
		p += _forward * along + _right * lat
	p.y = WorldTerrain.height_at(p.x, p.z) + 0.13
	return p


func _emit(delta: float, t: float) -> void:
	if t < 0.15 or t > 0.97:
		return
	var pool: Node = VfxPool.get_pool(self)
	if pool == null:
		return
	var size := (_reach * _half * 1.2) if _shape == "cone" else (_length * _half_width)
	var rate := lerpf(6.0, 22.0, t) * clampf(size / 3.0, 0.6, 1.8)
	_clock += delta
	var every := 1.0 / rate
	while _clock >= every:
		_clock -= every
		match _style:
			"sweep":
				# Dust whipped along the arc, and the creature's element at the reach.
				var at := _point(0.55)
				var tangent := _forward.rotated(Vector3.UP, PI * 0.5 * _flip)
				var to := at - _origin
				to.y = 0.0
				if to.length_squared() > 0.01:
					tangent = Vector3.UP.cross(to.normalized()) * _flip
				if _spark != "" and randf() < 0.45:
					var layer := VfxPool.EMBER if _spark == "ember" else VfxPool.SPARK
					pool.emit(layer, at + Vector3(0, 0.15, 0), tangent * randf_range(1.0, 2.2) + Vector3(0, randf_range(0.3, 1.0), 0),
							randf_range(0.25, 0.45), randf_range(0.07, 0.12), _glow, -2.0, 1.5, 0.6)
				else:
					pool.emit(VfxPool.DUST, at, tangent * randf_range(0.8, 1.6) + Vector3(0, 0.25, 0),
							randf_range(0.5, 0.8), randf_range(0.22, 0.36), Color(_dust.lightened(0.2), 0.55), 0.0, 1.8, 1.6)
			"charge", "rupture":
				# Earth kicked up near the front of the furrows.
				var front := clampf(smoothstep(0.0, 0.8, t) * 1.08, 0.0, 1.0)
				var at := _origin + _forward * (_length * front * randf_range(0.7, 1.0)) + _right * randf_range(-1.0, 1.0) * _half_width
				at.y = WorldTerrain.height_at(at.x, at.z) + 0.13
				if _style == "rupture":
					pool.emit(VfxPool.SHARD, at, Vector3(randf_range(-0.3, 0.3), randf_range(1.4, 2.6), randf_range(-0.3, 0.3)),
							randf_range(0.4, 0.6), randf_range(0.09, 0.15), _rock, -16.0, 0.3, 1.0, 0.3)
					if randf() < 0.5:
						pool.emit(VfxPool.EMBER, at + Vector3(0, 0.1, 0), Vector3(0, randf_range(0.6, 1.2), 0), 0.5, 0.08, _glow, 0.0, 1.0, 0.5)
				else:
					pool.emit(VfxPool.DUST, at, _forward * randf_range(0.4, 1.0) + Vector3(0, randf_range(0.2, 0.5), 0),
							randf_range(0.5, 0.8), randf_range(0.2, 0.32), Color(_dust.lightened(0.2), 0.5), 0.0, 1.8, 1.6)
			"aim":
				# Motes drifting down the line of fire.
				var at := _point(0.0) + Vector3(0, 0.25, 0)
				pool.emit(VfxPool.EMBER, at, _forward * randf_range(2.0, 4.0) + Vector3(0, randf_range(0.0, 0.3), 0),
						randf_range(0.3, 0.5), randf_range(0.06, 0.1), _glow, 0.0, 0.5, 0.6)
			"beam":
				if randf() < 0.35:
					var end := _origin + _forward * _length + Vector3(0, 0.2, 0)
					pool.emit(VfxPool.SPARK, end, Vector3(randf_range(-1, 1), randf_range(0.8, 2.0), randf_range(-1, 1)),
							0.25, 0.08, _glow, -6.0, 1.0, 1.0)
			"swoop":
				if randf() < 0.3:
					var at := _point(0.0)
					pool.emit(VfxPool.DUST, at, _forward * 0.6 + Vector3(0, 0.3, 0), 0.6, 0.2, Color(_dust.lightened(0.25), 0.4), 0.0, 1.8, 1.5)
