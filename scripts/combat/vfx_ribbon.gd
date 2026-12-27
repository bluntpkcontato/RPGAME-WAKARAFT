extends MeshInstance3D
## A ribbon of energy rebuilt every frame from a list of points (an
## ImmediateMesh strip in world space). Two ways to drive it:
##  - sweep: a fixed curve (weapon arc, claw, beam) whose head runs along it
##    with an ease-out, the tail chasing it, then a noise dissolve;
##  - follow: points dropped behind a moving node (projectile, dash, lunge),
##    each fading with its own age; it lingers after the node is gone.
## It can emit pool particles from its head as it travels. Frees itself.

const SHADER := preload("res://shaders/vfx_ribbon.gdshader")
const VfxPool = preload("res://scripts/combat/vfx_pool.gd")

## Off = nothing is drawn (the old effects run instead).
static var alive := 0
const MAX_ALIVE := 40

# Shared.
var widths := PackedFloat32Array()   # per point (sweep) or a single width (follow)
var sides := PackedVector3Array()    # fixed side directions per point; empty = face the camera
var emit_layer := -1
var emit_color := Color.WHITE
var emit_rate := 0.0                 # particles per metre of head travel
var emit_speed := Vector2(0.6, 2.0)
var emit_life := Vector2(0.25, 0.5)
var emit_size := Vector2(0.05, 0.1)
var emit_gravity := -4.0
var emit_spread := 1.0               # 0 = along the motion, 1 = any direction
var jitter := 0.0                    # metres of per-frame crackle (beams, electric arcs)
var flat := false                    # lie on the ground instead of facing the camera

# Sweep mode.
var points := PackedVector3Array()
var sweep_time := 0.14
var trail := 0.75                    # share of the curve visible behind the head
var hold := 0.03
var dissolve_time := 0.2
var ease_power := 2.4

# Follow mode.
var target: Node3D
var target_offset := Vector3.ZERO
var follow_life := 0.22
var min_step := 0.07
var max_points := 32
var max_time := 3.0

var _mode := 0
var _age := 0.0
var _mesh := ImmediateMesh.new()
var _mat: ShaderMaterial
var _trail_pts := PackedVector3Array()
var _trail_age := PackedFloat32Array()
var _last_head := Vector3.INF
var _emit_debt := 0.0
var _counted := false


## Same look, depth-tested: ground streaks pass behind the bodies they follow.
static var _ground_shader: Shader


static func can_spawn() -> bool:
	return alive < MAX_ALIVE


func set_flat(on: bool) -> void:
	flat = on
	if on:
		set_depth_tested()


## Hidden where a body stands in front: a swing arc passes behind its wielder
## on the far side and in front of it on the near side.
func set_depth_tested() -> void:
	if _ground_shader == null:
		_ground_shader = Shader.new()
		_ground_shader.code = SHADER.code.replace("depth_test_disabled, ", "")
	_mat.shader = _ground_shader
	_mat.render_priority = 0


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("seed", randf() * 10.0)
	_mat.render_priority = 3
	mesh = _mesh
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16.0
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	alive += 1
	_counted = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _counted:
		alive -= 1
		_counted = false


func set_colors(core: Color, edge: Color) -> void:
	_mat.set_shader_parameter("core_color", core)
	_mat.set_shader_parameter("edge_color", edge)


func set_param(key: String, value: Variant) -> void:
	_mat.set_shader_parameter(key, value)


func start_sweep(parent: Node, curve: PackedVector3Array, width_profile: PackedFloat32Array) -> void:
	_mode = 0
	points = curve
	widths = width_profile
	parent.add_child(self)
	global_transform = Transform3D.IDENTITY


func start_follow(parent: Node, node: Node3D, width: float, offset := Vector3.ZERO) -> void:
	_mode = 1
	target = node
	target_offset = offset
	widths = PackedFloat32Array([width])
	parent.add_child(self)
	global_transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	_age += delta
	if _mode == 0:
		_process_sweep()
	else:
		_process_follow(delta)


func _process_sweep() -> void:
	var t := clampf(_age / maxf(sweep_time, 0.01), 0.0, 1.0)
	var head := 1.0 - pow(1.0 - t, ease_power)
	var post := clampf((_age - sweep_time - hold) / maxf(dissolve_time, 0.01), 0.0, 1.0)
	var tail := maxf(0.0, head - trail * (1.0 - post * 0.85))
	_mat.set_shader_parameter("dissolve", post * 1.1)
	if post >= 1.0:
		queue_free()
		return
	var n := points.size()
	if n < 2:
		queue_free()
		return
	var samples := clampi(int((head - tail) * 34.0) + 2, 2, 40)
	var pts := PackedVector3Array()
	var ws := PackedFloat32Array()
	var sd := PackedVector3Array()
	for k in samples:
		var s := lerpf(tail, head, float(k) / (samples - 1))
		var fi := s * (n - 1)
		var i0 := clampi(int(fi), 0, n - 2)
		var f := fi - i0
		var p := points[i0].lerp(points[i0 + 1], f)
		if jitter > 0.0 and k > 0 and k < samples - 1:
			p += Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * jitter
		pts.append(p)
		ws.append(lerpf(widths[i0], widths[mini(i0 + 1, widths.size() - 1)], f) if widths.size() >= n else (widths[0] if not widths.is_empty() else 0.2))
		if sides.size() >= n:
			sd.append(sides[i0].lerp(sides[i0 + 1], f).normalized())
	_build(pts, ws, sd, PackedFloat32Array())
	_emit_from(pts[pts.size() - 1], t < 1.0)


func _process_follow(delta: float) -> void:
	var following := is_instance_valid(target) and target.is_inside_tree() and _age < max_time
	for i in _trail_age.size():
		_trail_age[i] += delta
	while _trail_age.size() > 0 and _trail_age[0] >= follow_life:
		_trail_age.remove_at(0)
		_trail_pts.remove_at(0)
	if following:
		var p := target.global_position + target_offset
		if _trail_pts.is_empty() or _trail_pts[_trail_pts.size() - 1].distance_to(p) >= min_step:
			_trail_pts.append(p)
			_trail_age.append(0.0)
			if _trail_pts.size() > max_points:
				_trail_pts.remove_at(0)
				_trail_age.remove_at(0)
		else:
			_trail_pts[_trail_pts.size() - 1] = p
			_trail_age[_trail_age.size() - 1] = 0.0
		_emit_from(p, true)
	elif _trail_pts.size() < 2:
		queue_free()
		return
	if _trail_pts.size() < 2:
		_mesh.clear_surfaces()
		return
	var ws := PackedFloat32Array()
	var alpha := PackedFloat32Array()
	var base_w := widths[0] if not widths.is_empty() else 0.15
	for i in _trail_pts.size():
		var life := 1.0 - _trail_age[i] / follow_life
		ws.append(base_w * (0.35 + 0.65 * life))
		alpha.append(life)
	var pts := _trail_pts
	if jitter > 0.0:
		pts = _trail_pts.duplicate()
		for i in range(1, pts.size() - 1):
			pts[i] += Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)) * jitter
	_mat.set_shader_parameter("dissolve", 0.0 if following else clampf(_trail_age[_trail_age.size() - 1] / follow_life, 0.0, 1.0))
	_build(pts, ws, PackedVector3Array(), alpha)


func _emit_from(head: Vector3, active: bool) -> void:
	if not active or emit_layer < 0 or emit_rate <= 0.0:
		_last_head = head
		return
	if _last_head == Vector3.INF:
		_last_head = head
		return
	var moved := head - _last_head
	_emit_debt += moved.length() * emit_rate
	var pool := VfxPool.get_pool(self)
	if pool != null:
		var dir := moved.normalized() if moved.length_squared() > 0.0001 else Vector3.UP
		while _emit_debt >= 1.0:
			_emit_debt -= 1.0
			var at := _last_head.lerp(head, randf())
			var rnd := Vector3(randf_range(-1, 1), randf_range(-0.2, 1), randf_range(-1, 1)).normalized()
			var v := dir.lerp(rnd, emit_spread).normalized() * randf_range(emit_speed.x, emit_speed.y)
			pool.emit(emit_layer, at, v, randf_range(emit_life.x, emit_life.y), randf_range(emit_size.x, emit_size.y),
					emit_color, emit_gravity, 2.5, 1.8 if emit_layer == VfxPool.DUST else 0.4, 0.0, 0.05)
	_last_head = head


## Builds the strip: for each point a pair of vertices across it, UV.x from the
## tail (0) to the head (1), thin at the tail and pointed at the head.
func _build(pts: PackedVector3Array, ws: PackedFloat32Array, sd: PackedVector3Array, alpha: PackedFloat32Array) -> void:
	_mesh.clear_surfaces()
	var n := pts.size()
	if n < 2:
		return
	var cam := get_viewport().get_camera_3d()
	var view_dir := cam.global_basis.z if cam != null else Vector3.UP
	# Uma tira só, dois vértices por ponto: em triângulos soltos eram seis por pedaço, e numa luta
	# cheia de rastros isso era o maior gasto de script na tela de quem joga.
	var wide := sd.size() == n
	var whole := alpha.is_empty()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _mat)
	for i in n:
		var u := float(i) / (n - 1)
		var side: Vector3
		if wide:
			side = sd[i]
		else:
			var tangent := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
			if tangent.length_squared() < 0.000001:
				tangent = Vector3.RIGHT
			side = tangent.cross(Vector3.UP if flat else view_dir)
			side = side.normalized() if side.length_squared() > 0.000001 else Vector3.RIGHT
		side *= ws[i] * smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.86, 1.0, u) * 0.75) * 0.5
		_mesh.surface_set_color(Color(1, 1, 1, 1.0 if whole else alpha[i]))
		_mesh.surface_set_uv(Vector2(u, 0.0))
		_mesh.surface_add_vertex(pts[i] - side)
		_mesh.surface_set_uv(Vector2(u, 1.0))
		_mesh.surface_add_vertex(pts[i] + side)
	_mesh.surface_end()


## Smooth curve through control points (centripetal-free uniform Catmull-Rom),
## `per_segment` samples between each pair.
static func catmull_rom(ctrl: PackedVector3Array, per_segment := 8) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := ctrl.size()
	if n < 2:
		return ctrl
	for i in n - 1:
		var p0 := ctrl[maxi(i - 1, 0)]
		var p1 := ctrl[i]
		var p2 := ctrl[i + 1]
		var p3 := ctrl[mini(i + 2, n - 1)]
		for k in per_segment:
			var t := float(k) / per_segment
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(ctrl[n - 1])
	return out


## Quadratic Bézier from a to c pulled toward b.
static func bezier(a: Vector3, b: Vector3, c: Vector3, samples := 16) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in samples + 1:
		var t := float(k) / samples
		out.append(a.lerp(b, t).lerp(b.lerp(c, t), t))
	return out
