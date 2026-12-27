extends Node3D
## Small life around the camera, local to each player (never networked):
## butterflies over meadows and dragonflies over water by day, fireflies at
## night, and rings where fish break the surface (birds: bird_life.gd). Everything lives in a few MultiMeshes moved on the CPU each
## frame; counts are small and only things near the camera exist.

const LowPoly = preload("res://scripts/core/low_poly.gd")

const BUTTERFLIES := 18
const DRAGONFLIES := 8
const FIREFLIES := 46
const MOTES := 42
const RIPPLES := 6
const NEAR := 34.0

var meadow_spots: Array[Vector3] = []
var water_spots: Array[Vector3] = []
var night := 0.0

var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _butterflies: MultiMesh
var _dragonflies: MultiMesh
var _fireflies: MultiMesh
var _motes: MultiMesh
var _ripples: Array[MeshInstance3D] = []
var _firefly_mat: StandardMaterial3D
var _mote_mat: StandardMaterial3D
## Per creature: home, phase, speed, colour index.
var _b_state: Array = []
var _d_state: Array = []
var _f_state: Array = []
var _m_state: Array = []
var _ripple_time: Array[float] = []


func _ready() -> void:
	# Ambient insects animate every render frame in _process(), so disable
	# physics interpolation to avoid MultiMesh interpolation warnings.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rng.randomize()
	_butterflies = _multimesh(_wing_mesh(0.13), BUTTERFLIES, _vertex_material(), true)
	_dragonflies = _multimesh(_dragonfly_mesh(), DRAGONFLIES, _vertex_material(), true)
	_firefly_mat = StandardMaterial3D.new()
	_firefly_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_firefly_mat.albedo_color = Color("#e9ff8a")
	_firefly_mat.emission_enabled = true
	_firefly_mat.emission = Color("#d8ff6a")
	_firefly_mat.emission_energy_multiplier = 4.5
	_firefly_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var dot := SphereMesh.new()
	dot.radius = 0.065
	dot.height = 0.13
	dot.radial_segments = 6
	dot.rings = 3
	_fireflies = _multimesh(dot, FIREFLIES, _firefly_mat, false)
	_mote_mat = StandardMaterial3D.new()
	_mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mote_mat.albedo_color = Color(1.0, 0.94, 0.72, 0.55)
	_mote_mat.emission_enabled = true
	_mote_mat.emission = Color(1.0, 0.90, 0.62)
	_mote_mat.emission_energy_multiplier = 2.2
	_mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.032
	mote_mesh.height = 0.064
	mote_mesh.radial_segments = 5
	mote_mesh.rings = 3
	_motes = _multimesh(mote_mesh, MOTES, _mote_mat, false)
	for i in BUTTERFLIES:
		_b_state.append({"home": Vector3.ZERO, "phase": _rng.randf() * TAU, "speed": _rng.randf_range(0.6, 1.1), "colour": i % 5})
	for i in DRAGONFLIES:
		_d_state.append({"home": Vector3.ZERO, "phase": _rng.randf() * TAU, "speed": _rng.randf_range(1.6, 2.6)})
	for i in FIREFLIES:
		_f_state.append({"home": Vector3.ZERO, "phase": _rng.randf() * TAU, "speed": _rng.randf_range(0.3, 0.7)})
	for i in MOTES:
		_m_state.append({"home": Vector3.ZERO, "phase": _rng.randf() * TAU, "speed": _rng.randf_range(0.18, 0.42), "height": _rng.randf_range(0.8, 3.6)})
	var palette := [Color("#f5d04a"), Color("#f4f1e6"), Color("#7fb3ff"), Color("#f08a3c"), Color("#d79af0")]
	for i in BUTTERFLIES:
		_butterflies.set_instance_color(i, palette[i % palette.size()])
	for i in DRAGONFLIES:
		_dragonflies.set_instance_color(i, Color("#4fb6c9") if i % 2 == 0 else Color("#7ad05a"))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.465
	ring.outer_radius = 0.5
	ring.rings = 18
	ring.ring_segments = 4
	for i in RIPPLES:
		var inst := MeshInstance3D.new()
		inst.mesh = ring
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.9, 0.97, 1.0, 0.0)
		inst.material_override = mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visible = false
		add_child(inst)
		_ripples.append(inst)
		_ripple_time.append(_rng.randf_range(0.0, 4.0))


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_time += delta
	# Ground point the camera looks at.
	var focus := _focus_of(camera)
	# Nada de borboletas dentro das cavernas.
	visible = focus.x < WorldTerrain.UNDERGROUND_X and focus.z > WorldTerrain.SnowMap.EDGE_Z   # nem na neve
	if not visible:
		return
	var day := 1.0 - night
	_update_butterflies(focus, day)
	_update_dragonflies(focus, day)
	_update_fireflies(focus)
	_update_motes(focus, day)
	_update_ripples(focus, delta)


func _focus_of(camera: Camera3D) -> Vector3:
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	if forward.y < -0.05:
		return origin + forward * (origin.y / -forward.y)
	return origin + Vector3(forward.x, 0, forward.z).normalized() * 20.0


## Brings a creature back near the camera when it has drifted out of view.
func _rehome(state: Dictionary, focus: Vector3, spots: Array[Vector3], spread: float) -> void:
	var home: Vector3 = state["home"]
	if home != Vector3.ZERO and Vector2(home.x - focus.x, home.z - focus.z).length() < NEAR:
		return
	var best := Vector3.ZERO
	var best_d := INF
	for i in 6:
		if spots.is_empty():
			break
		var spot: Vector3 = spots[_rng.randi() % spots.size()]
		var d := Vector2(spot.x - focus.x, spot.z - focus.z).length()
		if d < best_d:
			best_d = d
			best = spot
	if best_d > NEAR:
		# No good spot near: pick open ground around the focus.
		best = focus + Vector3(_rng.randf_range(-NEAR, NEAR) * 0.7, 0, _rng.randf_range(-NEAR, NEAR) * 0.7)
	state["home"] = best + Vector3(_rng.randf_range(-spread, spread), 0, _rng.randf_range(-spread, spread))


func _update_butterflies(focus: Vector3, day: float) -> void:
	var shown := int(round(BUTTERFLIES * clampf(day * 1.4 - 0.3, 0.0, 1.0)))
	_butterflies.visible_instance_count = shown
	for i in shown:
		var s: Dictionary = _b_state[i]
		_rehome(s, focus, meadow_spots, 6.0)
		var t: float = _time * s["speed"] + s["phase"]
		var home: Vector3 = s["home"]
		var at := home + Vector3(sin(t * 0.7) * 2.2 + sin(t * 1.9) * 0.6, 0.55 + sin(t * 2.6) * 0.25 + sin(t * 0.9) * 0.2, cos(t * 0.53) * 2.2)
		var heading := Vector3(cos(t * 0.7) * 0.7, 0, -sin(t * 0.53) * 0.53)
		var flap := absf(sin(_time * 14.0 + float(s["phase"]))) * 0.85 + 0.15
		_butterflies.set_instance_transform(i, _pose(at, heading, flap, 1.0))


func _update_dragonflies(focus: Vector3, day: float) -> void:
	var shown := int(round(DRAGONFLIES * clampf(day * 1.4 - 0.3, 0.0, 1.0)))
	if water_spots.is_empty():
		shown = 0
	_dragonflies.visible_instance_count = shown
	for i in shown:
		var s: Dictionary = _d_state[i]
		_rehome(s, focus, water_spots, 3.0)
		var t: float = _time * s["speed"] + s["phase"]
		# Darting: holds still, then jumps to a new point.
		var hop := floorf(t * 0.5)
		var jitter := Vector3(sin(hop * 12.9898) * 2.5, 0, cos(hop * 78.233) * 2.5)
		var home: Vector3 = s["home"]
		var at := home + jitter + Vector3(sin(t * 3.1) * 0.15, 0.45 + sin(t * 2.0) * 0.08, cos(t * 2.7) * 0.15)
		_dragonflies.set_instance_transform(i, _pose(at, jitter.normalized() if jitter.length() > 0.01 else Vector3.FORWARD, 1.0, 1.0))


func _update_fireflies(focus: Vector3) -> void:
	var amount := clampf((night - 0.35) / 0.4, 0.0, 1.0)
	_fireflies.visible_instance_count = int(FIREFLIES * amount)
	_firefly_mat.albedo_color.a = amount
	for i in _fireflies.visible_instance_count:
		var s: Dictionary = _f_state[i]
		var spots := meadow_spots if i % 3 != 0 or water_spots.is_empty() else water_spots
		_rehome(s, focus, spots, 9.0)
		var t: float = _time * s["speed"] + s["phase"]
		var home: Vector3 = s["home"]
		var at := home + Vector3(sin(t * 0.8) * 1.6, 0.5 + sin(t * 1.3) * 0.45, cos(t * 0.6) * 1.6)
		# Each one blinks slowly on and off.
		var blink := clampf(sin(t * 2.2) * 1.6 + 0.4, 0.05, 1.0)
		_fireflies.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * blink), at))


func _update_motes(focus: Vector3, day: float) -> void:
	var amount := clampf(day * 1.25 - 0.15, 0.0, 1.0)
	_motes.visible_instance_count = int(MOTES * amount)
	_mote_mat.albedo_color.a = 0.52 * amount
	for i in _motes.visible_instance_count:
		var s: Dictionary = _m_state[i]
		_rehome(s, focus, meadow_spots, 12.0)
		var t: float = _time * float(s["speed"]) + float(s["phase"])
		var home: Vector3 = s["home"]
		var at := home + Vector3(sin(t * 0.65) * 2.1, float(s["height"]) + sin(t * 0.9) * 0.55, cos(t * 0.52) * 2.1)
		var glint := 0.55 + 0.45 * sin(t * 1.7 + float(i))
		_motes.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * glint), at))


func _update_ripples(focus: Vector3, delta: float) -> void:
	const LIFE := 1.6
	for i in RIPPLES:
		_ripple_time[i] -= delta
		var inst := _ripples[i]
		if inst.visible:
			var age := 1.0 - _ripple_time[i] / LIFE
			if age >= 1.0:
				inst.visible = false
				_ripple_time[i] = _rng.randf_range(2.0, 6.0)
				continue
			var grow := 0.3 + age * 1.8
			inst.scale = Vector3(grow, 0.15, grow)
			(inst.material_override as StandardMaterial3D).albedo_color.a = (1.0 - age) * 0.55
		elif _ripple_time[i] <= 0.0:
			_ripple_time[i] = _rng.randf_range(1.0, 3.0)
			if water_spots.is_empty():
				continue
			var spot: Vector3 = water_spots[_rng.randi() % water_spots.size()]
			if Vector2(spot.x - focus.x, spot.z - focus.z).length() > NEAR:
				continue
			inst.position = spot + Vector3(_rng.randf_range(-1.5, 1.5), 0.06, _rng.randf_range(-1.5, 1.5))
			inst.scale = Vector3(0.3, 0.15, 0.3)
			inst.visible = true
			_ripple_time[i] = LIFE


## Wings are scaled on Y by flap (1 = spread flat, 0 = folded up).
func _pose(at: Vector3, heading: Vector3, flap: float, size: float) -> Transform3D:
	var flat := Vector3(heading.x, 0, heading.z)
	if flat.length() < 0.01:
		flat = Vector3.FORWARD
	var basis := Basis.looking_at(flat.normalized(), Vector3.UP)
	return Transform3D(basis.scaled(Vector3(size * (0.35 + flap * 0.65), size * (1.6 - flap), size)), at)


func _multimesh(mesh: Mesh, count: int, mat: Material, shadows: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bounds move with the camera: never cull the whole set.
	inst.custom_aabb = AABB(Vector3(-500, -50, -500), Vector3(1000, 200, 1000))
	add_child(inst)
	for i in count:
		mm.set_instance_color(i, Color.WHITE)
	return mm


func _vertex_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.8
	return mat


## Two wings in a shallow V with a small body; white so instance colour tints it.
func _wing_mesh(span: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := Color(0.25, 0.22, 0.2)
	for side: float in [-1.0, 1.0]:
		var tip := Vector3(side * span, span * 0.35, 0)
		for v: Vector3 in [Vector3(0, 0, -span * 0.3), tip + Vector3(0, 0, -span * 0.15), Vector3(0, 0, span * 0.25)]:
			st.set_color(Color.WHITE); st.add_vertex(v)
		for v: Vector3 in [Vector3(0, 0, span * 0.25), tip + Vector3(0, 0, -span * 0.15), tip * 0.7 + Vector3(0, 0, span * 0.35)]:
			st.set_color(Color(0.86, 0.86, 0.86)); st.add_vertex(v)
	for v: Vector3 in [Vector3(-span * 0.06, 0.01, -span * 0.35), Vector3(span * 0.06, 0.01, -span * 0.35), Vector3(0, 0.01, span * 0.4)]:
		st.set_color(body); st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _dragonfly_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wing := Color(0.85, 0.95, 1.0)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.03, 0.04]:
			for v: Vector3 in [Vector3(0, 0, z - 0.02), Vector3(side * 0.16, 0.01, z), Vector3(0, 0, z + 0.02)]:
				st.set_color(wing); st.add_vertex(v)
	for v: Vector3 in [Vector3(-0.012, 0, -0.08), Vector3(0.012, 0, -0.08), Vector3(0, 0, 0.18)]:
		st.set_color(Color.WHITE); st.add_vertex(v)
	st.generate_normals()
	return st.commit()
