extends Node3D

const Low = preload("res://scripts/core/low_poly.gd")
const Ink = preload("res://scripts/combat/anime_ink.gd")
const VisualSleep = preload("res://scripts/world/visual_sleep.gd")
const SCALE := 0.69
const REAR := -3.27
const FRONT := -0.51
const SPAN := (FRONT - REAR) * SCALE
const DECK := 0.078
var _road := Curve3D.new()
var _distance := 0.0
var _speed := 0.0
var _pause := 1.0
var _return_at := 0.0
var _model: Node3D
var _morph: MeshInstance3D
var _wheels: Array[Node3D] = []
var _wheel_angles: Array[float] = []
var _visual_sleeping := false
var _query := PhysicsShapeQueryParameters3D.new()
var _hull := BoxShape3D.new()
var _horse := BoxShape3D.new()
var _body: AnimatableBody3D
var _lantern: OmniLight3D
var _night_amount := 0.0
var _motion_blend := 0.0
var _sync := 0.0
var _remote := 0.0
var _received := false
var _retry := 0.0
var _blocked := false
var _stride := 0.0
var _director: Node

func _ready() -> void:
	add_to_group("caravan_wagon")
	add_to_group("night_lights")
	# Retornos largos nas duas clareiras. As quatro rodas cruzam a ponte em linha reta.
	_road.bake_interval = 0.12
	_build_route(-20.0)
	_model = (load("res://assets/world/incoming_tripo/horse_wagon.glb") as PackedScene).instantiate()
	add_child(_model)
	_model.scale = Vector3.ONE * SCALE
	_morph = _model.find_children("*", "MeshInstance3D", true, false)[0]
	_build_wheels()
	_build_body_and_lantern()
	Ink.ink(_model, Ink.HERO, 2.8)
	_hull.size = Vector3(3.48, 2.82, 1.86)
	_horse.size = Vector3(2.62, 1.97, 1.05)
	_query.collision_mask = 1
	if _body != null:
		_query.exclude = [_body.get_rid()]
	_pose(0.0, 0.0)


func _build_body_and_lantern() -> void:
	# Corpo sólido leve para que jogadores, monstros e moradores contornem a carroça
	# em vez de atravessar o cavalo e a madeira. Excluído do próprio sensor _query.
	_body = AnimatableBody3D.new()
	_body.name = "WagonBody"
	_body.sync_to_physics = false
	_body.collision_layer = 1
	_body.collision_mask = 0
	var hull_col := CollisionShape3D.new()
	var hull_box := BoxShape3D.new()
	hull_box.size = Vector3(3.15, 2.2, 1.68)
	hull_col.shape = hull_box
	hull_col.position = Vector3(-1.35, 1.45, 0.0)
	_body.add_child(hull_col)
	var horse_col := CollisionShape3D.new()
	var horse_box := BoxShape3D.new()
	horse_box.size = Vector3(2.25, 1.75, 0.92)
	horse_col.shape = horse_box
	horse_col.position = Vector3(1.55, 1.18, 0.0)
	_body.add_child(horse_col)
	add_child(_body)

	# Lanterna quente na dianteira da carroça: acende ao entardecer e à noite.
	_lantern = OmniLight3D.new()
	_lantern.name = "WagonLantern"
	_lantern.light_color = Color("#ffbd66")
	_lantern.light_energy = 0.0
	_lantern.omni_range = 7.5
	_lantern.omni_attenuation = 1.5
	_lantern.shadow_enabled = false
	_lantern.position = Vector3(0.35, 1.85, 0.88)
	add_child(_lantern)


func set_night(amount: float) -> void:
	_night_amount = clampf(amount, 0.0, 1.0)
	if is_instance_valid(_lantern):
		_lantern.light_energy = lerpf(0.0, 2.1, _night_amount)

func _build_route(east: float) -> void:
	_road.clear_points()
	_point(-85, 4, 4, 0)
	_point(east - 10, 4, 4, 0)
	_point(east, 0, 3, 0)
	_point(east + 4, 4, 0, 2.2)
	_point(east, 8, -3, 0)
	_point(east - 10, 4, -4, 0)
	_return_at = _road.get_baked_length()
	_point(-85, 4, -4, 0)
	_point(-91, 8, -2.3, 0)
	_point(-95, 4, 0, -2.2)
	_point(-91, 0, 2.3, 0)
	_point(-85, 4, 3, 0)

func _build_wheels() -> void:
	var wood := Low.material("#865b39")
	var iron := Low.material("#544b43", 0.35)
	for x: float in [REAR, FRONT]:
		var radius := 0.92 if x == REAR else 0.79
		Low.limb(_model, iron, Vector3(x, radius, -1.16), Vector3(x, radius, 1.16), 0.09, 0.09, 8)
		for side: float in [-1.0, 1.0]:
			var wheel := Node3D.new()
			_model.add_child(wheel)
			wheel.position = Vector3(x, radius, side * 1.09)
			_wheels.append(wheel)
			_wheel_angles.append(0.0)
			var rim := TorusMesh.new()
			rim.outer_radius = radius
			rim.inner_radius = radius - 0.16
			rim.rings = 16
			rim.ring_segments = 6
			var tire := MeshInstance3D.new()
			tire.mesh = rim
			tire.material_override = wood
			tire.rotation.x = PI * 0.5
			wheel.add_child(tire)
			for j in 5:
				var tip := Vector3.RIGHT.rotated(Vector3.BACK, PI * j / 5.0) * (radius - 0.09)
				Low.limb(wheel, wood, -tip, tip, 0.041, 0.041, 5)
			Low.limb(wheel, iron, Vector3.FORWARD * 0.17, Vector3.BACK * 0.17, 0.145, 0.145, 9)

func _point(x: float, z: float, dx: float, dz: float) -> void:
	var handle := Vector3(dx, 0, dz)
	_road.add_point(Vector3(x, 0, z), -handle, handle)

func _sample(distance: float) -> Vector3:
	var p := _road.sample_baked(fposmod(distance, _road.get_baked_length()), true)
	p.y = DECK if absf(p.x + 45.0) < 5.7 else WorldTerrain.height_at(p.x, p.z)
	return p

func _clear(distance: float) -> bool:
	var space := get_world_3d().direct_space_state
	for horse: bool in [false, true]:
		if not _box_clear(space, distance, horse):
			return false
	return true


## Em andamento, testa a frente do cavalo para não travar com alguém atrás da carroça.
func _forward_clear(distance: float) -> bool:
	var space := get_world_3d().direct_space_state
	return _box_clear(space, distance, true)


func _box_clear(space: PhysicsDirectSpaceState3D, distance: float, horse: bool) -> bool:
	var a := _sample(distance + (2.45 if horse else -0.8))
	var b := _sample(distance + (5.1 if horse else 2.64))
	if absf(a.y - b.y) > 0.85:
		return false
	_query.shape = _horse if horse else _hull
	var dir := b - a
	_query.transform = Transform3D(Basis(Vector3.UP, -atan2(dir.z, dir.x)), (a + b) * 0.5 + Vector3.UP * (1.21 if horse else 1.65))
	return space.intersect_shape(_query, 1).is_empty()


func _apply_horse_morphs(steer: float, grade: float) -> void:
	var phase := _stride * 8.0
	var index := floori(phase)
	var blend := phase - index
	for i in 8:
		var weight := 1.0 - blend if i == index else (blend if i == (index + 1) % 8 else 0.0)
		_morph.set_blend_shape_value(i, weight * _motion_blend)
	_morph.set_blend_shape_value(8, maxf(0.0, -steer))
	_morph.set_blend_shape_value(9, maxf(0.0, steer))
	_morph.set_blend_shape_value(10, maxf(0.0, -grade))
	_morph.set_blend_shape_value(11, maxf(0.0, grade))


func _relax_horse(delta: float) -> void:
	if _visual_sleeping or _motion_blend <= 0.001:
		return
	_motion_blend = move_toward(_motion_blend, 0.0, delta * 3.2)
	var phase := _stride * 8.0
	var index := floori(phase)
	var blend := phase - index
	for i in 8:
		var weight := 1.0 - blend if i == index else (blend if i == (index + 1) % 8 else 0.0)
		_morph.set_blend_shape_value(i, weight * _motion_blend)


func _pose(distance: float, travel: float) -> void:
	var a := _sample(distance)
	var b := _sample(distance + SPAN)
	var fwd := (b - a).normalized()
	var side := fwd.cross(Vector3.UP).normalized()
	var frame := Basis(fwd, side.cross(fwd), side)
	var old := global_basis.x
	global_transform = Transform3D(frame, a - fwd * (REAR * SCALE))
	var head := _sample(distance + (2.15 - REAR) * SCALE)
	var horse := frame.inverse() * (head - b)
	var steer := clampf(-atan2(horse.z, horse.x) / 0.82, -1, 1)
	var grade := clampf(horse.y / SCALE, -1, 1)
	var yaw := old.signed_angle_to(fwd, Vector3.UP) if travel > 0 else 0.0
	var sleeping := VisualSleep.can_sleep(self, 8.0)
	for i in _wheels.size():
		var wheel := _wheels[i]
		var radius := 0.92 if is_equal_approx(wheel.position.x, REAR) else 0.79
		var roll := (travel + yaw * wheel.position.z * SCALE) / (radius * SCALE)
		_wheel_angles[i] -= roll
		if not sleeping:
			wheel.rotation.z = _wheel_angles[i]
	_stride = fposmod(_stride + travel / (1.6 * SCALE), 1.0)
	_motion_blend = clampf(_speed / 0.7, 0.0, 1.0)
	_visual_sleeping = sleeping
	if sleeping:
		return
	_apply_horse_morphs(steer, grade)


func _speed_limit(distance: float) -> float:
	# Desacelera naturalmente em curvas fechadas (por curvatura real) e sobre a ponte estreita.
	var p0 := _sample(distance)
	var p1 := _sample(distance + 3.0)
	var p2 := _sample(distance + 6.0)
	var d1 := Vector2(p1.x - p0.x, p1.z - p0.z).normalized()
	var d2 := Vector2(p2.x - p1.x, p2.z - p1.z).normalized()
	if d1.dot(d2) < 0.94:
		return 1.1
	if absf(p0.x + 45.0) < 7.2:
		return 1.45
	return 1.75


func _physics_process(delta: float) -> void:
	if _visual_sleeping and not VisualSleep.can_sleep(self, 8.0):
		_pose(_distance, 0.0)
	if not is_instance_valid(_director):
		_director = get_tree().get_first_node_in_group("director")
	if _director == null or not _director.call("is_running"):
		_relax_horse(delta)
		return
	var length := _road.get_baked_length()
	if not multiplayer.is_server():
		if _received:
			var shift := wrapf(_remote - _distance, -length * 0.5, length * 0.5) * minf(1.0, delta * 9.0)
			_distance = fposmod(_distance + shift, length)
			_pose(_distance, shift)
		return
	_sync -= delta
	if _sync <= 0.0 and not multiplayer.get_peers().is_empty():
		_sync = 0.12
		_sync_cart.rpc(_distance, _speed)
	var resting := str(_director.get("phase")) in ["night", "dusk"]
	_pause = maxf(0.0, _pause - delta)
	if _pause > 0.0 or (_distance == 0.0 and resting):
		_speed = 0.0
		_relax_horse(delta)
		return
	var stop := _return_at if _distance < _return_at else length
	var remaining := stop - _distance
	_retry -= delta
	if _retry <= 0.0:
		_blocked = not _forward_clear(_distance + 0.28)
		_retry = 0.35 if _blocked else 0.09
	var limit := _speed_limit(_distance)
	var wanted := 0.0 if _blocked else minf(limit, sqrt(2.0 * remaining))
	_speed = move_toward(_speed, wanted, delta * (7.5 if _blocked else 1.1))
	var travel := minf(remaining, _speed * delta)
	if travel <= 0.0:
		_relax_horse(delta)
		return
	_distance += travel
	if _distance >= stop:
		var finished_loop := stop == length
		_distance = 0.0 if finished_loop else stop
		# Ao entardecer/noite, não faz pausa no retorno leste: volta direto ao pomar.
		_pause = 4.0 if (finished_loop or not resting) else 0.25
		_speed = 0.0
	_pose(_distance, travel)

@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_cart(distance: float, speed: float) -> void:
	_remote = distance
	_speed = speed
	if not _received:
		_received = true
		_distance = distance
		_pose(distance, 0.0)
