extends Node3D
## Pooled particle layers for the organic effects (organic_fx.gd): sparks,
## shards, dust, embers and fire puffs. Shards, dust and fire are faceted low poly meshes
## (vfx/meshes); shards and dust take the light of the scene. One MultiMesh per layer holds every live particle
## of the scene, so a fight with four heroes and a pack of creatures costs five
## draw calls and no node churn. Particles are simulated here in flat arrays
## (velocity, drag, gravity, ground bounce) and turned to the camera each frame.
## Purely visual: every peer emits its own from the events it already receives.

const SHADER := preload("res://shaders/vfx_particle.gdshader")
enum { SPARK, SHARD, DUST, EMBER, FIRE }
const LAYERS := 5
const CAPACITY := [240, 160, 140, 180, 200]
## Malha de cada camada; sem malha = faixa virada para a câmera.
const MESHES := {SHARD: "res://vfx/meshes/chip.res", DUST: "res://vfx/meshes/fireball.res", FIRE: "res://vfx/meshes/fireball.res"}
const LOWPOLY := preload("res://shaders/vfx_lowpoly.gdshader")
const DUST_SHADER := preload("res://shaders/vfx_dust.gdshader")
const FIRE_SHADER := preload("res://shaders/vfx_fire_puff.gdshader")
## Pulled toward the camera so hit sparks are not swallowed by the body they hit.
const NEAR := [0.55, 0.35, 0.1, 0.5, 0.25]
## Floats per particle: life, age, size, grow, gravity, drag, bounce, ground_y,
## spin, spin_speed, seed, stretch.
const F := 12

static var _instance: Node3D = null

var _mm: Array[MultiMesh] = []
var _base := PackedInt32Array([0, 0, 0, 0, 0])
var _count := PackedInt32Array([0, 0, 0, 0, 0])
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _col := PackedColorArray()
var _f := PackedFloat32Array()


static func get_pool(context: Node) -> Node3D:
	if is_instance_valid(_instance) and _instance.is_inside_tree():
		return _instance
	if context == null or not context.is_inside_tree():
		return null
	var tree := context.get_tree()
	var host: Node = tree.current_scene if tree.current_scene != null else tree.root
	var script: GDScript = load("res://scripts/combat/vfx_pool.gd")
	_instance = script.new()
	_instance.name = "VfxPool"
	host.add_child(_instance)
	return _instance


static func live_count() -> int:
	if not is_instance_valid(_instance):
		return 0
	var c: PackedInt32Array = _instance.get("_count")
	return c[0] + c[1] + c[2] + c[3] + c[4]


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	# Placed by hand every rendered frame: no physics interpolation.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var total := 0
	for layer in LAYERS:
		_base[layer] = total
		total += int(CAPACITY[layer])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		if MESHES.has(layer):
			mm.mesh = load(MESHES[layer])
		else:
			mm.mesh = QuadMesh.new()
		mm.instance_count = CAPACITY[layer]
		mm.visible_instance_count = 0
		var mat := ShaderMaterial.new()
		if layer == FIRE:
			mat.shader = FIRE_SHADER
			mat.render_priority = 1      # por cima das marcas e ondas do chão
		elif layer == DUST:
			mat.shader = DUST_SHADER
		elif layer == SHARD:
			mat.shader = LOWPOLY
			mat.set_shader_parameter("soft", 0.05)
		else:
			mat.shader = SHADER
			mat.set_shader_parameter("mode", layer)
			mat.render_priority = 2
		var node := MultiMeshInstance3D.new()
		node.name = "Layer%d" % layer
		node.multimesh = mm
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1000, 10000))
		add_child(node)
		_mm.append(mm)
	_pos.resize(total)
	_vel.resize(total)
	_col.resize(total)
	_f.resize(total * F)


## Adds one particle. Returns false when the layer is full (the newest effects
## are dropped, never the gameplay).
func emit(layer: int, pos: Vector3, vel: Vector3, life: float, size: float, color: Color,
		gravity := 0.0, drag := 0.0, grow := 1.0, bounce := 0.0, stretch := 0.0) -> bool:
	if _count[layer] >= CAPACITY[layer]:
		return false
	var j := _base[layer] + _count[layer]
	_count[layer] += 1
	_pos[j] = pos
	_vel[j] = vel
	_col[j] = color
	var b := j * F
	_f[b] = maxf(life, 0.02)
	_f[b + 1] = 0.0
	_f[b + 2] = size
	_f[b + 3] = grow
	_f[b + 4] = gravity
	_f[b + 5] = drag
	_f[b + 6] = bounce
	_f[b + 7] = _ground(pos) if bounce > 0.0 else pos.y - 50.0
	_f[b + 8] = randf() * TAU
	_f[b + 9] = randf_range(-9.0, 9.0)
	_f[b + 10] = randf()
	_f[b + 11] = stretch
	return true


func _ground(pos: Vector3) -> float:
	var gy := WorldTerrain.height_at(pos.x, pos.z)
	# Inside a building or on a ledge the terrain is far below: bounce near the spawn.
	# +0.11: on top of the dirt trail mesh, which sits up to 0.095 above the terrain.
	return gy + 0.11 if pos.y - gy < 2.5 else pos.y - 0.9


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var view := cam.global_basis.orthonormalized() if cam != null else Basis.IDENTITY
	var dt := minf(delta, 1.0 / 20.0)
	for layer in LAYERS:
		var n := _count[layer]
		if n == 0:
			if _mm[layer].visible_instance_count != 0:
				_mm[layer].visible_instance_count = 0
			continue
		var base := _base[layer]
		var i := 0
		while i < n:
			var j := base + i
			var b := j * F
			var age := _f[b + 1] + dt
			if age >= _f[b]:
				# Swap-remove with the last live particle of the layer.
				n -= 1
				var last := base + n
				if j != last:
					_pos[j] = _pos[last]
					_vel[j] = _vel[last]
					_col[j] = _col[last]
					var e := last * F
					for k in F:
						_f[b + k] = _f[e + k]
				continue
			_f[b + 1] = age
			var v := _vel[j]
			v.y += _f[b + 4] * dt
			v *= exp(-_f[b + 5] * dt)
			var p := _pos[j] + v * dt
			if _f[b + 6] > 0.0 and p.y < _f[b + 7]:
				p.y = _f[b + 7]
				v.y = -v.y * _f[b + 6]
				v.x *= 0.55
				v.z *= 0.55
				_f[b + 9] *= 0.5
				if absf(v.y) < 0.4:
					v.y = 0.0
			_f[b + 8] += _f[b + 9] * dt
			_vel[j] = v
			_pos[j] = p
			i += 1
		_count[layer] = n
		_draw(layer, view)


func _draw(layer: int, view: Basis) -> void:
	var mm := _mm[layer]
	var n := _count[layer]
	var base := _base[layer]
	var near := view.z * float(NEAR[layer])
	for i in n:
		var j := base + i
		var b := j * F
		var t := _f[b + 1] / _f[b]
		var size := _f[b + 2]
		var c := _col[j]
		var basis: Basis
		var at := _pos[j] + near
		match layer:
			SPARK:
				var v := _vel[j]
				var flat := v - view.z * v.dot(view.z)
				var y := flat.normalized() if flat.length_squared() > 0.0004 else view.y
				var x := y.cross(view.z).normalized()
				var length := size * (1.0 + v.length() * _f[b + 11]) * (1.0 - t * 0.5)
				var width := size * 0.32 * (1.0 - t * 0.6)
				basis = Basis(x * width, y * length, view.z)
				at -= y * length * 0.5
				c.a *= 1.0 - t * t
			SHARD:
				var way := Vector3(sin(_f[b + 10] * 40.0), 0.6, cos(_f[b + 10] * 40.0)).normalized()
				basis = Basis(way, _f[b + 8] * 1.4).scaled(Vector3.ONE * size * (1.0 - smoothstep(0.72, 1.0, t)) * 1.15)
			FIRE:
				# De pé: o próprio desenho (vfx_fire_puff.gdshader) borbulha e se rasga para cima.
				var g := lerpf(0.5, _f[b + 3], 1.0 - pow(1.0 - t, 2.4)) * (1.0 - smoothstep(0.6, 1.0, t) * 0.75)
				basis = Basis(Vector3.UP, _f[b + 10] * 6.0).scaled(Vector3.ONE * size * g)
			DUST:
				# Cresce depressa e se desmancha em farrapos (vfx_dust.gdshader).
				var g := lerpf(0.55, _f[b + 3], 1.0 - pow(1.0 - t, 2.2)) * (1.0 - smoothstep(0.5, 1.0, t) * 0.6)
				var s := size * g * (0.45 + 0.55 * clampf(c.a, 0.0, 1.0)) * 0.8
				basis = Basis(Vector3(0.3, 0.9, 0.3).normalized(), _f[b + 8] * 0.3 + _f[b + 10] * 6.0).scaled(Vector3(s, s * 0.88, s))
			_:
				var s := size * lerpf(1.0, _f[b + 3], t)
				basis = Basis(view.x * s, view.y * s, view.z)
				c.a *= 1.0 - smoothstep(0.55, 1.0, t)
		mm.set_instance_transform(i, Transform3D(basis, at))
		mm.set_instance_color(i, c)
		mm.set_instance_custom_data(i, Color(_f[b + 10], t, 0.0, 0.0))
	mm.visible_instance_count = n
