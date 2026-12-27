extends Node3D
## Diegetic warning of a crushing blow from above, then the scar it leaves.
## Replaces the painted circle for attacks marked "cue": "slam" (troll pilot).
##
## Same contract as Telegraph: created on every peer by the attack's existing
## telegraph RPC, lasts exactly the windup, frees itself. Covers exactly the hit
## radius used by enemy._in_shape (the plane edge is the real radius).
##
##  0.00-0.42  a wide faint shadow closes in to the real area (the fist rises)
##  0.20-1.00  pebbles shiver and hop inside the area, denser at its edge;
##             dust lifts off the ground; the shadow deepens
##  0.50-1.00  hairline cracks spread from the centre, glowing at the end
##  impact     (strike FX are separate) the cue turns into the scar: sharp
##             cracks and crushed earth, fading over SCAR_TIME

const SHADER := preload("res://shaders/impact_shadow.gdshader")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")

const SCAR_TIME := 2.6

var _duration := 1.0
var _elapsed := 0.0
var _radius := 3.0
var _mat: ShaderMaterial
var _rock := Color("7d7468")
var _dust := Color("a89578")
var _clock := 0.0
var _scarred := false
## slam (troll, goblin): stones hop; quake (sentinel): stones and embers of its
## core; venom (spider): bubbles of poison; grave (mage): soul motes rising.
var _style := "slam"
var _glow := Color(0.72, 0.45, 1.0)


static func spawn(parent: Node, center: Vector3, radius: float, duration: float, colors: Dictionary = {}) -> Node3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var script: GDScript = load("res://scripts/combat/slam_cue.gd")
	var cue: Node3D = script.new()
	parent.add_child(cue)
	cue.call("_setup", center, radius, duration, colors)
	return cue


func _setup(center: Vector3, radius: float, duration: float, colors: Dictionary) -> void:
	_duration = maxf(duration, 0.1)
	_radius = maxf(radius, 0.5)
	_rock = colors.get("rock", _rock)
	_dust = colors.get("dust", _dust)
	_style = str(colors.get("style", "slam"))
	_glow = colors.get("glow", _glow)
	var gy := WorldTerrain.height_at(center.x, center.z)
	global_position = Vector3(center.x, gy + 0.13, center.z)  # above the dirt trail mesh (up to +0.095)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	# After the ground's own transparent pass (path blending), like the shock rings.
	_mat.render_priority = 1
	_mat.set_shader_parameter("seed", randf() * 30.0)
	_mat.set_shader_parameter("world_radius", _radius)
	_mat.set_shader_parameter("glow_color", colors.get("glow", Color(0.72, 0.45, 1.0)))
	_mat.set_shader_parameter("dust_color", _dust.lightened(0.15))
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * _radius * 2.8
	var mesh := MeshInstance3D.new()
	mesh.mesh = plane
	mesh.material_override = _mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


func _process(delta: float) -> void:
	_elapsed += delta
	if not _scarred:
		var t := clampf(_elapsed / _duration, 0.0, 1.0)
		_mat.set_shader_parameter("progress", t)
		_emit_tremor(delta, t)
		if _elapsed >= _duration:
			_scarred = true
			_elapsed = 0.0
			_mat.set_shader_parameter("scar", 0.01)
		return
	var s := clampf(_elapsed / SCAR_TIME, 0.0, 1.0)
	_mat.set_shader_parameter("scar", maxf(0.01, s))
	_mat.set_shader_parameter("fade", 1.0 - smoothstep(0.45, 1.0, s))
	if s >= 1.0:
		queue_free()


## The ground answers the coming blow: pebbles hop (more and higher as it
## nears, mostly along the edge so the area reads), dust lifts off.
func _emit_tremor(delta: float, t: float) -> void:
	if t < 0.18 or t > 0.97:
		return
	var pool: Node = VfxPool.get_pool(self)
	if pool == null:
		return
	_clock += delta
	var rate := lerpf(10.0, 34.0, t) * clampf(_radius / 3.0, 0.6, 1.6)
	var every := 1.0 / rate
	while _clock >= every:
		_clock -= every
		var ang := randf() * TAU
		var edge := randf() < 0.6
		var dist := _radius * (randf_range(0.82, 1.0) if edge else sqrt(randf()) * 0.82)
		var at := global_position + Vector3(cos(ang), 0, sin(ang)) * dist
		at.y = WorldTerrain.height_at(at.x, at.z) + 0.13
		if _style in ["venom", "grave"] and randf() < 0.6:
			# Bubbles of poison / soul motes seeping out of the ground.
			var rise := Vector3(randf_range(-0.15, 0.15), randf_range(0.5, 1.1) + t * 0.6, randf_range(-0.15, 0.15))
			pool.emit(VfxPool.EMBER, at + Vector3(0, 0.05, 0), rise, randf_range(0.4, 0.7), randf_range(0.07, 0.13), _glow, 0.0, 1.2, 0.5)
			continue
		if _style == "quake" and randf() < 0.3:
			pool.emit(VfxPool.EMBER, at + Vector3(0, 0.05, 0), Vector3(0, randf_range(0.8, 1.6), 0), 0.45, 0.09, _glow, 0.0, 1.0, 0.5)
		if randf() < 0.7:
			var hop := Vector3(randf_range(-0.4, 0.4), randf_range(1.2, 2.4) + t * 1.6, randf_range(-0.4, 0.4))
			var tone := _rock.lerp(_rock.lightened(0.25), randf())
			pool.emit(VfxPool.SHARD, at, hop, randf_range(0.35, 0.6), randf_range(0.09, 0.16), tone, -16.0, 0.3, 1.0, 0.3)
		else:
			var lift := Vector3(randf_range(-0.2, 0.2), randf_range(0.3, 0.7), randf_range(-0.2, 0.2))
			pool.emit(VfxPool.DUST, at + Vector3(0, 0.08, 0), lift, randf_range(0.6, 0.9), randf_range(0.3, 0.5), Color(_dust.lightened(0.2), 0.65), 0.0, 1.8, 1.6)
